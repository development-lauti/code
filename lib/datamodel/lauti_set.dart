import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/message/msg.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/onboarding/onboarding_service.dart';
import 'package:lauti/stats/stats_service.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/sync/ui/coupling_ui.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';
import 'package:lauti/widgets/pinned_settings_panel.dart';

class LautiSet {
  final String setId;
  KidsModeControls _kidsModeControls = KidsModeControls.none;
  double _maxVolume = 1.0;
  List<LautiCard> cards = [];
  final List<Function()> _onModified = [];
  final List<void Function()> _onCardDigested = [];
  String? _linkingCardId;
  void Function(LautiCard? usedBy)? _onLinkAttempt;
  final Lauti lauti;
  bool _isLoaded = false;
  String? _currentlyPlayingCardId;
  DateTime? _lastPlayedAt;
  DateTime? _lastPlingAt;
  static const _restartWindow = Duration(seconds: 3);

  bool get isLoaded => _isLoaded;

  /// What Kids Mode shows besides the password buttons.
  KidsModeControls get kidsModeControls => _kidsModeControls;
  set kidsModeControls(KidsModeControls value) {
    _kidsModeControls = value;
    unawaited(_save());
    _raiseOnModified();
  }

  /// Whether Kids Mode shows transport (and record) buttons.
  bool get isAudioControlEnabled => _kidsModeControls.hasAudioControls;

  /// The card whose playlist is currently loaded into the player, if any.
  /// Used by Kids Mode to know which card's Record slot (if any) to target.
  LautiCard? get currentlyPlayingCard {
    if (_currentlyPlayingCardId == null) return null;
    for (final card in cards) {
      if (card.cardId == _currentlyPlayingCardId) return card;
    }
    return null;
  }

  /// The covers the card rows of this set show, in the order of [cards]
  /// (most recently attached first), each cover once. For the set's avatar.
  List<String> get coverArtIds => {
        for (final card in cards)
          if (card.playlist.singleAlbumCoverArtId case final id?) id
      }.toList();

  /// When Kids Mode was last started with this set, or null if never.
  DateTime? get lastPlayedAt => _lastPlayedAt;

  /// Records that Kids Mode was just started with this set.
  void markKidsModeStarted() {
    _lastPlayedAt = DateTime.now();
    unawaited(_save());
    _raiseOnModified();
  }

  double get maxVolume => _maxVolume;

  void setMaxVolume(double volume) {
    _maxVolume = (volume.clamp(0.1, 1.0) * 10).round() / 10;
    unawaited(_save());
    _raiseOnModified();
  }

  void applyRecord(SetRecord record) {
    _kidsModeControls = record.kidsModeControls;
    _maxVolume = record.maxVolume;
    _lastPlayedAt = record.lastPlayedAt;
  }

  void onCardAttached(String cardId) {
    if (lauti.mode == LautiMode.kid) {
      _playMedia(cardId);
    } else if (_linkingCard case final card?) {
      _linkCard(card, cardId);
    } else {
      _digestCard(cardId);
    }
  }

  Future<void> load() async {
    if (_isLoaded) return;
    _isLoaded = true;
    cards = await _loadCardsFromDb();
  }

  Future<void> reload() async {
    _isLoaded = false;
    await load();
    _raiseOnModified();
  }

  Future<List<LautiCard>> _loadCardsFromDb() async {
    final repo = LautiRepository.instance;
    final cardRecords = await repo.loadCards(setId);
    final result = <LautiCard>[];

    for (final record in cardRecords) {
      final card = LautiCard.fromRecord(set: this, record: record);

      if (record.playlistId != null) {
        final playlistRecord = await repo.loadPlaylist(record.playlistId!);
        if (playlistRecord != null) {
          final playlist =
              LautiPlaylist.fromRecord(card: card, record: playlistRecord);
          final mediaRecords = await repo.loadMedia(record.playlistId!);
          for (final m in mediaRecords) {
            playlist.addMediaFromRecord(m);
          }
          card.setPlaylist(playlist);
        }
      }

      result.add(card);
    }

    result.sort((a, b) => -a.lastAttached.compareTo(b.lastAttached));
    return result;
  }

  void onModified(Function() callback) {
    _onModified.add(callback);
  }

  void deregisterOnModified(Function() callback) {
    _onModified.remove(callback);
  }

  /// Called after a card attached in parent mode was moved to (or added at)
  /// the top of [cards]. The card list scrolls up to show it.
  void onCardDigested(void Function() callback) {
    _onCardDigested.add(callback);
  }

  void deregisterOnCardDigested(void Function() callback) {
    _onCardDigested.remove(callback);
  }

  void _raiseOnCardDigested() {
    for (final callback in List.of(_onCardDigested)) {
      callback();
    }
  }

  void removeCard(String cardId) {
    cards.removeWhere((c) => c.cardId == cardId);
    unawaited(LautiRepository.instance
        .deleteCard(cardId, setId)
        .then((_) => SubsonicCache.instance.pruneUnused()));
    _raiseOnModified();
  }

  /// Plays [cardId] as if its tag had been attached in Kids Mode. Used by
  /// the Kids Mode card list.
  void playCard(String cardId) => _playMedia(cardId);

  void _playMedia(String cardId) {
    int indexOfCard = cards.indexWhere((c) => c.cardId == cardId);
    // An unknown card or one without media has nothing to play — pling so
    // the child still gets feedback that the tag was read.
    if (indexOfCard == -1 || cards[indexOfCard].playlist.media.isEmpty) {
      lauti.audio.playPling();
      return;
    }

    final now = DateTime.now();
    final restart = _isPlaying(cardId);
    if (_plingInsteadOfPlay(cardId, now)) return;

    LautiCard card = cards[indexOfCard];
    card.lastAttached = now;
    unawaited(_save());
    card.incrementCardAttachCounter();
    unawaited(StatsService.instance.incrementCardsPlayed());
    cards.sort((a, b) => -a.lastAttached.compareTo(b.lastAttached));
    _currentlyPlayingCardId = cardId;
    lauti.history.addPlaylist(card.playlist);
    lauti.audio
        .playPlaylist(card.playlist, volume: _maxVolume, fromStart: restart);
    _raiseOnModified();
  }

  /// Parent preview of [cardId] (tap on a row in the Cards list): plays at
  /// the set volume without counting a play or touching the history. Tapping
  /// the playing card behaves like re-attaching it in Kids Mode: a pling,
  /// and a quick second tap restarts it from the top.
  void previewCard(String cardId) {
    final index = cards.indexWhere((c) => c.cardId == cardId);
    if (index == -1) return;
    final restart = _isPlaying(cardId);
    if (_plingInsteadOfPlay(cardId, DateTime.now())) return;
    _currentlyPlayingCardId = cardId;
    lauti.audio.playPlaylist(cards[index].playlist,
        volume: _maxVolume, fromStart: restart);
  }

  bool _isPlaying(String cardId) =>
      _currentlyPlayingCardId == cardId && lauti.audio.isPlaying();

  /// True (and plings) when [cardId] is already playing and this isn't a
  /// quick follow-up to an earlier pling. Only a quick re-attach that
  /// follows a pling counts as a deliberate double-tap-to-restart; one that
  /// follows the initial start (no pling yet) always just plings, no matter
  /// how soon it happens: the song just started.
  bool _plingInsteadOfPlay(String cardId, DateTime now) {
    if (!_isPlaying(cardId)) {
      _lastPlingAt = null;
      return false;
    }
    final isDoubleTap =
        _lastPlingAt != null && now.difference(_lastPlingAt!) < _restartWindow;
    if (isDoubleTap) {
      _lastPlingAt = null;
      return false;
    }
    _lastPlingAt = now;
    lauti.audio.playPling();
    return true;
  }

  void _raiseOnModified() {
    for (final callback in _onModified) {
      callback();
    }
  }

  void _digestCard(String cardId) {
    int indexOfCard = cards.indexWhere((c) => c.cardId == cardId);
    if (indexOfCard != -1) {
      // Existing card — update lastAttached only
      LautiCard card = cards[indexOfCard];
      card.lastAttached = DateTime.now();
      cards.sort((a, b) => -a.lastAttached.compareTo(b.lastAttached));
      _raiseOnModified();
      _raiseOnCardDigested();
      return;
    }

    _addCard(LautiCard.create(set: this, cardId: cardId));
  }

  /// Adds an empty card that has no NFC tag (yet, see [startLinking]).
  void addVirtualCard() => _addCard(LautiCard.createVirtual(set: this));

  /// Whether a virtual card of this set waits for its tag. The next tag
  /// attached in parent mode is then linked to it instead of adding a card.
  bool get isLinking => _linkingCard != null;

  LautiCard? get _linkingCard => _linkingCardId == null
      ? null
      : cards
          .where((c) => c.isVirtual && c.cardId == _linkingCardId)
          .firstOrNull;

  /// Waits for a tag for the virtual card [cardId] until it is linked or
  /// [stopLinking] is called. [onAttempt] is called for every tag: with null
  /// once the card is linked, or with the card of this set that already uses
  /// the tag (then the virtual card keeps waiting).
  void startLinking(String cardId, void Function(LautiCard? usedBy) onAttempt) {
    _linkingCardId = cardId;
    _onLinkAttempt = onAttempt;
  }

  void stopLinking() {
    _linkingCardId = null;
    _onLinkAttempt = null;
  }

  void _linkCard(LautiCard card, String tagId) {
    final onAttempt = _onLinkAttempt;
    final usedBy = cards.where((c) => c.cardId == tagId).firstOrNull;
    if (usedBy == null) {
      stopLinking();
      _relink(card, () => card.linkToTag(tagId));
      cards.sort((a, b) => -a.lastAttached.compareTo(b.lastAttached));
      _raiseOnModified();
      _raiseOnCardDigested();
    }
    onAttempt?.call(usedBy);
  }

  /// Removes the tag from the card [cardId], which becomes virtual. The tag
  /// is free again: attaching it adds a new card.
  void unlinkCard(String cardId) {
    final card = cards.where((c) => c.cardId == cardId).firstOrNull;
    if (card == null || card.isVirtual) return;
    _relink(card, card.unlinkFromTag);
    _raiseOnModified();
  }

  /// Runs [change], which gives [card] another id, and updates what refers
  /// to the card by its id.
  void _relink(LautiCard card, Future<void> Function() change) {
    final oldCardId = card.cardId;
    unawaited(change());
    lauti.history.relinkCard(setId, oldCardId, card.cardId);
    if (_currentlyPlayingCardId == oldCardId) {
      _currentlyPlayingCardId = card.cardId;
    }
  }

  void _addCard(LautiCard card) {
    cards.insert(0, card);
    cards.sort((a, b) => -a.lastAttached.compareTo(b.lastAttached));
    unawaited(_saveNewCard(card));
    _raiseOnModified();
    _raiseOnCardDigested();
  }

  Future<void> _saveNewCard(LautiCard card) async {
    await card.playlist.saveToDb();
    await card.saveToDb();
    card.markPersistedToDb();
  }

  SetRecord _toRecord() => SetRecord(
        setId: setId,
        kidsModeControls: _kidsModeControls,
        maxVolume: _maxVolume,
        lastPlayedAt: _lastPlayedAt,
      );

  Future<void> _save() => LautiRepository.instance.saveSet(_toRecord());

  LautiSet({required this.lauti, required this.setId});
}

class LautiSetWidget extends StatefulWidget {
  final LautiSet lautiSet;
  final SettingsPanelOpen? settingsOpen;

  const LautiSetWidget({super.key, required this.lautiSet, this.settingsOpen});

  @override
  State<LautiSetWidget> createState() => _LautiSetWidgetState();
}

class _LautiSetWidgetState extends State<LautiSetWidget> {
  Timer? _refreshTimer;
  final Set<String> _pendingDeleteCardIds = {};
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.lautiSet.onModified(_updateUi);
    widget.lautiSet.onCardDigested(_scrollToTop);
    widget.lautiSet.lauti.registerOnModeChanged(_onModeChanged);
    widget.lautiSet.load().then((_) {
      _updateUi();
    });
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _updateUi() {
    if (mounted) setState(() {});
  }

  /// The attached card is now first: glide up to it once the re-sorted list
  /// has been laid out.
  void _scrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (_scrollController.offset <= 0) return;
      _scrollController.animateTo(0,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic);
    });
  }

  // Kids Mode start/exit changes which tour step (if any) is shown.
  void _onModeChanged(LautiMode _) => _updateUi();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.lautiSet.isLoaded) {
      return const SizedBox.shrink();
    }
    List<LautiCard> cards = widget.lautiSet.cards
        .where((c) => !_pendingDeleteCardIds.contains(c.cardId))
        .toList();
    final l10n = AppLocalizations.of(context)!;
    final tourText = OnboardingService.instance.tourActive
        ? _tourStepText(l10n, cards)
        : null;
    final Widget content;
    if (cards.isEmpty) {
      // Scrollable so a coupled set can still be pulled down to refresh.
      content = CouplingRefresh(
        setId: widget.lautiSet.setId,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: constraints.maxHeight,
              child: LautiEmptyState(
                imageAsset: 'assets/images/NoCardsYet.png',
                message: tourText == null ? l10n.msgNoCardsInSet : null,
              ),
            ),
          ),
        ),
      );
    } else {
      content = CouplingRefresh(
          setId: widget.lautiSet.setId,
          child: ListView.builder(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: kFabListClearance),
            itemCount: cards.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) return const NfcStatusBanner();
              final card = cards[index - 1];
              return Padding(
                  key: ValueKey('${card.cardId}-${card.isVirtual.toString()}'),
                  padding: const EdgeInsets.only(top: 8),
                  child: SwipeActionListItem(
                    onDelete: () {
                      setState(() => _pendingDeleteCardIds.add(card.cardId));
                      _deleteCardWithUndo(card.cardId);
                    },
                    child: LautiCardWidget(card: card),
                  ));
            },
          ));
    }
    return Column(
      children: [
        Expanded(
          // An empty set has nothing to play in Kids Mode, so its settings
          // stay hidden until the first card is added.
          child: cards.isEmpty
              ? Column(
                  children: [
                    const NfcStatusBanner(),
                    Expanded(child: content),
                  ],
                )
              : KidsModeSettingsPanel(
                  lautiSet: widget.lautiSet,
                  open: widget.settingsOpen,
                  child: content,
                ),
        ),
        if (tourText != null) TourStepArea(text: tourText),
      ],
    );
  }

  /// Next inline-tour step for the user's current progress: no cards → scan
  /// one; cards but no media → assign audio; media ready → start Kids Mode.
  String _tourStepText(AppLocalizations l10n, List<LautiCard> cards) {
    if (cards.isEmpty) return l10n.msgNoCardsInSet;
    if (!cards.any((c) => c.playlist.media.isNotEmpty)) {
      return l10n.tourStepAssignAudio;
    }
    return l10n.tourStepStartKidsMode;
  }

  Future<void> _deleteCardWithUndo(String cardId) async {
    final l10n = AppLocalizations.of(context)!;
    final undo = await UndoMessage(l10n.snackbarCardDeleted, l10n.buttonUndo)
        .showUndoSnackBar(context);
    if (undo) {
      if (mounted) setState(() => _pendingDeleteCardIds.remove(cardId));
    } else {
      widget.lautiSet.removeCard(cardId);
      // The card is gone from widget.lautiSet.cards now, so the filter in
      // build() no longer needs it — and leaving it in would permanently
      // hide any future card re-added with the same id (e.g. re-attaching
      // the same physical NFC tag).
      if (mounted) setState(() => _pendingDeleteCardIds.remove(cardId));
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    widget.lautiSet.deregisterOnModified(_updateUi);
    widget.lautiSet.deregisterOnCardDigested(_scrollToTop);
    _scrollController.dispose();
    widget.lautiSet.lauti.deregisterOnModeChanged(_onModeChanged);
    super.dispose();
  }
}

/// App bar button that adds a virtual card to the set being shown.
class AddVirtualCardButton extends StatelessWidget {
  final Lauti lauti;
  const AddVirtualCardButton({super.key, required this.lauti});

  @override
  Widget build(BuildContext context) => IconButton(
        key: const ValueKey('add-virtual-card'),
        icon: const Icon(Icons.add),
        tooltip: AppLocalizations.of(context)!.tooltipAddVirtualCard,
        onPressed: () => lauti.currentSet.addVirtualCard(),
      );
}

/// Validates preconditions and switches [lautiSet]'s [Lauti] into Kids Mode.
/// Shared by the Start Kids Mode FAB on every page that displays a set.
Future<void> startKidsMode(BuildContext context, LautiSet lautiSet) async {
  if (lautiSet.cards.isEmpty) {
    Message(AppLocalizations.of(context)!.msgNoCardsInSet)
        .showSnackBar(context);
    return;
  }
  final playable =
      lautiSet.cards.where((c) => c.playlist.media.isNotEmpty).toList();
  if (playable.isEmpty) {
    Message(AppLocalizations.of(context)!.msgNoMediaInSet)
        .showSnackBar(context);
    return;
  }
  // Virtual cards can only be started from the card list, so without it the
  // child would have nothing to play.
  if (lautiSet.kidsModeControls != KidsModeControls.list &&
      playable.every((c) => c.isVirtual)) {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showConfirmSheet(
      context,
      title: l10n.kidsModeVirtualOnlyTitle,
      body: l10n.kidsModeVirtualOnlyBody,
      confirmLabel: l10n.kidsModeVirtualOnlyConfirm,
    );
    if (!confirmed) return;
    lautiSet.kidsModeControls = KidsModeControls.list;
  }
  unawaited(OnboardingService.instance.markKidsModeStarted());
  lautiSet.markKidsModeStarted();
  lautiSet.lauti.setMode(LautiMode.kid);
}

/// Kids Mode settings of [lautiSet], pinned above its card list ([child]).
/// Collapsed, the header shows the title and two captioned values: the
/// controls the child gets and the maximum volume. Tapping it opens a panel with the choices and a volume slider,
/// which floats over [child] instead of pushing it down.
class KidsModeSettingsPanel extends StatefulWidget {
  final LautiSet lautiSet;
  final Widget child;
  final SettingsPanelOpen? open;

  const KidsModeSettingsPanel(
      {super.key, required this.lautiSet, required this.child, this.open});

  @override
  State<KidsModeSettingsPanel> createState() => _KidsModeSettingsPanelState();
}

class _KidsModeSettingsPanelState extends State<KidsModeSettingsPanel> {
  @override
  void initState() {
    super.initState();
    widget.lautiSet.onModified(_update);
  }

  @override
  void dispose() {
    widget.lautiSet.deregisterOnModified(_update);
    super.dispose();
  }

  void _update() {
    if (mounted) setState(() {});
  }

  static String _label(AppLocalizations l10n, KidsModeControls c) =>
      switch (c) {
        KidsModeControls.none => l10n.kidsModeControlsNone,
        KidsModeControls.buttons => l10n.kidsModeControlsButtons,
        KidsModeControls.list => l10n.kidsModeControlsList,
      };

  static String _description(AppLocalizations l10n, KidsModeControls c) =>
      switch (c) {
        KidsModeControls.none => l10n.kidsModeControlsNoneDescription,
        KidsModeControls.buttons => l10n.kidsModeControlsButtonsDescription,
        KidsModeControls.list => l10n.kidsModeControlsListDescription,
      };

  static IconData _icon(KidsModeControls c) => switch (c) {
        KidsModeControls.none => Icons.nfc,
        KidsModeControls.buttons => Icons.play_circle_outline,
        KidsModeControls.list => Icons.view_list_outlined,
      };

  IconData get _volumeIcon {
    final v = widget.lautiSet.maxVolume;
    if (v <= 0.3) return Icons.volume_mute;
    if (v <= 0.6) return Icons.volume_down;
    return Icons.volume_up;
  }

  String get _volumePercent => '${(widget.lautiSet.maxVolume * 100).round()} %';

  /// Volume icon and percentage in a fixed width (sized for "100 %"), so the
  /// row doesn't shift as the level or the icon changes.
  Widget _volumeLabel(BuildContext context, Color color) {
    final style = (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
        .copyWith(
            color: color, fontFeatures: const [FontFeature.tabularFigures()]);
    final widest = TextPainter(
      text: TextSpan(text: '100 %', style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    // The Material glyphs place the speaker further right the fewer arcs
    // they have (x = 3 / 5 / 7 of 24), so shift it back to keep the speaker
    // in place while the arcs come and go.
    const iconSize = 20.0;
    final speakerX = switch (_volumeIcon) {
      Icons.volume_mute => 7.0,
      Icons.volume_down => 5.0,
      _ => 3.0,
    };
    return Row(
      key: const ValueKey('kidsModeVolumeLabel'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform.translate(
          offset: Offset(-(speakerX - 3) / 24 * iconSize, 0),
          child: Icon(_volumeIcon, size: iconSize, color: color),
        ),
        const SizedBox(width: 4),
        SizedBox(
          width: widest.width.ceilToDouble() + 1,
          child: Text(_volumePercent,
              style: style, textAlign: TextAlign.right, maxLines: 1),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final set = widget.lautiSet;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return PinnedSettingsPanel(
      open: widget.open,
      headerKey: const ValueKey('kidsModeSettingsHeader'),
      panelKey: const ValueKey('kidsModeSettingsPanel'),
      barrierKey: const ValueKey('kidsModeSettingsBarrier'),
      // Both the controls and the volume are Kids Mode settings.
      title: l10n.titleKidsMode,
      summary: Row(
        children: [
          Expanded(
            child: SettingsPanelValue(
              caption: l10n.kidsModeControlsCaption,
              icon: _icon(set.kidsModeControls),
              label: _label(l10n, set.kidsModeControls),
            ),
          ),
          const SizedBox(width: 8),
          SettingsPanelValue(
            caption: l10n.kidsModeVolumeCaption,
            alignment: CrossAxisAlignment.end,
            value: _volumeLabel(context, muted),
          ),
        ],
      ),
      panel: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          RadioGroup<KidsModeControls>(
            groupValue: set.kidsModeControls,
            onChanged: (value) {
              if (value != null) set.kidsModeControls = value;
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final c in KidsModeControls.values)
                  RadioListTile<KidsModeControls>(
                    key: ValueKey('kidsModeControls-${c.name}'),
                    value: c,
                    dense: true,
                    secondary: Icon(_icon(c)),
                    title: Text(_label(l10n, c)),
                    subtitle: Text(_description(l10n, c)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Tooltip(
                  message: l10n.labelMaxVolume,
                  child: const Icon(Icons.volume_mute),
                ),
                Expanded(
                  child: Slider(
                    value: ((set.maxVolume * 10).round() / 10).clamp(0.1, 1.0),
                    min: 0.1,
                    max: 1.0,
                    divisions: 9,
                    label: _volumePercent,
                    onChanged: set.setMaxVolume,
                  ),
                ),
                const Icon(Icons.volume_up),
              ],
            ),
          ),
        ],
      ),
      child: widget.child,
    );
  }
}
