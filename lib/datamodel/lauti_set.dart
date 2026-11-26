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

class LautiSet {
  final String setId;
  KidsModeControls _kidsModeControls = KidsModeControls.none;
  double _maxVolume = 1.0;
  List<LautiCard> cards = [];
  final List<Function()> _onModified = [];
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
    final isSameCardAlreadyPlaying =
        _currentlyPlayingCardId == cardId && lauti.audio.isPlaying();

    if (isSameCardAlreadyPlaying) {
      // Only a quick re-attach that follows an earlier pling counts as a
      // deliberate double-tap-to-restart. A re-attach that follows the
      // initial start (no pling yet) always just plings, no matter how
      // soon it happens — that's not a double-tap, the song just started.
      final isDoubleTap = _lastPlingAt != null &&
          now.difference(_lastPlingAt!) < _restartWindow;
      if (!isDoubleTap) {
        _lastPlingAt = now;
        lauti.audio.playPling();
        return;
      }
      _lastPlingAt = null;
    } else {
      _lastPlingAt = null;
    }

    LautiCard card = cards[indexOfCard];
    card.lastAttached = now;
    unawaited(_save());
    card.incrementCardAttachCounter();
    unawaited(StatsService.instance.incrementCardsPlayed());
    cards.sort((a, b) => -a.lastAttached.compareTo(b.lastAttached));
    _currentlyPlayingCardId = cardId;
    lauti.history.addPlaylist(card.playlist);
    lauti.audio.playPlaylist(card.playlist, volume: _maxVolume);
    _raiseOnModified();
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
      return;
    }

    // New card
    LautiCard card = LautiCard.create(set: this, cardId: cardId);
    cards.insert(0, card);
    cards.sort((a, b) => -a.lastAttached.compareTo(b.lastAttached));
    unawaited(_saveNewCard(card));
    _raiseOnModified();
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

  const LautiSetWidget({super.key, required this.lautiSet});

  @override
  State<LautiSetWidget> createState() => _LautiSetWidgetState();
}

class _LautiSetWidgetState extends State<LautiSetWidget> {
  Timer? _refreshTimer;
  final Set<String> _pendingDeleteCardIds = {};

  @override
  void initState() {
    super.initState();
    widget.lautiSet.onModified(_updateUi);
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
            physics: const AlwaysScrollableScrollPhysics(),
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
                    onPlay: () {
                      card.set.lauti.audio.playPlaylist(card.playlist,
                          volume: card.set.maxVolume);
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
    widget.lautiSet.lauti.deregisterOnModeChanged(_onModeChanged);
    super.dispose();
  }
}

/// Validates preconditions and switches [lautiSet]'s [Lauti] into Kids Mode.
/// Shared by the Start Kids Mode FAB on every page that displays a set.
void startKidsMode(BuildContext context, LautiSet lautiSet) {
  if (lautiSet.cards.isEmpty) {
    Message(AppLocalizations.of(context)!.msgNoCardsInSet)
        .showSnackBar(context);
    return;
  }
  final hasAnyMedia = lautiSet.cards.any((c) => c.playlist.media.isNotEmpty);
  if (!hasAnyMedia) {
    Message(AppLocalizations.of(context)!.msgNoMediaInSet)
        .showSnackBar(context);
    return;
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

  const KidsModeSettingsPanel(
      {super.key, required this.lautiSet, required this.child});

  @override
  State<KidsModeSettingsPanel> createState() => _KidsModeSettingsPanelState();
}

class _KidsModeSettingsPanelState extends State<KidsModeSettingsPanel> {
  bool _open = false;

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

  void _toggle() => setState(() => _open = !_open);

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

  /// "Kids Mode", the title of the row: both the controls and the volume
  /// are Kids Mode settings.
  Widget _title(BuildContext context, AppLocalizations l10n) => Text(
        l10n.titleKidsMode,
        style: Theme.of(context)
            .textTheme
            .bodyLarge
            ?.copyWith(fontWeight: FontWeight.bold),
      );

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

  Widget _header(BuildContext context, AppLocalizations l10n) {
    final set = widget.lautiSet;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final caption = theme.textTheme.bodySmall?.copyWith(color: muted);
    return InkWell(
      key: const ValueKey('kidsModeSettingsHeader'),
      onTap: _toggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: _title(context, l10n)),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: const Icon(Icons.expand_more),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l10n.kidsModeControlsCaption, style: caption),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(_icon(set.kidsModeControls),
                              size: 20, color: muted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _label(l10n, set.kidsModeControls),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n.kidsModeVolumeCaption, style: caption),
                    const SizedBox(height: 2),
                    _volumeLabel(context, muted),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _panel(BuildContext context, AppLocalizations l10n) {
    final set = widget.lautiSet;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('kidsModeSettingsPanel'),
      elevation: 3,
      color: scheme.surfaceContainer,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(12))),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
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
                      value:
                          ((set.maxVolume * 10).round() / 10).clamp(0.1, 1.0),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        _header(context, l10n),
        const Divider(height: 1),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: widget.child),
              if (_open) ...[
                // Tapping the list behind the panel closes it.
                Positioned.fill(
                  child: GestureDetector(
                    key: const ValueKey('kidsModeSettingsBarrier'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggle,
                    child:
                        ColoredBox(color: Colors.black.withValues(alpha: 0.2)),
                  ),
                ),
                Positioned(
                    top: 0, left: 0, right: 0, child: _panel(context, l10n)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
