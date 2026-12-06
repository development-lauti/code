import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart' show ValueNotifier, visibleForTesting;
import 'package:flutter/services.dart' show PlatformException, rootBundle;
import 'package:just_audio/just_audio.dart';
import 'package:lauti/datamodel/enums.dart';
import 'dart:developer';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/stats/stats_service.dart';
import 'package:path_provider/path_provider.dart';

/// What the main player is playing right now: the playlist (null for a
/// single item from [LautiAudio.playMedia]) and the current item.
typedef NowPlaying = ({int? playlistId, int? mediaId});

class LautiAudio {
  /// Non-null only while audio is audibly playing; null when paused,
  /// stopped or finished. Drives the play indicator on card and media rows.
  final ValueNotifier<NowPlaying?> nowPlaying = ValueNotifier(null);

  final AudioPlayer _player =
      AudioPlayer(androidOffloadSchedulingEnabled: false);
  final AudioPlayer _effectsPlayer =
      AudioPlayer(androidOffloadSchedulingEnabled: false);
  bool _isDisposed = false;
  bool _isAudioAvailable = false;
  bool? _lastNotifiedPlaying;
  String? _plingFilePath;
  List<LautiMedia> _currentMediaList = [];
  // Name of the playlist loaded via playPlaylist(), shown as the subtitle of
  // the lock-screen/notification media controls. Empty for single items.
  String _currentPlaylistName = '';
  // The playlist loaded via playPlaylist(), whose resume point is kept up
  // to date while it plays (only if it has "continue where it stopped" on).
  // Null for single items.
  LautiPlaylist? _currentPlaylist;
  // Automatic resume-point saves start once the current request has really
  // played, so loading a source (index 0, position 0 for a moment) can't
  // overwrite the point it is about to resume from.
  bool _resumeTrackingArmed = false;
  DateTime? _lastResumeSave;
  static const _resumeSaveInterval = Duration(seconds: 5);
  final List<void Function(bool isPlaying)> _callbacksOnPlayPause = [];

  // Wall-clock tracking of actual playback time (pauses don't count), fed
  // into StatsService for the "total playback time" stat on the History tab.
  DateTime? _playbackSegmentStart;
  Timer? _statsCheckpointTimer;

  // On some devices the very first playback attempt after a cold app start
  // fails with a platform-level ExoPlayer error (the audio HAL/AudioFlinger
  // hasn't finished warming up yet) even though setAudioSource()/play()
  // returned normally — the failure only surfaces later, asynchronously, on
  // playbackEventStream. Re-attaching the same card then works because the
  // pipeline is warm. Rather than leave the child with silence until they
  // retry, remember how to replay the last play request and retry it once
  // automatically when such an error is detected.
  Future<void> Function()? _retryLastPlay;
  bool _retryInFlight = false;
  int _consecutiveRetries = 0;
  static const _maxConsecutiveRetries = 2;
  // The cold-start failure can also come just *after* the player reported
  // ready/playing: media3 then throws from its audio sink a few hundred ms
  // into the first item (seen on a Pixel 8a, IllegalArgumentException in
  // DefaultAudioSink.getFramesPerEncodedSample). An error within this window
  // of playback starting still counts as a cold-start failure and is retried
  // instead of being treated as an unplayable item.
  static const _earlyFailureWindow = Duration(seconds: 3);
  DateTime? _playingSince;

  // A media item that can't be played (feed/stream 404, server down, file
  // gone) is skipped with a pling instead of leaving silence. The gate keeps
  // a run of failures down to a single pling until something plays again.
  final FailurePlingGate _failurePling = FailurePlingGate();
  // Sources of the current play request, index-aligned with
  // [_currentMediaList], so a failed item can be skipped by reloading the
  // sequence at the next index.
  List<Uri> _currentUris = [];

  // Episode titles of RSS items, aligned with [_currentUris]; null for
  // everything else.
  List<String?> _currentEpisodeTitles = [];

  // Artist tag per played file, read once per request (see [currentArtist]).
  final Map<String, String?> _artistCache = {};
  int _lastFailedIndex = -1;

  LautiAudio() {
    _player.playerStateStream.listen((state) {
      if (state.playing) {
        if (state.processingState == ProcessingState.completed) {
          _currentPlaylist?.clearResumePoint();
          _endStatsSegment();
          _notifyPlayPause(false);
          _updateNowPlaying();
          return;
        }
        if (state.processingState == ProcessingState.ready) {
          _playingSince ??= DateTime.now();
          _resumeTrackingArmed = true;
          _failurePling.rearm();
        }
        _startStatsSegment();
        _notifyPlayPause(true);
      } else {
        if (state.processingState == ProcessingState.completed) {
          _isAudioAvailable = false;
          _currentPlaylist?.clearResumePoint();
        } else if (state.processingState == ProcessingState.ready) {
          _saveResumePoint(); // paused
        }
        _endStatsSegment();
        _notifyPlayPause(false);
      }
      _updateNowPlaying();
    });
    _player.currentIndexStream.listen((_) {
      _saveResumePoint();
      _updateNowPlaying();
    });
    _player.positionStream.listen((_) {
      final last = _lastResumeSave;
      if (_player.playing &&
          (last == null ||
              DateTime.now().difference(last) >= _resumeSaveInterval)) {
        _saveResumePoint();
      }
    });
    _player.playbackEventStream.listen((_) {},
        onError: (Object e, StackTrace st) {
      log('Playback error: $e');
      _handlePlaybackError(e);
    });
  }

  /// Called for every playback error, whether thrown by setAudioSource() or
  /// reported later on playbackEventStream (on Android the same failure can
  /// arrive both ways). Before the current request has played for
  /// [_earlyFailureWindow], the request is first retried to recover from a transient cold-start
  /// failure (see [_retryLastPlay]); after that the failing item is treated
  /// as unplayable: pling, then continue with the next item.
  void _handlePlaybackError(Object e) {
    if (_isDisposed || _retryInFlight || e is PlayerInterruptedException) {
      return;
    }
    final retry = _retryLastPlay;
    // Nothing has played yet, or only for a moment: a cold-start failure.
    final failedEarly = !_playedPastEarlyWindow;
    if (!failedEarly) _consecutiveRetries = 0;
    if (failedEarly &&
        retry != null &&
        _consecutiveRetries < _maxConsecutiveRetries) {
      _retryInFlight = true;
      _consecutiveRetries++;
      Future.delayed(const Duration(milliseconds: 300), () async {
        try {
          if (!_isDisposed) await retry();
        } finally {
          _retryInFlight = false;
        }
      });
      return;
    }
    final index = _errorIndex(e) ?? _player.currentIndex ?? 0;
    if (index <= _lastFailedIndex) return; // same failure reported twice
    _lastFailedIndex = index;
    unawaited(_skipFailedItem(index));
  }

  bool get _playedPastEarlyWindow =>
      _playingSince != null &&
      DateTime.now().difference(_playingSince!) >= _earlyFailureWindow;

  static int? _errorIndex(Object e) {
    final details = switch (e) {
      PlayerException(:final details) => details,
      PlatformException(:final details) => details,
      _ => null,
    };
    final index = details is Map ? details['index'] : null;
    return index is int ? index : null;
  }

  Future<void> _skipFailedItem(int index) async {
    _plingForFailure();
    final next = index + 1;
    if (next >= _currentUris.length) {
      log('Last item failed, nothing left to play.');
      await stop();
      return;
    }
    log('Item $index failed, skipping to $next.');
    try {
      await _player.setAudioSource(
        ConcatenatingAudioSource(
            children: [for (final uri in _currentUris) AudioSource.uri(uri)]),
        initialIndex: next,
      );
      await _player.play();
    } catch (e) {
      log('Error while skipping failed item: $e');
      _handlePlaybackError(e);
    }
  }

  void _plingForFailure() {
    if (_failurePling.tryConsume()) unawaited(playPling());
  }

  /// Remembers where the current playlist is, so it can continue there next
  /// time (see [LautiPlaylist.resumeEnabled]). RSS items keep only the item:
  /// the next play may fetch a different episode.
  void _saveResumePoint() {
    final playlist = _currentPlaylist;
    if (playlist == null || !playlist.resumeEnabled || !_resumeTrackingArmed) {
      return;
    }
    if (_player.processingState == ProcessingState.completed ||
        _player.processingState == ProcessingState.idle) {
      return;
    }
    final media = currentMedia;
    if (media == null) return;
    _lastResumeSave = DateTime.now();
    playlist.setResumePoint(media.mediaId,
        media.type == LautiMediaType.rss ? Duration.zero : _player.position);
  }

  /// Index in [playable] and position to start [playlist] at when it
  /// continues where it stopped, or null to start from the top.
  @visibleForTesting
  static (int, Duration)? resumeStart(
      LautiPlaylist playlist, List<LautiMedia> playable) {
    final mediaId = playlist.resumeMediaId;
    if (!playlist.resumeEnabled || mediaId == null) return null;
    final index = playable.indexWhere((m) => m.mediaId == mediaId);
    if (index == -1) return null;
    final position = playable[index].type == LautiMediaType.rss
        ? Duration.zero
        : playlist.resumePosition;
    return (index, position);
  }

  /// Resets the per-request failure bookkeeping before a new play request.
  void _beginRequest(
      List<LautiMedia> media, List<Uri> uris, List<String?> episodeTitles) {
    _resumeTrackingArmed = false;
    _lastResumeSave = null;
    _currentMediaList = media;
    _currentUris = uris;
    _currentEpisodeTitles = episodeTitles;
    _artistCache.clear();
    // Only a request that played past the early-failure window clears the
    // retry budget; a retry of an early failure keeps counting.
    if (_playedPastEarlyWindow) _consecutiveRetries = 0;
    _playingSince = null;
    _lastFailedIndex = -1;
  }

  /// Resolves the URI to play for [media], or null if it can't be played
  /// (feed unreachable or empty, local/recorded file missing). Remote
  /// streams that 404 only fail later, inside the player. For an RSS item
  /// it also returns the picked episode's title.
  Future<({Uri uri, String? episodeTitle})?> _resolveUri(
      LautiMedia media) async {
    ({Uri uri, String? episodeTitle})? plain(Uri? uri) =>
        uri == null ? null : (uri: uri, episodeTitle: null);
    try {
      switch (media.type) {
        case LautiMediaType.rss:
          final episode = await media.getNextRssEpisode();
          final rssUrl = episode?.enclosureUrl;
          if (rssUrl == null) {
            log('No valid RSS URL found for media: ${media.name}');
            return null;
          }
          final title = episode?.title?.trim();
          return (
            uri: Uri.parse(rssUrl),
            episodeTitle: title == null || title.isEmpty ? null : title,
          );
        case LautiMediaType.subsonic:
          return plain(await _subsonicUri(media));
        case LautiMediaType.local:
          return plain(await _existingFileUri(media.url));
        case LautiMediaType.record:
          if (media.url.isEmpty) {
            log('No recording yet, playing dummy tone instead.');
            return plain(Uri.file(await _resolvePlingFilePath()));
          }
          return plain(await _existingFileUri(media.url));
        default:
          log('Unsupported media type: ${media.type}');
          return null;
      }
    } catch (e) {
      log('Could not resolve media ${media.name}: $e');
      return null;
    }
  }

  static Future<Uri?> _existingFileUri(String path) async {
    if (await File(path).exists()) return Uri.file(path);
    log('File not found: $path');
    return null;
  }

  void _startStatsSegment() {
    if (_playbackSegmentStart != null) return;
    _playbackSegmentStart = DateTime.now();
    _statsCheckpointTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _flushStatsSegment(restart: true);
    });
  }

  void _endStatsSegment() {
    _statsCheckpointTimer?.cancel();
    _statsCheckpointTimer = null;
    _flushStatsSegment(restart: false);
  }

  /// Records the elapsed time since the segment started (or since the last
  /// checkpoint) into StatsService. Called periodically while playing so a
  /// crash/kill mid-playback only loses at most one checkpoint interval, and
  /// on every play->pause/stop/complete transition.
  void _flushStatsSegment({required bool restart}) {
    final start = _playbackSegmentStart;
    if (start == null) return;
    final now = DateTime.now();
    unawaited(StatsService.instance.addPlaybackDuration(now.difference(start)));
    _playbackSegmentStart = restart ? now : null;
  }

  /// Dispose the player when it's no longer needed
  Future<void> dispose() async {
    if (!_isDisposed) {
      _endStatsSegment();
      await _player.dispose();
      await _effectsPlayer.dispose();
      _isDisposed = true;
    }
  }

  /// Play a short audio cue (e.g. when a card is re-attached while its
  /// playlist is already running) without interrupting the main playback.
  Future<void> playPling() async {
    try {
      final path = await _resolvePlingFilePath();
      await _effectsPlayer.setFilePath(path);
      await _effectsPlayer.play();
    } catch (e) {
      log('Error while playing pling sound: $e');
    }
  }

  // just_audio's setAsset() is unreliable on the Linux (media_kit) backend,
  // so the asset is copied to a real file once and played via setFilePath,
  // the same way local media is played elsewhere in this class. Also reused
  // as the dummy-tone fallback for a Record slot with nothing recorded yet.
  Future<String> _resolvePlingFilePath() async {
    if (_plingFilePath != null) return _plingFilePath!;
    final data = await rootBundle.load('assets/sounds/pling.wav');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/lauti_pling.wav');
    await file.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
    _plingFilePath = file.path;
    return _plingFilePath!;
  }

  void _updateNowPlaying() {
    if (_isDisposed) return;
    final media = currentMedia;
    final NowPlaying? next = isPlaying() && media != null
        ? (playlistId: _currentPlaylist?.playlistId, mediaId: media.mediaId)
        : null;
    if (nowPlaying.value != next) nowPlaying.value = next;
  }

  void registerOnPlayPause(void Function(bool isPlaying) callback) {
    _callbacksOnPlayPause.add(callback);
  }

  void deregisterOnPlayPause(void Function(bool isPlaying) callback) {
    _callbacksOnPlayPause.remove(callback);
  }

  void _notifyPlayPause(bool isPlaying) {
    if (_lastNotifiedPlaying == isPlaying) return;
    _lastNotifiedPlaying = isPlaying;
    for (final callback in _callbacksOnPlayPause) {
      callback.call(isPlaying);
    }
  }

  /// Check if the player is disposed
  bool get isDisposed => _isDisposed;

  /// Position within the currently playing track.
  Stream<Duration> get positionStream => _player.positionStream;

  /// Duration of the currently playing track, if known.
  Stream<Duration?> get durationStream => _player.durationStream;

  /// Index of the currently playing track within the loaded playlist.
  Stream<int?> get currentIndexStream => _player.currentIndexStream;

  /// The media item currently loaded at the player's current index, if any.
  LautiMedia? get currentMedia {
    final index = _player.currentIndex;
    if (index == null || index < 0 || index >= _currentMediaList.length) {
      return null;
    }
    return _currentMediaList[index];
  }

  /// What to show as the title of the current item: the episode's title for
  /// a podcast, otherwise the item's name. Null when nothing is loaded.
  String? get currentTitle {
    final media = currentMedia;
    if (media == null) return null;
    return _episodeTitleAt(_player.currentIndex!) ?? media.name;
  }

  /// The artist of the current item: the file's artist tag for a local file
  /// or a downloaded music server track, the podcast's name for an episode.
  /// Null when unknown (no tag, or a track streamed from the server).
  String? get currentArtist {
    final media = currentMedia;
    if (media == null) return null;
    final index = _player.currentIndex!;
    if (_episodeTitleAt(index) != null) {
      return media.name.isEmpty ? null : media.name;
    }
    if (media.type == LautiMediaType.subsonic && media.artist.isNotEmpty) {
      return media.artist;
    }
    if (media.type != LautiMediaType.local &&
        media.type != LautiMediaType.subsonic) {
      return null;
    }
    if (index >= _currentUris.length) return null;
    final uri = _currentUris[index];
    if (uri.scheme != 'file') return null;
    final filePath = uri.toFilePath();
    return _artistCache.putIfAbsent(
        filePath, () => readTrackTags(filePath).artist);
  }

  String? _episodeTitleAt(int index) => index < _currentEpisodeTitles.length
      ? _currentEpisodeTitles[index]
      : null;

  /// Play a playlist, optionally starting at [startMedia] instead of the
  /// first item. [startMedia] is resolved after shuffling so it still points
  /// at the tapped item even when [PlaylistSort.shuffle] is active. Without
  /// [startMedia], a playlist with [LautiPlaylist.resumeEnabled] continues
  /// at its resume point, unless [fromStart] (a deliberate restart) is set.
  /// [LautiPlaylist.repeat] sets the loop mode.
  Future<void> playPlaylist(LautiPlaylist playlist,
      {double volume = 1.0,
      LautiMedia? startMedia,
      bool fromStart = false}) async {
    if (playlist.media.isEmpty) {
      log('Playlist is empty. Nothing to play.');
      return;
    }

    _retryLastPlay = () => playPlaylist(playlist,
        volume: volume, startMedia: startMedia, fromStart: fromStart);
    // Whatever played before keeps its place for next time.
    _saveResumePoint();
    if (fromStart) playlist.clearResumePoint();
    try {
      List<LautiMedia> mediaList = List.from(playlist.media);

      // Apply sorting
      if (playlist.sort == PlaylistSort.shuffle) {
        mediaList.shuffle();
      }
      // If inOrder, keep the current order
      _currentPlaylistName = playlist.name;

      // Unplayable items are dropped up front, so the indices of the
      // sequence stay aligned with the playable media.
      final playable = <LautiMedia>[];
      final uris = <Uri>[];
      final episodeTitles = <String?>[];
      for (final media in mediaList) {
        final resolved = await _resolveUri(media);
        if (resolved == null) continue;
        playable.add(media);
        uris.add(resolved.uri);
        episodeTitles.add(resolved.episodeTitle);
      }
      _beginRequest(playable, uris, episodeTitles);
      _currentPlaylist = playlist;
      _updateNowPlaying();
      if (playable.length < mediaList.length) _plingForFailure();

      if (uris.isEmpty) {
        log('No valid audio sources to play.');
        return;
      }
      final resume =
          startMedia == null ? resumeStart(playlist, playable) : null;
      final initialIndex = startMedia == null
          ? resume?.$1 ?? 0
          : playable
              .indexWhere((m) => m.mediaId == startMedia.mediaId)
              .clamp(0, uris.length - 1);
      _isAudioAvailable = true;
      await _player.setLoopMode(playlist.repeat == PlaylistRepeat.repeat
          ? LoopMode.all
          : LoopMode.off);
      await _player.setAudioSource(
        ConcatenatingAudioSource(
            children: [for (final uri in uris) AudioSource.uri(uri)]),
        initialIndex: initialIndex,
        initialPosition: resume?.$2,
      );
      await _player.setVolume(volume); // Set the volume
      await _player.play();
      log('Playlist started playing.');
    } catch (e) {
      log('Error while playing playlist: $e');
      _handlePlaybackError(e);
    }
  }

  /// Plays a music server song from the device when it was cached earlier
  /// (even if caching is now off); otherwise streams it and, if caching is
  /// on, downloads it in the background for next time.
  Future<Uri> _subsonicUri(LautiMedia media) async {
    final cached = await SubsonicCache.instance.cachedFile(media.url);
    if (cached != null) return Uri.file(cached.path);
    unawaited(SubsonicCache.instance.ensureCached(media.url));
    return Uri.parse(NavidromeService.instance.getStreamUrl(media.url));
  }

  // `_player.playing` only reflects whether play() (vs pause()) was called
  // last — once a playlist finishes on its own, just_audio leaves it true
  // even though nothing is audible anymore. Treat a naturally-completed
  // player as not playing so re-attaching a finished card's tag restarts it
  // immediately instead of going through the pling/double-tap-restart flow.
  bool isPlaying() =>
      _player.playing && _player.processingState != ProcessingState.completed;
  bool isAudioAvailable() => _isAudioAvailable;

  /// Play a single media item
  Future<void> playMedia(LautiMedia media) async {
    _currentPlaylistName = '';
    _retryLastPlay = () => playMedia(media);
    _saveResumePoint();
    try {
      final resolved = await _resolveUri(media);
      final uri = resolved?.uri;
      _beginRequest([media], [if (uri != null) uri],
          [if (resolved != null) resolved.episodeTitle]);
      _currentPlaylist = null;
      _updateNowPlaying();
      await _player.setLoopMode(LoopMode.off);
      if (uri == null) {
        _plingForFailure();
        return;
      }
      _isAudioAvailable = true;
      log('Playing ${media.type.name} audio: $uri');
      await _player.setAudioSource(AudioSource.uri(uri));
      await _player.play();
    } catch (e) {
      log('Error while playing media: $e');
      _handlePlaybackError(e);
    }
  }

  /// Loads [media] into the player without starting playback. Used after
  /// Kids Mode finishes a recording, so the freshly recorded file is what
  /// the existing play button plays next, instead of the stale placeholder
  /// (or dummy tone) source that was loaded when the card was attached.
  Future<void> loadMedia(LautiMedia media) async {
    _saveResumePoint();
    _beginRequest(
        [media], [if (media.url.isNotEmpty) Uri.file(media.url)], [null]);
    _currentPlaylist = null;
    _currentPlaylistName = '';
    _updateNowPlaying();
    try {
      if (media.type == LautiMediaType.local) {
        await _player.setFilePath(media.url);
      } else if (media.type == LautiMediaType.record) {
        final path =
            media.url.isNotEmpty ? media.url : await _resolvePlingFilePath();
        await _player.setFilePath(path);
      } else {
        log('loadMedia: unsupported media type ${media.type}');
        return;
      }
      _isAudioAvailable = true;
      log('Loaded media without playing: ${media.url}');
    } catch (e) {
      log('Error while loading media: $e');
    }
  }

  /// Stop playback
  Future<void> stop() async {
    _saveResumePoint();
    try {
      await _player.stop();
      // _notifyPlayPause(false);
      log('Playback stopped.');
    } catch (e) {
      log('Error while stopping playback: $e');
    }
  }

  Future<void> seekToPrevious() async {
    try {
      await _player.seekToPrevious();
      log('Playback stopped.');
    } catch (e) {
      log('Error while stopping playback: $e');
    }
  }

  Future<void> seekToNext() async {
    try {
      await _player.seekToNext();
      log('Playback stopped.');
    } catch (e) {
      log('Error while stopping playback: $e');
    }
  }

  /// Seek forward/backward by [offset] relative to the current position,
  /// clamped to the current track's bounds.
  Future<void> seekRelative(Duration offset) => seek(_player.position + offset);

  /// Seek to [position] in the current track, clamped to its bounds.
  Future<void> seek(Duration position) async {
    try {
      final duration = _player.duration;
      var target = position;
      if (target < Duration.zero) target = Duration.zero;
      if (duration != null && target > duration) target = duration;
      await _player.seek(target);
    } catch (e) {
      log('Error while seeking: $e');
    }
  }

  Future<void> playOrPause() async {
    try {
      // A naturally-completed item has nothing left to toggle — pressing
      // play should restart it from the beginning instead of doing nothing.
      if (_player.processingState == ProcessingState.completed) {
        await _player.seek(Duration.zero, index: _player.currentIndex);
        _isAudioAvailable = true;
        await _player.play();
        log('Restarted completed playback.');
        return;
      }
      if (!_isAudioAvailable) {
        return;
      }
      if (_player.playing) {
        await _player.pause();
        //_notifyPlayPause(false);
      } else {
        await _player.play();
        //_notifyPlayPause(true);
      }
      log('Playback toggled.');
    } catch (e) {
      log('Error while toggling playback: $e');
    }
  }

  /// Get the duration of a media in seconds
  Future<double?> getDurationInSeconds(String url) async {
    Duration? duration;
    final AudioPlayer tempPlayer = AudioPlayer(
      androidOffloadSchedulingEnabled: false,
    );
    try {
      duration = await tempPlayer.setFilePath(url);
      return (duration!.inSeconds).toDouble();
    } catch (e) {
      return null;
    } finally {
      await tempPlayer.dispose();
    }
  }
}

/// Publishes [audio]'s main player to the Android MediaSession, which gives
/// the lock screen, notification shade and headset/Bluetooth buttons their
/// media controls. Only the main player is exposed — the pling effects
/// player and the temporary duration-probing players stay invisible there.
/// Top-level (not a member) so fakes implementing [LautiAudio] are unaffected.
Future<void> initSystemMediaControls(LautiAudio audio) async {
  await AudioService.init(
    builder: () => _LautiAudioHandler(audio),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.limonaturan.lauti.audio',
      androidNotificationChannelName: 'Lauti playback',
      androidNotificationIcon: 'drawable/ic_stat_lauti',
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: true,
    ),
  );
}

class _LautiAudioHandler extends BaseAudioHandler with SeekHandler {
  final LautiAudio _audio;
  // Guards against a slow cover lookup overwriting the item of a newer track.
  int _mediaItemGeneration = 0;

  _LautiAudioHandler(this._audio) {
    final player = _audio._player;
    player.playbackEventStream.listen((_) => _broadcastState(),
        onError: (Object _, StackTrace __) => _broadcastState());
    player.playerStateStream.listen((_) => _broadcastState());
    player.currentIndexStream.listen((_) => _broadcastMediaItem());
    player.durationStream.listen((_) => _broadcastMediaItem());
  }

  void _broadcastState() {
    final player = _audio._player;
    final playing = _audio.isPlaying();
    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {MediaAction.seek},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: switch (player.processingState) {
        ProcessingState.idle => AudioProcessingState.idle,
        ProcessingState.loading => AudioProcessingState.loading,
        ProcessingState.buffering => AudioProcessingState.buffering,
        ProcessingState.ready => AudioProcessingState.ready,
        ProcessingState.completed => AudioProcessingState.completed,
      },
      playing: playing,
      updatePosition: player.position,
      bufferedPosition: player.bufferedPosition,
      speed: player.speed,
      queueIndex: player.currentIndex,
    ));
  }

  Future<void> _broadcastMediaItem() async {
    final generation = ++_mediaItemGeneration;
    final media = _audio.currentMedia;
    if (media == null) return;
    final album = _audio._currentPlaylistName;
    final title = _audio.currentTitle ?? media.name;
    final artist = _audio.currentArtist;
    MediaItem item(Uri? artUri) => MediaItem(
          id: '${media.mediaId}',
          title: title.isNotEmpty ? title : 'Lauti',
          artist: artist,
          album: album.isNotEmpty ? album : null,
          duration: _audio._player.duration,
          artUri: artUri,
        );
    mediaItem.add(item(null));
    if ((media.type == LautiMediaType.subsonic ||
            media.type == LautiMediaType.rss) &&
        media.coverArtId.isNotEmpty) {
      final cover =
          await SubsonicCoverCache.instance.coverFile(media.coverArtId);
      if (cover != null && generation == _mediaItemGeneration) {
        mediaItem.add(item(Uri.file(cover.path)));
      }
    }
  }

  @override
  Future<void> play() async {
    if (!_audio.isPlaying()) await _audio.playOrPause();
  }

  @override
  Future<void> pause() async {
    if (_audio.isPlaying()) await _audio.playOrPause();
  }

  @override
  Future<void> stop() async {
    await _audio.stop();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => _audio.seek(position);

  @override
  Future<void> skipToNext() => _audio.seekToNext();

  @override
  Future<void> skipToPrevious() => _audio.seekToPrevious();
}

/// Lets one failure pling through, then stays closed until [rearm] is
/// called (when something actually played), so a run of unplayable items
/// produces a single pling instead of one per item.
class FailurePlingGate {
  bool _armed = true;

  /// Returns true if a pling should play now, and closes the gate.
  bool tryConsume() {
    if (!_armed) return false;
    _armed = false;
    return true;
  }

  void rearm() => _armed = true;
}

class LautiAudioFactory {
  static LautiAudio? _instance;
  static LautiAudio Function()? _factory;
  static LautiAudio create() => (_factory ?? () => _getInstance())();
  static void register(LautiAudio Function()? factory) {
    _factory = factory;
  }

  static LautiAudio _getInstance() {
    _instance ??= LautiAudio();
    return _instance!;
  }

  static void reset() {
    _factory = null;
  }
}
