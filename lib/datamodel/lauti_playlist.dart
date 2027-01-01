import 'dart:async';

import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:flutter/material.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'package:lauti/card_settings.dart';
import 'package:lauti/datamodel/lauti_recorder.dart';
import 'package:lauti/features.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_media_selection.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/message/msg.dart';
import 'package:lauti/onboarding/onboarding_service.dart';
import 'package:lauti/datamodel/lauti_rss_sheet.dart';
import 'package:lauti/navidrome/navidrome_search_sheet.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/permission_util.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/widgets/audio_player_bar.dart';
import 'package:lauti/widgets/nfc_link.dart';
import 'package:lauti/widgets/pinned_settings_panel.dart';

class LautiPlaylist {
  final LautiCard card;
  final int _playlistId;
  String _name = '';
  final List<LautiMedia> _media = [];
  final List<Function()> _onModifyCallbacks = [];
  PlaylistSort _sort = PlaylistSort.inOrder;
  PlaylistRepeat _repeat = PlaylistRepeat.once;
  bool _resumeEnabled = false;
  int? _resumeMediaId;
  Duration _resumePosition = Duration.zero;
  bool _isPersistedToDb = false;

  LautiPlaylist({
    required this.card,
    required int playlistId,
  }) : _playlistId = playlistId;

  factory LautiPlaylist.fromRecord({
    required LautiCard card,
    required PlaylistRecord record,
  }) {
    final playlist = LautiPlaylist(card: card, playlistId: record.playlistId);
    playlist._name = record.name;
    playlist._sort = record.sort;
    playlist._repeat = record.repeat;
    playlist._resumeEnabled = record.resumeEnabled;
    playlist._resumeMediaId = record.resumeMediaId;
    playlist._resumePosition = Duration(milliseconds: record.resumePositionMs);
    playlist._isPersistedToDb = true;
    return playlist;
  }

  void addMediaFromRecord(MediaRecord record) {
    _media.add(LautiMedia.fromRecord(playlist: this, record: record));
  }

  int get playlistId => _playlistId;
  String get name => _name;

  List<LautiMedia> get media {
    return _media
        .where((m) => m.modifyIndicator != LautiModifyIndicator.delete)
        .toList();
  }

  PlaylistSort get sort => _sort;
  set sort(PlaylistSort value) {
    _sort = value;
    _modify();
    if (_isPersistedToDb) unawaited(_save());
  }

  PlaylistRepeat get repeat => _repeat;
  set repeat(PlaylistRepeat value) {
    _repeat = value;
    _modify();
    if (_isPersistedToDb) unawaited(_save());
  }

  /// Whether playing the playlist continues where it stopped last time
  /// (see [resumeMediaId] / [resumePosition]) instead of from the top.
  bool get resumeEnabled => _resumeEnabled;
  set resumeEnabled(bool value) {
    _resumeEnabled = value;
    if (!value) {
      _resumeMediaId = null;
      _resumePosition = Duration.zero;
    }
    _modify();
    if (_isPersistedToDb) unawaited(_save());
  }

  /// The item playback stopped in last time, or null to start from the top.
  int? get resumeMediaId => _resumeMediaId;
  Duration get resumePosition => _resumePosition;

  /// Remembers where playback is (written by [LautiAudio] while it plays).
  /// Saved without a change notification, since it changes every few seconds.
  void setResumePoint(int mediaId, Duration position) {
    if (_resumeMediaId == mediaId && _resumePosition == position) return;
    _resumeMediaId = mediaId;
    _resumePosition = position;
    if (_isPersistedToDb) {
      unawaited(LautiRepository.instance
          .saveResumePoint(_playlistId, mediaId, position.inMilliseconds));
    }
  }

  /// Forgets the resume point, so the next start begins at the first item.
  void clearResumePoint() {
    if (_resumeMediaId == null && _resumePosition == Duration.zero) return;
    _resumeMediaId = null;
    _resumePosition = Duration.zero;
    if (_isPersistedToDb) {
      unawaited(LautiRepository.instance.saveResumePoint(_playlistId, null, 0));
    }
  }

  void onModify(Function()? callback) {
    if (callback != null) {
      _onModifyCallbacks.add(callback);
    }
  }

  void offModify(Function()? callback) {
    if (callback != null) {
      _onModifyCallbacks.remove(callback);
    }
  }

  void _modify() {
    for (var callback in List.of(_onModifyCallbacks)) {
      callback();
    }
  }

  /// Lets items report async changes (e.g. backfilled album info) to
  /// listeners of the playlist, such as the card row's avatar.
  void notifyModified() => _modify();

  /// Cover to show for the card: set only when every item is a music-server
  /// song from one album, every item is a podcast with the same cover, or
  /// every item is a local file with the same embedded cover; otherwise null
  /// (pixel-art avatar).
  String? get singleAlbumCoverArtId {
    final items = media;
    if (items.isEmpty) return null;
    final first = items.first;
    final coverArtId = first.coverArtId;
    if (coverArtId.isEmpty) return null;
    switch (first.type) {
      case LautiMediaType.subsonic:
        if (first.albumId.isEmpty) return null;
        for (final m in items) {
          if (m.type != LautiMediaType.subsonic || m.albumId != first.albumId) {
            return null;
          }
        }
        return coverArtId;
      case LautiMediaType.rss:
      case LautiMediaType.local:
        for (final m in items) {
          if (m.type != first.type || m.coverArtId != coverArtId) {
            return null;
          }
        }
        return coverArtId;
      default:
        return null;
    }
  }

  set name(String newName) {
    _name = newName;
    _modify();
    if (_isPersistedToDb) unawaited(_save());
  }

  Future<void> load() async {
    // Media is loaded eagerly in LautiSet.load(); this is a no-op if already done.
  }

  LautiMedia createMedia() {
    int maxMediaId = _media.isEmpty
        ? 0
        : _media.map((m) => m.mediaId).reduce((a, b) => a > b ? a : b);
    int maxPosition = _media.isEmpty
        ? 0
        : _media.map((m) => m.position).reduce((a, b) => a > b ? a : b);
    final media = LautiMedia(
      playlist: this,
      mediaId: maxMediaId + 1,
      position: maxPosition + 1,
      modifyIndicator: LautiModifyIndicator.insert,
    );
    _media.add(media);
    if (_isPersistedToDb) {
      unawaited(media.saveToDb());
    }
    _modify();
    return media;
  }

  bool isWebview() {
    for (int i = 0; i < media.length; i++) {
      if (media[i].type == LautiMediaType.webview) {
        return true;
      }
    }
    return false;
  }

  void reorderMedia(LautiMedia item, int newIndex) {
    final ordered = media;
    final oldIndex = ordered.indexWhere((m) => m.mediaId == item.mediaId);
    if (oldIndex == -1 || oldIndex == newIndex) {
      return;
    }
    ordered.removeAt(oldIndex);
    ordered.insert(newIndex, item);
    _media
      ..clear()
      ..addAll(ordered);
    for (var i = 0; i < _media.length; i++) {
      _media[i].position = i;
    }
    _modify();
  }

  void deleteMedia(LautiMedia media) {
    for (final m in _media) {
      if (m.mediaId == media.mediaId) {
        m.markAsDeleted();
      }
    }
    _media.removeWhere((m) => m.mediaId == media.mediaId);
    if (_isPersistedToDb) {
      unawaited(_deleteMediaFromDb(media));
    }
    if (_media.isEmpty) {
      _name = '';
    }
    _modify();
  }

  Future<void> _deleteMediaFromDb(LautiMedia media) async {
    await LautiRepository.instance.deleteMedia(media.mediaId, _playlistId);
    if (media.type == LautiMediaType.subsonic ||
        media.type == LautiMediaType.rss) {
      await SubsonicCache.instance.pruneUnused();
    }
  }

  /// A stable fingerprint of this playlist's user-visible content — its name
  /// and its media items (type, url, rss option) in playback order. History
  /// stores this at play time and compares it later to flag entries whose
  /// playlist was edited afterwards.
  ///
  /// Deliberately excludes media names and durations (both loaded async, so
  /// they would churn the signature right after an item is added) and the
  /// playback settings (sort, repeat, resume: toggling shuffle is not
  /// "changing the playlist").
  String contentSignature() {
    final ordered = [...media]
      ..sort((a, b) => a.position.compareTo(b.position));
    final lines = <String>[
      'v1',
      'name=$_name',
      for (final m in ordered) '${m.type.name}|${m.url}|${m.rssOption.name}',
    ];
    return lines.join('\n');
  }

  PlaylistRecord _toRecord() => PlaylistRecord(
        playlistId: _playlistId,
        cardId: card.cardId,
        setId: card.set.setId,
        isVirtual: card.isVirtual,
        name: _name,
        sort: _sort,
        repeat: _repeat,
        resumeEnabled: _resumeEnabled,
        resumeMediaId: _resumeMediaId,
        resumePositionMs: _resumePosition.inMilliseconds,
      );

  Future<void> _save() => LautiRepository.instance.savePlaylist(_toRecord());

  Future<void> saveToDb() => _save();

  void markPersistedToDb() {
    _isPersistedToDb = true;
  }
}

class PlaylistWidget extends StatefulWidget {
  final LautiPlaylist playlist;

  const PlaylistWidget({super.key, required this.playlist});

  @override
  State<PlaylistWidget> createState() => _PlaylistWidgetState();
}

class _PlaylistWidgetState extends State<PlaylistWidget> {
  final Set<int> _pendingDeleteMediaIds = {};
  final _settingsOpen = SettingsPanelOpen();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    setState(() {});
  }

  late final TextEditingController _titleController =
      TextEditingController(text: widget.playlist.name);
  final FocusNode _titleFocus = FocusNode();

  void _onModify() {
    if (!mounted) return;
    // Follow outside renames (e.g. sync) unless the user is typing.
    if (!_titleFocus.hasFocus &&
        _titleController.text != widget.playlist.name) {
      _titleController.text = widget.playlist.name;
    }
    setState(() {});
  }

  /// Saves the title without needing Enter: on focus loss and on leaving.
  void _saveTitle() {
    final name = _titleController.text;
    if (name != widget.playlist.name) widget.playlist.name = name;
  }

  void _onTitleFocusChange() {
    if (!_titleFocus.hasFocus) _saveTitle();
  }

  @override
  void initState() {
    super.initState();
    widget.playlist.onModify(_onModify);
    _titleFocus.addListener(_onTitleFocusChange);
  }

  @override
  void dispose() {
    widget.playlist.offModify(_onModify);
    _saveTitle();
    _settingsOpen.dispose();
    _titleFocus.dispose();
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visibleMedia = widget.playlist.media
        .where((m) => !_pendingDeleteMediaIds.contains(m.mediaId))
        .toList();
    return Scaffold(
      appBar: LautiAppBar(
        title: TextField(
          controller: _titleController,
          focusNode: _titleFocus,
          onTapOutside: (_) => _titleFocus.unfocus(),
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: AppLocalizations.of(context)!.hintNewPlaylist,
          ),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
          onSubmitted: (_) => _saveTitle(),
        ),
      ),
      floatingActionButton: HideWhileSettingsOpen(
        open: _settingsOpen,
        child: LautiSpeedDial(playlist: widget.playlist),
      ),
      bottomNavigationBar:
          AudioPlayerBar(lauti: widget.playlist.card.set.lauti),
      body: _withTourHint(
        visibleMedia,
        _withSettings(
          visibleMedia,
          ReorderableListView.builder(
            padding: const EdgeInsets.only(bottom: kFabListClearance),
            onReorderItem: (oldIndex, newIndex) {
              final item = visibleMedia[oldIndex];
              setState(() {
                widget.playlist.reorderMedia(item, newIndex);
              });
            },
            itemCount: visibleMedia.length,
            itemBuilder: (context, index) {
              final media = visibleMedia[index];
              return Padding(
                key: ValueKey(media.mediaId),
                padding: const EdgeInsets.only(top: 8),
                child: SwipeActionListItem(
                  onDelete: () {
                    setState(() => _pendingDeleteMediaIds.add(media.mediaId));
                    _deleteMediaWithUndo(media);
                  },
                  child: LautiMediaWidget(
                    media: media,
                    nowPlaying: widget.playlist.card.set.lauti.audio.nowPlaying,
                    onTap: () {
                      final card = widget.playlist.card;
                      card.set.lauti.audio.playPlaylist(
                        widget.playlist,
                        volume: card.set.maxVolume,
                        startMedia: media,
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// Pins the playback settings above the list. Hidden while there is
  /// nothing to play, and for a Record slot: order, repeat and resume mean
  /// nothing for a single voice message.
  Widget _withSettings(List<LautiMedia> visibleMedia, Widget list) {
    return PlaylistSettingsPanel(
        playlist: widget.playlist,
        showPlayback: visibleMedia.isNotEmpty &&
            !visibleMedia.any((m) => m.type == LautiMediaType.record),
        open: _settingsOpen,
        child: list);
  }

  /// While the inline tour is active, shows the next step under the list.
  Widget _withTourHint(List<LautiMedia> visibleMedia, Widget list) {
    if (!OnboardingService.instance.tourActive) return list;
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Expanded(child: list),
        TourStepArea(
          text: visibleMedia.isEmpty
              ? l10n.tourStepPlaylistAddAudio
              : l10n.tourStepPlaylistGoBack,
        ),
      ],
    );
  }

  Future<void> _deleteMediaWithUndo(LautiMedia media) async {
    final l10n = AppLocalizations.of(context)!;
    final undo = await UndoMessage(l10n.snackbarMediaDeleted, l10n.buttonUndo)
        .showUndoSnackBar(context);
    if (undo) {
      if (mounted) {
        setState(() => _pendingDeleteMediaIds.remove(media.mediaId));
      }
    } else {
      widget.playlist.deleteMedia(media);
      // Already gone from widget.playlist now, so the filter in build() no
      // longer needs it — clear it so it can't permanently hide a future
      // media item that happens to reuse this id.
      if (mounted) {
        setState(() => _pendingDeleteMediaIds.remove(media.mediaId));
      }
    }
  }
}

/// Settings of [playlist] and its card, pinned above the items ([child]), like
/// the Kids Mode settings above a set's cards: whether the card has an NFC tag
/// or is virtual, the order, whether it repeats, and whether it continues
/// where it stopped.
class PlaylistSettingsPanel extends StatefulWidget {
  final LautiPlaylist playlist;
  final Widget child;
  final SettingsPanelOpen? open;

  /// Whether there is anything order, repeat and resume apply to.
  final bool showPlayback;

  const PlaylistSettingsPanel(
      {super.key,
      required this.playlist,
      required this.child,
      this.open,
      this.showPlayback = true});

  @override
  State<PlaylistSettingsPanel> createState() => _PlaylistSettingsPanelState();
}

class _PlaylistSettingsPanelState extends State<PlaylistSettingsPanel> {
  @override
  void initState() {
    super.initState();
    widget.playlist.onModify(_update);
  }

  @override
  void dispose() {
    widget.playlist.offModify(_update);
    super.dispose();
  }

  void _update() {
    if (mounted) setState(() {});
  }

  LautiCard get _card => widget.playlist.card;

  static IconData _typeIcon(bool virtual) =>
      virtual ? Icons.smartphone : Icons.nfc;

  static String _typeShortLabel(AppLocalizations l10n, bool virtual) =>
      virtual ? l10n.textVirtualCard : l10n.cardTypeNfcShort;

  /// Choosing the other type asks for a tag or whether to remove it; the
  /// choice only moves once that is done.
  Future<void> _changeType(bool virtual) async {
    if (virtual == _card.isVirtual) return;
    await (virtual
        ? unlinkCardFromTag(context, _card)
        : linkCardToTag(context, _card));
    _update();
  }

  Widget _typeChoices(AppLocalizations l10n) => RadioGroup<bool>(
        groupValue: _card.isVirtual,
        onChanged: (virtual) {
          if (virtual != null) unawaited(_changeType(virtual));
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final virtual in [false, true])
              RadioListTile<bool>(
                key: ValueKey(virtual ? 'cardType-virtual' : 'cardType-nfc'),
                value: virtual,
                dense: true,
                secondary: Icon(_typeIcon(virtual)),
                title: Text(
                    virtual ? l10n.textCardIsVirtual : l10n.textCardHasTag),
                subtitle: Text(virtual
                    ? l10n.cardTypeVirtualDescription
                    : l10n.cardTypeNfcDescription),
              ),
          ],
        ),
      );

  static String _sortLabel(AppLocalizations l10n, PlaylistSort s) =>
      switch (s) {
        PlaylistSort.inOrder => l10n.playlistOrderInOrder,
        PlaylistSort.shuffle => l10n.playlistOrderShuffle,
      };

  static String _sortDescription(AppLocalizations l10n, PlaylistSort s) =>
      switch (s) {
        PlaylistSort.inOrder => l10n.playlistOrderInOrderDescription,
        PlaylistSort.shuffle => l10n.playlistOrderShuffleDescription,
      };

  static IconData _sortIcon(PlaylistSort s) => switch (s) {
        PlaylistSort.inOrder => Icons.format_list_numbered,
        PlaylistSort.shuffle => Icons.shuffle,
      };

  static String _repeatLabel(AppLocalizations l10n, PlaylistRepeat r) =>
      switch (r) {
        PlaylistRepeat.once => l10n.playlistRepeatOnce,
        PlaylistRepeat.repeat => l10n.playlistRepeatRepeat,
      };

  static String _repeatDescription(AppLocalizations l10n, PlaylistRepeat r) =>
      switch (r) {
        PlaylistRepeat.once => l10n.playlistRepeatOnceDescription,
        PlaylistRepeat.repeat => l10n.playlistRepeatRepeatDescription,
      };

  static IconData _repeatIcon(PlaylistRepeat r) => switch (r) {
        PlaylistRepeat.once => Icons.trending_flat,
        PlaylistRepeat.repeat => Icons.repeat,
      };

  /// A check while playback continues where it stopped, an empty outline
  /// when it always starts from the top.
  static IconData _resumeIcon(bool enabled) =>
      enabled ? Icons.bookmark_added : Icons.bookmark_border;

  /// The order in the collapsed header, where space is short.
  static String _sortShortLabel(AppLocalizations l10n, PlaylistSort s) =>
      switch (s) {
        PlaylistSort.inOrder => l10n.playlistOrderInOrderShort,
        PlaylistSort.shuffle => l10n.playlistOrderShuffle,
      };

  /// Heading over a group of choices in the open panel, the same word as
  /// the value's caption in the collapsed header.
  static Widget _sectionHeading(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(text,
            style: theme.textTheme.labelLarge
                ?.copyWith(color: theme.colorScheme.primary)),
      ),
    );
  }

  static String _onOff(AppLocalizations l10n, bool on) =>
      on ? l10n.playlistValueOn : l10n.playlistValueOff;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final playlist = widget.playlist;
    // Opened from the history, the card may have been deleted or replaced by
    // a sync in the meantime; then there is nothing to link.
    final hasType = _card.set.cards.contains(_card);
    if (!hasType && !widget.showPlayback) return widget.child;
    return PinnedSettingsPanel(
      open: widget.open,
      headerKey: const ValueKey('playlistSettingsHeader'),
      panelKey: const ValueKey('playlistSettingsPanel'),
      barrierKey: const ValueKey('playlistSettingsBarrier'),
      title: l10n.cardSettingsTitle,
      // A heading over each value, like the Kids Mode header, with short
      // words so all four fit on a phone. On narrow ones the labels of type
      // and order are cut off first.
      summary: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (hasType)
            Flexible(
              child: SettingsPanelValue(
                key: const ValueKey('playlistSummaryType'),
                caption: l10n.cardTypeCaption,
                icon: _typeIcon(_card.isVirtual),
                label: _typeShortLabel(l10n, _card.isVirtual),
                labelOptions: [
                  for (final v in [false, true]) _typeShortLabel(l10n, v)
                ],
              ),
            ),
          if (widget.showPlayback) ...[
            if (hasType) const SizedBox(width: 8),
            Flexible(
              child: SettingsPanelValue(
                key: const ValueKey('playlistSummarySort'),
                caption: l10n.playlistOrderCaption,
                icon: _sortIcon(playlist.sort),
                label: _sortShortLabel(l10n, playlist.sort),
                labelOptions: [
                  for (final s in PlaylistSort.values) _sortShortLabel(l10n, s)
                ],
              ),
            ),
            const SizedBox(width: 8),
            SettingsPanelValue(
              key: const ValueKey('playlistSummaryRepeat'),
              caption: l10n.playlistRepeatCaption,
              icon: _repeatIcon(playlist.repeat),
              label: _onOff(l10n, playlist.repeat == PlaylistRepeat.repeat),
              labelOptions: [l10n.playlistValueOn, l10n.playlistValueOff],
            ),
            const SizedBox(width: 8),
            SettingsPanelValue(
              key: const ValueKey('playlistSummaryResume'),
              caption: l10n.playlistResumeCaption,
              icon: _resumeIcon(playlist.resumeEnabled),
              label: _onOff(l10n, playlist.resumeEnabled),
              labelOptions: [l10n.playlistValueOn, l10n.playlistValueOff],
            ),
          ],
        ],
      ),
      panel: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasType) ...[
            _sectionHeading(context, l10n.cardTypeCaption),
            _typeChoices(l10n),
          ],
          if (hasType && widget.showPlayback)
            const Divider(height: 1, indent: 16, endIndent: 16),
          if (widget.showPlayback) ...[
            _sectionHeading(context, l10n.playlistOrderCaption),
            RadioGroup<PlaylistSort>(
              groupValue: playlist.sort,
              onChanged: (value) {
                if (value != null) playlist.sort = value;
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final s in PlaylistSort.values)
                    RadioListTile<PlaylistSort>(
                      key: ValueKey('playlistSort-${s.name}'),
                      value: s,
                      dense: true,
                      secondary: Icon(_sortIcon(s)),
                      title: Text(_sortLabel(l10n, s)),
                      subtitle: Text(_sortDescription(l10n, s)),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            _sectionHeading(context, l10n.playlistRepeatCaption),
            RadioGroup<PlaylistRepeat>(
              groupValue: playlist.repeat,
              onChanged: (value) {
                if (value != null) playlist.repeat = value;
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final r in PlaylistRepeat.values)
                    RadioListTile<PlaylistRepeat>(
                      key: ValueKey('playlistRepeat-${r.name}'),
                      value: r,
                      dense: true,
                      secondary: Icon(_repeatIcon(r)),
                      title: Text(_repeatLabel(l10n, r)),
                      subtitle: Text(_repeatDescription(l10n, r)),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            SwitchListTile(
              key: const ValueKey('playlistResumeSwitch'),
              dense: true,
              secondary: Icon(_resumeIcon(playlist.resumeEnabled)),
              title: Text(l10n.playlistResumeTitle),
              subtitle: Text(l10n.playlistResumeDescription),
              value: playlist.resumeEnabled,
              onChanged: (value) => playlist.resumeEnabled = value,
            ),
          ],
        ],
      ),
      child: widget.child,
    );
  }
}

class LautiSpeedDial extends StatefulWidget {
  final LautiPlaylist playlist;
  const LautiSpeedDial({super.key, required this.playlist});
  @override
  State<LautiSpeedDial> createState() => _LautiSpeedDialState();
}

class _LautiSpeedDialState extends State<LautiSpeedDial> {
  void _setPlaylistNameIfEmpty(String name) {
    if (widget.playlist.media.isEmpty) {
      widget.playlist.name = '';
    }
    if (widget.playlist.name.isNotEmpty) {
      return;
    }
    widget.playlist.name = name;
    setState(() {});
  }

  bool get _hasRecordSlot =>
      widget.playlist.media.any((m) => m.type == LautiMediaType.record);

  Future<void> _addRecordSlot() async {
    if (widget.playlist.media.isNotEmpty) {
      Message(AppLocalizations.of(context)!.snackbarRecorderNeedsEmptyPlaylist)
          .showSnackBar(context);
      return;
    }
    final granted = await LautiRecorderFactory.create().hasPermission();
    if (!mounted) return;
    if (!granted) {
      Message(AppLocalizations.of(context)!.snackbarMicPermissionDenied)
          .showSnackBar(context);
      return;
    }
    LautiMedia newMedia = widget.playlist.createMedia();
    newMedia.markAsRecordPlaceholder(
        name: AppLocalizations.of(context)!.textRecordAudio);
    _setPlaylistNameIfEmpty(newMedia.name);
    setState(() {});
  }

  Future<void> _pickFile() async {
    if (_blockedByRecordSlot()) return;
    final granted = await hasOrRequestFilePermission();
    if (!granted) {
      if (mounted) await showFilePermissionRequiredDialog(context);
      return;
    }
    String? path = await MediaSelection.pickFile();
    if (path == null) {
      return;
    }
    if (!isSupportedAudioFile(path)) {
      if (mounted) {
        Message(AppLocalizations.of(context)!.errorUnsupportedAudioFile)
            .showSnackBar(context);
      }
      return;
    }
    LautiMedia newMedia = widget.playlist.createMedia();
    newMedia.onAsyncModifyCompleted(() {
      _setPlaylistNameIfEmpty(newMedia.name);
    });
    newMedia.localUrl = path;
  }

  void _handleRssModified(LautiMedia media, {String customTitle = ''}) {
    if (media.name.isEmpty) {
      widget.playlist.deleteMedia(media);
      debugPrint('error reading rss');
      if (mounted) {
        Message(AppLocalizations.of(context)!.errorRssReadFailed)
            .showSnackBar(context);
      }
      // The feed didn't resolve — drop it from the suggestions so a dead link
      // stops being offered.
      unawaited(LautiRepository.instance.deleteFeed(media.url));
    } else {
      // A title the user typed (or edited away from a suggestion) in the
      // dialog wins over the feed's own channel title for this item.
      if (customTitle.isNotEmpty && customTitle != media.name) {
        media.name = customTitle;
      }
      // Remember the feed so it shows up as a suggestion next time.
      unawaited(LautiRepository.instance.saveFeed(FeedRecord(
        url: media.url,
        name: media.name,
        language: Localizations.localeOf(context).languageCode,
        addedAt: DateTime.now(),
      )));
    }
    _setPlaylistNameIfEmpty(media.name);
    setState(() {});
  }

  Future<void> _pickNavidrome(BuildContext context) async {
    if (_blockedByRecordSlot()) return;
    if (!NavidromeService.instance.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(AppLocalizations.of(context)!
                .snackbarMusicServerNotConfigured)),
      );
      return;
    }
    final song = await showNavidromeSearchSheet(context);
    if (song == null) return;
    final newMedia = widget.playlist.createMedia();
    newMedia.setSubsonicSong(
      songId: song.id,
      title: song.title,
      artist: song.artist,
      durationInSeconds: song.durationSeconds.toDouble(),
      albumId: song.albumId,
      coverArtId: song.coverArt,
    );
    _setPlaylistNameIfEmpty(newMedia.name);
    setState(() {});
  }

  Future<void> _pickRss(BuildContext context) async {
    if (_blockedByRecordSlot()) return;
    final result = await showRssSheet(context);
    if (result == null || result.url.isEmpty) return;

    LautiMedia newMedia = widget.playlist.createMedia();
    final customTitle = result.title;
    // React once, to the feed's name load only: other async updates (a
    // cover refresh) can finish while the name is still empty, and an empty
    // name means "unreachable feed" to _handleRssModified.
    late void Function() onLoaded;
    onLoaded = () {
      if (newMedia.isAsyncModifyInProgress) return;
      newMedia.unregisterOnModify(onLoaded);
      _handleRssModified(newMedia, customTitle: customTitle);
    };
    newMedia.onAsyncModifyCompleted(onLoaded);
    newMedia.rssOption = result.option;
    // Show the picked title right away; once the feed is fetched the item keeps
    // this title if the user set one, otherwise the feed's own channel title
    // (an unreachable feed drops the item in _handleRssModified).
    if (customTitle.isNotEmpty) _setPlaylistNameIfEmpty(customTitle);
    newMedia.rssUrl = result.url;
  }

  /// Returns true (after showing a snackbar) when the playlist already holds
  /// a Record slot, which can't coexist with other media items.
  bool _blockedByRecordSlot() {
    if (_hasRecordSlot) {
      Message(AppLocalizations.of(context)!.snackbarRecordSlotIsExclusive)
          .showSnackBar(context);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // A Record slot is a standalone voice-message card, not one item in a
    // mixed playlist. Every add-option stays tappable regardless; the tap
    // handlers show a snackbar when the combination isn't allowed
    // (see _addRecordSlot / _blockedByRecordSlot).
    return SpeedDial(
      icon: Icons.add,
      activeIcon: Icons.close,
      spacing: 3,
      overlayOpacity: 0.4,
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
      label: Text(AppLocalizations.of(context)!.buttonAdd),
      children: [
        lautiSpeedDialChild(
          context,
          icon: Icons.audiotrack,
          label: AppLocalizations.of(context)!.textLocal,
          onTap: _pickFile,
        ),
        lautiSpeedDialChild(
          context,
          icon: Icons.rss_feed,
          label: AppLocalizations.of(context)!.textRssFeedShort,
          onTap: () => _pickRss(context),
        ),
        if (NavidromeService.instance.hasEverConnected)
          lautiSpeedDialChild(
            context,
            icon: Icons.queue_music,
            label: AppLocalizations.of(context)!.textMusicServer,
            onTap: () => _pickNavidrome(context),
          ),
        // Listed last so it ends up as the top-most entry once the dial
        // fans out — flutter_speed_dial reverses this list for its default
        // "up" direction, so the last child renders farthest from the FAB.
        if (Features.recorder)
          lautiSpeedDialChild(
            context,
            icon: Icons.mic,
            label: AppLocalizations.of(context)!.textRecordAudio,
            onTap: () => _addRecordSlot(),
          ),
      ],
    );
  }
}
