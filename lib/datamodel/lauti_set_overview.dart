import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lauti/card_settings.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/export_import/lauti_exporter.dart';
import 'package:lauti/export_import/lauti_importer.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/message/msg.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/pages/lauti_page.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/sync/ui/coupling_ui.dart';
import 'package:lauti/widgets/audio_player_bar.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';
import 'package:lauti/widgets/pinned_settings_panel.dart';

class LautiSetOverview {
  final Lauti lauti;
  bool _isLoaded = false;
  void Function()? _onAddSetRequested;
  void Function()? _onImportRequested;
  void Function()? _onSwitchToCardsRequested;
  void Function()? _onChanged;

  LautiSetOverview({required this.lauti});

  bool get isLoaded => _isLoaded;

  List<LautiSet> get sets =>
      lauti.getSets().where((s) => s.setId.isNotEmpty).toList();

  Future<void> load() async {
    if (_isLoaded) return;
    _isLoaded = true;
    final records = await LautiRepository.instance.loadAllSets();
    for (final record in records) {
      final set = lauti.getOrCreateSet(record.setId);
      set.applyRecord(record);
    }
  }

  /// Reloads the sets from the database (e.g. after a coupled set was
  /// received) and lets the overview show them.
  Future<void> reload() async {
    _isLoaded = false;
    await load();
    _onChanged?.call();
  }

  void registerOnChanged(void Function()? callback) {
    _onChanged = callback;
  }

  void _registerOnAddSetRequested(void Function() callback) {
    _onAddSetRequested = callback;
  }

  void _registerOnImportRequested(void Function() callback) {
    _onImportRequested = callback;
  }

  void registerOnSwitchToCards(void Function() callback) {
    _onSwitchToCardsRequested = callback;
  }

  void addSet(String setId) {
    final newSet = lauti.getOrCreateSet(setId);
    unawaited(LautiRepository.instance.saveSet(SetRecord(
      setId: setId,
      kidsModeControls: newSet.kidsModeControls,
      maxVolume: newSet.maxVolume,
    )));
  }

  void removeSet(String setId) {
    lauti.removeSet(setId);
    unawaited(LautiRepository.instance
        .deleteSet(setId)
        .then((_) => SubsonicCache.instance.pruneUnused()));
  }

  void requestAddSet() {
    if (_onAddSetRequested != null) {
      _onAddSetRequested!();
    }
  }

  void requestImport() {
    if (_onImportRequested != null) {
      _onImportRequested!();
    }
  }

  void requestSwitchToCards() {
    _onSwitchToCardsRequested?.call();
  }

  Future<void> moveToCards(String sourceSetId) async {
    const targetSetId = '';
    final source = lauti.getOrCreateSet(sourceSetId);
    await source.load();

    final target = lauti.getOrCreateSet(targetSetId);
    await target.load();

    final repo = LautiRepository.instance;
    for (final card in List.from(target.cards)) {
      await repo.deleteCard(card.cardId, targetSetId);
    }
    target.cards.clear();
    final idBase = DateTime.now().millisecondsSinceEpoch;
    for (int i = 0; i < source.cards.length; i++) {
      final card = source.cards[i];
      final newPlaylistId = idBase + i;
      await repo.savePlaylist(PlaylistRecord(
        playlistId: newPlaylistId,
        cardId: card.cardId,
        setId: targetSetId,
        isVirtual: card.isVirtual,
        name: card.playlist.name,
        sort: card.playlist.sort,
      ));
      await repo.saveCard(CardRecord(
        cardId: card.cardId,
        setId: targetSetId,
        isVirtual: card.isVirtual,
        lastAttached: card.lastAttached,
        cardAttachCounter: card.cardAttachCounter,
        playlistId: newPlaylistId,
      ));
      for (int j = 0; j < card.playlist.media.length; j++) {
        final m = card.playlist.media[j];
        await repo.saveMedia(MediaRecord(
          mediaId: idBase + i * 10000 + j,
          playlistId: newPlaylistId,
          position: m.position,
          type: m.type,
          url: m.url,
          name: m.name,
          durationInSeconds: m.durationInSeconds,
          rssOption: m.rssOption,
          albumId: m.albumId,
          coverArtId: m.coverArtId,
          artist: m.artist,
        ));
      }
    }

    await target.reload();
  }

  Future<void> cloneSetAs(String sourceSetId, String targetSetId) async {
    final source = lauti.getOrCreateSet(sourceSetId);
    await source.load();

    final repo = LautiRepository.instance;
    await repo.saveSet(SetRecord(
      setId: targetSetId,
      kidsModeControls: source.kidsModeControls,
      maxVolume: source.maxVolume,
    ));

    final idBase = DateTime.now().millisecondsSinceEpoch;
    for (int i = 0; i < source.cards.length; i++) {
      final card = source.cards[i];
      final newPlaylistId = idBase + i;
      await repo.savePlaylist(PlaylistRecord(
        playlistId: newPlaylistId,
        cardId: card.cardId,
        setId: targetSetId,
        isVirtual: card.isVirtual,
        name: card.playlist.name,
        sort: card.playlist.sort,
      ));
      await repo.saveCard(CardRecord(
        cardId: card.cardId,
        setId: targetSetId,
        isVirtual: card.isVirtual,
        lastAttached: card.lastAttached,
        cardAttachCounter: card.cardAttachCounter,
        playlistId: newPlaylistId,
      ));
      for (int j = 0; j < card.playlist.media.length; j++) {
        final m = card.playlist.media[j];
        await repo.saveMedia(MediaRecord(
          mediaId: idBase + i * 10000 + j,
          playlistId: newPlaylistId,
          position: m.position,
          type: m.type,
          url: m.url,
          name: m.name,
          durationInSeconds: m.durationInSeconds,
          rssOption: m.rssOption,
          albumId: m.albumId,
          coverArtId: m.coverArtId,
          artist: m.artist,
        ));
      }
    }

    final newSet = lauti.getOrCreateSet(targetSetId);
    newSet.applyRecord(SetRecord(
      setId: targetSetId,
      kidsModeControls: source.kidsModeControls,
      maxVolume: source.maxVolume,
    ));
  }
}

class LautiSetOverviewWidget extends StatefulWidget {
  final Lauti lauti;

  const LautiSetOverviewWidget({super.key, required this.lauti});

  @override
  LautiSetOverviewWidgetState createState() => LautiSetOverviewWidgetState();
}

class LautiSetOverviewWidgetState extends State<LautiSetOverviewWidget> {
  final Set<String> _pendingDeleteSetIds = {};

  void _addSet(String setId) {
    widget.lauti.setOverview.addSet(setId);
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _load();
    widget.lauti.setOverview._registerOnAddSetRequested(() {
      final l10n = AppLocalizations.of(context)!;
      showNameSheet(
        context,
        title: l10n.textCreateSet,
        confirmLabel: l10n.buttonAdd,
        existingNames:
            widget.lauti.setOverview.sets.map((s) => s.setId).toSet(),
      ).then((name) {
        if (name != null && mounted) _addSet(name);
      });
      setState(() {});
    });
    widget.lauti.setOverview._registerOnImportRequested(_importSet);
    widget.lauti.setOverview.registerOnChanged(_onSetsChanged);
  }

  void _onSetsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.lauti.setOverview.registerOnChanged(null);
    super.dispose();
  }

  Future<void> _importSet() async {
    // No extension filter here: `.lauti`/`.zip` can't be turned into a working
    // native selection rule (zenity/GLib ignores file_picker's case-insensitive
    // glob classes on Linux; Android's SAF greys out the unknown extension), so
    // filtering just makes the files unclickable. The pick is validated below
    // via LautiImporter.readSuggestedName() / importSet() instead.
    final result = await FilePicker.platform.pickFiles();
    if (result == null || result.files.isEmpty) return;
    final filePath = result.files.first.path;
    if (filePath == null) return;

    final suggestedName = await LautiImporter.readSuggestedName(filePath);
    if (!mounted) return;
    if (suggestedName == null) {
      Message(AppLocalizations.of(context)!.errorInvalidSetFile)
          .showSnackBar(context);
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final name = await showNameSheet(
      context,
      title: l10n.textImportSet,
      confirmLabel: l10n.buttonConfirm,
      initialText: suggestedName,
    );

    if (name == null || !mounted) return;

    try {
      await LautiImporter.importSet(filePath, name);
    } catch (_) {
      if (mounted) {
        Message(AppLocalizations.of(context)!.errorInvalidSetFile)
            .showSnackBar(context);
      }
      return;
    }
    await widget.lauti.setOverview.reload();
    // Files exported before covers were stored carry no cover ids; fetch them
    // now, then download all covers.
    final backfills = <Future<void>>[
      for (final set in widget.lauti.setOverview.sets)
        if (set.setId == name)
          for (final card in set.cards)
            for (final media in card.playlist.media) ...[
              media.refreshSubsonicInfoIfMissing(),
              media.refreshRssInfoIfMissing(),
              media.refreshLocalCoverIfMissing(),
              media.refreshLocalTitleIfMissing(),
            ],
    ];
    unawaited(Future.wait(backfills)
        .then((_) => SubsonicCoverCache.instance.cacheAll()));
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _load() async {
    await widget.lauti.setOverview.load();
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.lauti.setOverview.isLoaded) {
      return const SizedBox.shrink();
    }
    final sets = widget.lauti.setOverview.sets
        .where((s) => !_pendingDeleteSetIds.contains(s.setId))
        .toList();
    if (sets.isEmpty) {
      return LautiEmptyState(
        imageAsset: 'assets/images/NoSetsYet.png',
        message: AppLocalizations.of(context)!.textSetOverview,
      );
    }
    return ListView.builder(
      itemCount: sets.length,
      itemBuilder: (context, index) {
        final set = sets[index];
        return Padding(
            key: ValueKey('Set_${set.setId}'),
            padding: const EdgeInsets.only(top: 8),
            child: SwipeActionListItem(
              onDelete: () {
                setState(() => _pendingDeleteSetIds.add(set.setId));
                _deleteSetWithUndo(set.setId);
              },
              child: LautiSetOverviewItemWidget(
                  lauti: widget.lauti, setId: set.setId),
            ));
      },
    );
  }

  Future<void> _deleteSetWithUndo(String setId) async {
    final l10n = AppLocalizations.of(context)!;
    final undo = await UndoMessage(l10n.snackbarSetDeleted, l10n.buttonUndo)
        .showUndoSnackBar(context);
    if (undo) {
      if (mounted) setState(() => _pendingDeleteSetIds.remove(setId));
    } else {
      widget.lauti.setOverview.removeSet(setId);
      // Already gone from widget.lauti.setOverview.sets now, so the filter
      // in build() no longer needs it — clear it so it can't permanently
      // hide a future set that happens to reuse this id.
      if (mounted) setState(() => _pendingDeleteSetIds.remove(setId));
    }
  }
}

class LautiSetOverviewItemWidget extends StatefulWidget {
  final String setId;
  final Lauti lauti;

  const LautiSetOverviewItemWidget(
      {super.key, required this.lauti, required this.setId});

  @override
  State<LautiSetOverviewItemWidget> createState() =>
      _LautiSetOverviewItemWidgetState();
}

class _LautiSetOverviewItemWidgetState
    extends State<LautiSetOverviewItemWidget> {
  late LautiSet _set;

  @override
  void initState() {
    super.initState();
    _set = widget.lauti.getSets().firstWhere(
          (s) => s.setId == widget.setId,
          orElse: () => LautiSet(lauti: widget.lauti, setId: widget.setId),
        );
    _set.onModified(_updateUi);
    // Also announces cover ids filled in while the row is showing.
    SubsonicCoverCache.instance.revision.addListener(_updateUi);
    _set.load().then((_) => _updateUi());
  }

  void _updateUi() {
    if (mounted) setState(() {});
  }

  Future<void> _navigateToSet(BuildContext context) async {
    widget.lauti.chooseSet(widget.setId);
    widget.lauti.setSetPageOpen(true);
    await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => LautiSetPageWidget(lauti: widget.lauti),
        ));
    widget.lauti.setSetPageOpen(false);
    widget.lauti.chooseSet('');
    // Playlist edits inside the set (and so its covers) don't notify the set.
    _updateUi();
  }

  @override
  Widget build(BuildContext context) {
    return LautiListRow(
      avatarId: widget.setId,
      avatar: SetCoverAvatar(widget.setId, coverArtIds: _set.coverArtIds),
      onTap: () => _navigateToSet(context),
      content: Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    widget.setId,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      overflow: TextOverflow.ellipsis,
                    ),
                    maxLines: 1,
                  ),
                ),
                const SizedBox(width: 6),
                CouplingStateIcon(
                    setId: widget.setId, size: 16, pullOnTap: false),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              AppLocalizations.of(context)!.setCardCount(_set.cards.length),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      // Same spacing as a card row without audio, so the chevrons line up;
      // the whole row opens the set, so there's no divider.
      trailing: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: 12),
          SwipeRevealFade(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [SizedBox(width: 8), RowChevron()],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _set.deregisterOnModified(_updateUi);
    SubsonicCoverCache.instance.revision.removeListener(_updateUi);
    super.dispose();
  }
}

class LautiSetPageWidget extends StatefulWidget {
  final Lauti lauti;

  const LautiSetPageWidget({super.key, required this.lauti});

  @override
  State<LautiSetPageWidget> createState() => _LautiSetPageWidgetState();
}

class _LautiSetPageWidgetState extends State<LautiSetPageWidget> {
  final _settingsOpen = SettingsPanelOpen();

  Lauti get lauti => widget.lauti;

  @override
  void dispose() {
    _settingsOpen.dispose();
    super.dispose();
  }

  Future<void> _moveToCards(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showConfirmSheet(
      context,
      title: l10n.textMoveToCardsConfirmTitle,
      body: l10n.textMoveToCardsConfirmBody,
      confirmLabel: l10n.buttonConfirm,
    );
    if (!confirmed || !context.mounted) return;

    final setId = lauti.currentSet.setId;
    await lauti.setOverview.moveToCards(setId);
    lauti.chooseSet('');
    lauti.setOverview.requestSwitchToCards();
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return LautiStackedModeWidget(
        lauti: lauti,
        body: Scaffold(
            appBar: LautiAppBar(
              title: CoupledTitle(
                  setId: lauti.currentSet.setId, title: lauti.currentSet.setId),
              actions: [
                AddVirtualCardButton(lauti: lauti),
                IconButton(
                  icon: const Icon(Icons.more_vert),
                  onPressed: () {
                    final l10n = AppLocalizations.of(context)!;
                    showMenuSheet(
                      context,
                      entries: [
                        LautiMenuEntry(Icons.move_up, l10n.textMoveToCards,
                            () => _moveToCards(context)),
                      ],
                      sharing: [
                        LautiMenuEntry(Icons.share_outlined, l10n.textShareSet,
                            () => LautiExporter.exportSet(lauti.currentSet)),
                        ...couplingMenuEntries(context, lauti.currentSet.setId),
                      ],
                    );
                  },
                ),
              ],
            ),
            floatingActionButton: HideWhileSettingsOpen(
              open: _settingsOpen,
              child: FloatingActionButton.extended(
                icon: const Icon(Icons.play_arrow),
                label: Text(AppLocalizations.of(context)!.startKidsMode),
                onPressed: () => startKidsMode(context, lauti.currentSet),
              ),
            ),
            bottomNavigationBar: AudioPlayerBar(lauti: lauti),
            body: LautiSetWidget(
                key: ValueKey('LautiSetWidget${lauti.currentSet.setId}'),
                settingsOpen: _settingsOpen,
                lautiSet: lauti.currentSet)));
  }
}
