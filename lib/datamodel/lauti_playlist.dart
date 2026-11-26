import 'dart:async';

import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:flutter/material.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'package:lauti/card_settings.dart';
import 'package:lauti/datamodel/lauti_recorder.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_media_selection.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/message/msg.dart';
import 'package:lauti/onboarding/onboarding_service.dart';
import 'package:lauti/datamodel/lauti_rss_sheet.dart';
import 'package:lauti/navidrome/navidrome_search_sheet.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/permission_util.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/widgets/audio_player_bar.dart';

class LautiPlaylist {
  final LautiCard card;
  final int _playlistId;
  String _name = '';
  final List<LautiMedia> _media = [];
  final List<Function()> _onModifyCallbacks = [];
  PlaylistSort _sort = PlaylistSort.inOrder;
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
  /// `sort` mode (toggling shuffle is not "changing the playlist").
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    setState(() {});
  }

  void _onModify() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    widget.playlist.onModify(_onModify);
  }

  @override
  void dispose() {
    widget.playlist.offModify(_onModify);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    TextEditingController titleController =
        TextEditingController(text: widget.playlist.name);
    final visibleMedia = widget.playlist.media
        .where((m) => !_pendingDeleteMediaIds.contains(m.mediaId))
        .toList();
    return Scaffold(
      appBar: LautiAppBar(
        title: TextField(
          controller: titleController,
          decoration: const InputDecoration(
            border: InputBorder.none,
            hintText: 'Neue Playlist',
          ),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
          onSubmitted: (newName) {
            setState(() {
              widget.playlist.name = newName;
            });
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: () => showMenuSheet(
              context,
              entries: const [],
              extra: buildPlaylistSettingsMenuItems(widget.playlist),
            ),
          ),
        ],
      ),
      floatingActionButton: LautiSpeedDial(playlist: widget.playlist),
      bottomNavigationBar:
          AudioPlayerBar(lauti: widget.playlist.card.set.lauti),
      body: _withTourHint(
        visibleMedia,
        ReorderableListView.builder(
          onReorder: (oldIndex, newIndex) {
            if (newIndex > oldIndex) {
              newIndex--;
            }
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
                onPlay: () {
                  final card = widget.playlist.card;
                  card.set.lauti.audio.playPlaylist(
                    widget.playlist,
                    volume: card.set.maxVolume,
                    startMedia: media,
                  );
                },
                child: LautiMediaWidget(media: media),
              ),
            );
          },
        ),
      ),
    );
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

/// Playback settings for the playlist page's overflow menu sheet.
List<Widget> buildPlaylistSettingsMenuItems(LautiPlaylist playlist) {
  return [
    StatefulBuilder(
      builder: (context, setMenuState) => CheckboxListTile(
        title: Text(AppLocalizations.of(context)!.boxShufflePlayback),
        value: playlist.sort == PlaylistSort.shuffle,
        onChanged: (value) => setMenuState(() => playlist.sort =
            (value ?? false) ? PlaylistSort.shuffle : PlaylistSort.inOrder),
      ),
    ),
  ];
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
      // (curated seed included) stops being offered.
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
    newMedia.onAsyncModifyCompleted(
        () => _handleRssModified(newMedia, customTitle: customTitle));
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
