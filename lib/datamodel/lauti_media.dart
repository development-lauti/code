import 'dart:async';

import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_audio.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/rss_parser.dart' hide LautiModifyIndicator;
import 'package:lauti/storage/lauti_repository.dart';
import 'package:path/path.dart' as path;
import 'package:flutter/material.dart';

/// `MM:SS`, or `HH:MM:SS` from one hour on.
String formatDuration(double durationInSeconds) {
  final duration = Duration(seconds: durationInSeconds.toInt());
  String twoDigits(int n) => n.toString().padLeft(2, '0');
  final minutes = twoDigits(duration.inMinutes.remainder(60));
  final seconds = twoDigits(duration.inSeconds.remainder(60));
  final h = duration.inHours > 0 ? '${twoDigits(duration.inHours)}:' : '';
  return '$h$minutes:$seconds';
}

class LautiMedia {
  final LautiPlaylist playlist;
  final int _mediaId;
  int _position;
  LautiMediaType _mediaType;
  String _url;
  String _name;
  double _durationInSeconds;
  String _albumId;
  String _coverArtId;
  LautiRssOption _rssOption = LautiRssOption.none;
  LautiModifyIndicator _modifyIndicator;
  final List<void Function()> _functionsOnModify = [];

  bool _isAsyncModifyInProgress = false;
  bool _didRequestSubsonicInfo = false;
  bool _didRequestRssInfo = false;
  bool _didRequestLocalCover = false;

  LautiMedia({
    required this.playlist,
    required int mediaId,
    required int position,
    LautiMediaType type = LautiMediaType.none,
    LautiRssOption rssOption = LautiRssOption.none,
    String url = '',
    String name = '',
    double durationInSeconds = 0,
    String albumId = '',
    String coverArtId = '',
    LautiModifyIndicator modifyIndicator = LautiModifyIndicator.none,
  })  : _mediaId = mediaId,
        _position = position,
        _mediaType = type,
        _rssOption = rssOption,
        _url = url,
        _name = name,
        _durationInSeconds = durationInSeconds,
        _albumId = albumId,
        _coverArtId = coverArtId,
        _modifyIndicator = modifyIndicator;

  factory LautiMedia.fromRecord({
    required LautiPlaylist playlist,
    required MediaRecord record,
  }) {
    return LautiMedia(
      playlist: playlist,
      mediaId: record.mediaId,
      position: record.position,
      type: record.type,
      rssOption: record.rssOption,
      url: record.url,
      name: record.name,
      durationInSeconds: record.durationInSeconds,
      albumId: record.albumId,
      coverArtId: record.coverArtId,
      modifyIndicator: LautiModifyIndicator.none,
    );
  }

  double get durationInSeconds => _durationInSeconds;
  String get name => _name;
  String get url => _url;
  LautiMediaType get type => _mediaType;
  int get position => _position;
  int get mediaId => _mediaId;
  LautiModifyIndicator get modifyIndicator => _modifyIndicator;
  LautiRssOption get rssOption => _rssOption;

  /// Music server album of a subsonic item; empty otherwise.
  String get albumId => _albumId;

  /// Music server cover art id of a subsonic item, the feed's image URL of
  /// an rss item, or the id of the cover embedded in a local file
  /// (`local_<md5>`, see [SubsonicCoverCache.extractLocalCover]); empty
  /// otherwise.
  String get coverArtId => _coverArtId;
  bool get isAsyncModifyInProgress => _isAsyncModifyInProgress;

  set name(String newName) {
    _name = newName;
    _markAsModified();
    unawaited(_save());
  }

  set localUrl(String newUrl) {
    _markAsModified();
    _mediaType = LautiMediaType.local;
    _rssOption = LautiRssOption.none;
    _url = newUrl;
    _name = path.basenameWithoutExtension(_url);
    _clearAlbum();
    unawaited(_save());
    _loadDurationFromFile(_url);
    _didRequestLocalCover = true;
    unawaited(_loadCoverFromFile(_url));
  }

  set mediaType(LautiMediaType newType) {
    _markAsModified();
    _mediaType = newType;
  }

  /// Creates an empty Record slot — chosen from the playlist's speed dial.
  /// No audio yet; playback falls back to the dummy tone until recorded.
  void markAsRecordPlaceholder({required String name}) {
    _markAsModified();
    _mediaType = LautiMediaType.record;
    _rssOption = LautiRssOption.none;
    _url = '';
    _name = name;
    _durationInSeconds = 0;
    _clearAlbum();
    unawaited(_save());
  }

  /// Called after a Kids Mode recording finishes; updates the file backing
  /// this Record slot and reloads its duration, same as local files.
  set recordedFileUrl(String newUrl) {
    _markAsModified();
    _url = newUrl;
    unawaited(_save());
    _loadDurationFromFile(_url);
  }

  void setSubsonicSong({
    required String songId,
    required String title,
    required String artist,
    double durationInSeconds = 0,
    String albumId = '',
    String coverArtId = '',
  }) {
    _markAsModified();
    _mediaType = LautiMediaType.subsonic;
    _url = songId;
    _name = title;
    _durationInSeconds = durationInSeconds;
    _albumId = albumId;
    _coverArtId = coverArtId;
    unawaited(_save());
    unawaited(SubsonicCache.instance.ensureCached(songId));
  }

  /// Music server items saved before durations/albums were stored show
  /// `0:00` and no cover; fetch the missing info from the server once and
  /// persist it.
  Future<void> refreshSubsonicInfoIfMissing() async {
    if (_mediaType != LautiMediaType.subsonic ||
        (_durationInSeconds > 0 &&
            _albumId.isNotEmpty &&
            _coverArtId.isNotEmpty) ||
        _url.isEmpty ||
        _didRequestSubsonicInfo) {
      return;
    }
    _didRequestSubsonicInfo = true;
    final info = await NavidromeService.instance.fetchSongInfo(_url);
    if (info == null) {
      // Server unreachable or not configured yet: allow a later retry.
      _didRequestSubsonicInfo = false;
      return;
    }
    if (_durationInSeconds <= 0 && info.duration > 0) {
      _durationInSeconds = info.duration.toDouble();
    }
    if (_albumId.isEmpty) _albumId = info.albumId;
    if (_coverArtId.isEmpty) _coverArtId = info.coverArt;
    await _save();
    _runCallbackOnAsyncModifyCompleted();
    playlist.notifyModified();
  }

  @visibleForTesting
  void setRssForTest(String coverArtId) {
    _mediaType = LautiMediaType.rss;
    _url = 'https://example.com/feed.xml';
    _coverArtId = coverArtId;
  }

  @visibleForTesting
  void setLocalForTest(String url, String coverArtId) {
    _mediaType = LautiMediaType.local;
    _url = url;
    _coverArtId = coverArtId;
    _didRequestLocalCover = true;
  }

  /// Podcast items saved before covers were stored have none; read the
  /// feed's image once and persist it. The name is left untouched.
  Future<void> refreshRssInfoIfMissing() async {
    if (_mediaType != LautiMediaType.rss ||
        _coverArtId.isNotEmpty ||
        _url.isEmpty ||
        _didRequestRssInfo) {
      return;
    }
    _didRequestRssInfo = true;
    final feed = CustomRssFeed(url: _url);
    await feed.loadNameFromRssFeed();
    if (feed.imageUrl.isEmpty) return;
    _coverArtId = feed.imageUrl;
    await _save();
    _runCallbackOnAsyncModifyCompleted();
    playlist.notifyModified();
  }

  /// Local files added before embedded covers were read (or imported from a
  /// set, which carries no local cover ids) have none; read the file's
  /// embedded cover once and persist it. Also re-extracts a cover whose
  /// cached image is gone.
  Future<void> refreshLocalCoverIfMissing() async {
    if (_mediaType != LautiMediaType.local ||
        _url.isEmpty ||
        _didRequestLocalCover) {
      return;
    }
    _didRequestLocalCover = true;
    if (_coverArtId.isNotEmpty &&
        await SubsonicCoverCache.instance.coverFile(_coverArtId) != null) {
      return;
    }
    await _loadCoverFromFile(_url);
  }

  Future<void> _loadCoverFromFile(String url) async {
    final id = await SubsonicCoverCache.instance.extractLocalCover(url);
    // The item may have been changed to another file or type meanwhile.
    if (_mediaType != LautiMediaType.local || _url != url) return;
    if ((id ?? '') == _coverArtId) return;
    _coverArtId = id ?? '';
    await _save();
    _runCallbackOnAsyncModifyCompleted();
    playlist.notifyModified();
  }

  set rssUrl(String newUrl) {
    _markAsModified();
    _mediaType = LautiMediaType.rss;
    _url = newUrl;
    _clearAlbum();
    unawaited(_save());
    _loadNameFromRssFeed();
  }

  set rssOption(LautiRssOption option) {
    _markAsModified();
    _rssOption = option;
    unawaited(_save());
  }

  Future<String?> getNextRssUrl() async {
    switch (_rssOption) {
      case LautiRssOption.random:
        return await _getRandomEpisodeUrl(_url);
      default:
        return await _getLatestEpisodeUrl(_url);
    }
  }

  Future<String?> _getLatestEpisodeUrl(String rssUrl) async {
    return await CustomRssFeed(url: rssUrl).getLatestEpisodeUrl();
  }

  Future<String?> _getRandomEpisodeUrl(String rssUrl) async {
    return await CustomRssFeed(url: rssUrl).getRandomEpisodeUrl();
  }

  set position(int newPosition) {
    _position = newPosition;
    _markAsModified();
    unawaited(_save());
  }

  void markAsDeleted() {
    if (_modifyIndicator == LautiModifyIndicator.insert) {
      _modifyIndicator = LautiModifyIndicator.none;
      return;
    }
    _modifyIndicator = LautiModifyIndicator.delete;
  }

  void _clearAlbum() {
    _albumId = '';
    _coverArtId = '';
  }

  void _markAsModified() {
    if (_modifyIndicator != LautiModifyIndicator.none) {
      return;
    }
    _modifyIndicator = LautiModifyIndicator.update;
  }

  void onAsyncModifyCompleted(void Function() function) {
    _functionsOnModify.add(function);
  }

  void unregisterOnModify(void Function() function) {
    _functionsOnModify.remove(function);
  }

  void _runCallbackOnAsyncModifyCompleted() {
    for (final function in List.of(_functionsOnModify)) {
      function();
    }
  }

  Future<void> _loadNameFromRssFeed() async {
    _isAsyncModifyInProgress = true;
    // This fetch reads the cover too, so the row's refreshRssInfoIfMissing
    // must not start a second one. That one used to finish first and fire
    // the add flow's callback while the name was still empty, which dropped
    // a perfectly good feed as unreachable.
    _didRequestRssInfo = true;
    try {
      CustomRssFeed rssFeed = CustomRssFeed(url: _url);
      await rssFeed.loadNameFromRssFeed();
      _name = rssFeed.name;
      _coverArtId = rssFeed.imageUrl;
    } catch (_) {
      _name = '';
    } finally {
      _isAsyncModifyInProgress = false;
      unawaited(_save());
      _runCallbackOnAsyncModifyCompleted();
    }
  }

  void _loadDurationFromFile(String url) async {
    _isAsyncModifyInProgress = true;
    LautiAudio audio = LautiAudioFactory.create();
    _durationInSeconds = await audio.getDurationInSeconds(url) ?? 0;
    _isAsyncModifyInProgress = false;
    unawaited(_save());
    _runCallbackOnAsyncModifyCompleted();
    // The card row shows the playlist's total length.
    playlist.notifyModified();
  }

  MediaRecord _toRecord() => MediaRecord(
        mediaId: _mediaId,
        playlistId: playlist.playlistId,
        position: _position,
        type: _mediaType,
        url: _url,
        name: _name,
        durationInSeconds: _durationInSeconds,
        rssOption: _rssOption,
        albumId: _albumId,
        coverArtId: _coverArtId,
      );

  Future<void> _save() => LautiRepository.instance.saveMedia(_toRecord());

  Future<void> saveToDb() => _save();
}

class LautiMediaWidget extends StatefulWidget {
  final LautiMedia media;

  /// Called when the row is tapped, e.g. to play from this item.
  final VoidCallback? onTap;

  const LautiMediaWidget({super.key, required this.media, this.onTap});

  @override
  State<LautiMediaWidget> createState() => _LautiMediaWidgetState();
}

class _LautiMediaWidgetState extends State<LautiMediaWidget> {
  /// Whether a music server song is on the device; null until checked (or
  /// for other media types).
  bool? _isDownloaded;

  @override
  void initState() {
    super.initState();
    widget.media.onAsyncModifyCompleted(_update);
    SubsonicCache.instance.revision.addListener(_refreshDownloadState);
    unawaited(widget.media.refreshSubsonicInfoIfMissing());
    unawaited(widget.media.refreshRssInfoIfMissing());
    unawaited(widget.media.refreshLocalCoverIfMissing());
    _refreshDownloadState();
  }

  void _update() {
    if (mounted) setState(() {});
    _refreshDownloadState();
  }

  Future<void> _refreshDownloadState() async {
    final media = widget.media;
    final isDownloaded =
        media.type == LautiMediaType.subsonic && media.url.isNotEmpty
            ? await SubsonicCache.instance.cachedFile(media.url) != null
            : null;
    if (mounted && isDownloaded != _isDownloaded) {
      setState(() => _isDownloaded = isDownloaded);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LautiListRow(
      onTap: widget.onTap,
      avatarId: widget.media.name,
      coverArtId: widget.media.type == LautiMediaType.subsonic ||
              widget.media.type == LautiMediaType.rss ||
              widget.media.type == LautiMediaType.local
          ? widget.media.coverArtId
          : null,
      content: Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.media.name,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                overflow: TextOverflow.ellipsis,
              ),
              maxLines: 1,
            ),
            SizedBox(height: 8),
            Row(
              children: [
                Flexible(
                  child: Text(
                    _details(AppLocalizations.of(context)!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_isDownloaded != null) ...[
                  const Text(' · '),
                  Icon(
                    _isDownloaded! ? Icons.download_done : Icons.cloud_outlined,
                    size: 12,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Second line: length, then type (a podcast's length isn't known until
  /// the episode is picked at play time).
  String _details(AppLocalizations l10n) {
    final media = widget.media;
    switch (media.type) {
      case LautiMediaType.rss:
        return l10n.textRssFeedShort;
      case LautiMediaType.record:
        return [
          media.url.isEmpty
              ? l10n.textNotYetRecorded
              : formatDuration(media.durationInSeconds),
          l10n.textRecordSlotName,
        ].join(' · ');
      case LautiMediaType.subsonic:
        return '${formatDuration(media.durationInSeconds)} · Subsonic';
      case LautiMediaType.local:
      case LautiMediaType.webview:
      case LautiMediaType.none:
        return '${formatDuration(media.durationInSeconds)} · '
            '${media.url.split('.').last}';
    }
  }

  @override
  void dispose() {
    widget.media.unregisterOnModify(_update);
    SubsonicCache.instance.revision.removeListener(_refreshDownloadState);
    super.dispose();
  }
}
