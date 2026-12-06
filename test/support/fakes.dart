import 'package:flutter/foundation.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_audio.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/datamodel/lauti_recorder.dart';

/// NFC reader that never scans on its own; tests simulate a card with
/// [attachCard].
class FakeNfc implements Nfc {
  FakeNfc({this.available = true});

  bool available;
  void Function(String cardId)? _callback;

  @override
  Future<bool> isAvailable() async => available;

  void attachCard(String cardId) => _callback?.call(cardId);

  @override
  void registerListener(void Function(String cardId) callback) {
    _callback = callback;
  }

  @override
  void unregisterListener() => _callback = null;

  int restartCount = 0;

  @override
  Future<void> restart() async => restartCount++;
}

/// Inert audio player: every call is a no-op and nothing is ever playing.
class FakeLautiAudio implements LautiAudio {
  @override
  final ValueNotifier<NowPlaying?> nowPlaying = ValueNotifier(null);
  @override
  Future<void> dispose() async {}
  @override
  void registerOnPlayPause(void Function(bool) cb) {}
  @override
  void deregisterOnPlayPause(void Function(bool) cb) {}
  @override
  bool get isDisposed => false;
  @override
  Stream<Duration> get positionStream => const Stream<Duration>.empty();
  @override
  Stream<Duration?> get durationStream => const Stream<Duration?>.empty();
  @override
  Stream<int?> get currentIndexStream => const Stream<int?>.empty();
  @override
  LautiMedia? get currentMedia => null;
  @override
  String? get currentTitle => currentMedia?.name;
  @override
  String? get currentArtist => null;
  @override
  Future<void> playPlaylist(LautiPlaylist p,
      {double volume = 1.0,
      LautiMedia? startMedia,
      bool fromStart = false}) async {}
  @override
  Future<void> playPling() async {}
  @override
  bool isPlaying() => false;
  @override
  bool isAudioAvailable() => false;
  @override
  Future<void> playMedia(LautiMedia m) async {}
  @override
  Future<void> loadMedia(LautiMedia m) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> seekToPrevious() async {}
  @override
  Future<void> seekToNext() async {}
  @override
  Future<void> seekRelative(Duration offset) async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> playOrPause() async {}
  @override
  Future<double?> getDurationInSeconds(String url) async => 1.0;
}

/// Audio fake that records what it was asked to play and reports
/// `isPlaying()` after the first [playPlaylist].
class ControllableFakeLautiAudio extends FakeLautiAudio {
  bool playing = false;
  int playPlaylistCalls = 0;
  int playPlingCalls = 0;
  double? lastVolume;
  LautiPlaylist? lastPlaylist;
  LautiMedia? lastStartMedia;
  bool? lastFromStart;

  @override
  Future<void> playPlaylist(LautiPlaylist p,
      {double volume = 1.0,
      LautiMedia? startMedia,
      bool fromStart = false}) async {
    playPlaylistCalls++;
    lastPlaylist = p;
    lastStartMedia = startMedia;
    lastFromStart = fromStart;
    lastVolume = volume;
    playing = true;
    final start = startMedia ?? (p.media.isEmpty ? null : p.media.first);
    nowPlaying.value = (playlistId: p.playlistId, mediaId: start?.mediaId);
  }

  @override
  Future<void> playPling() async {
    playPlingCalls++;
  }

  @override
  bool isPlaying() => playing;
}

/// Recorder that writes nothing; [stop] returns [recordedPath].
class FakeLautiRecorder implements LautiRecorder {
  bool permissionGranted = true;
  bool recording = false;
  bool paused = false;
  String? startedPath;
  String? recordedPath;

  @override
  Future<bool> hasPermission() async => permissionGranted;

  @override
  Future<void> start(String path) async {
    startedPath = path;
    recording = true;
    paused = false;
  }

  @override
  Future<void> pause() async => paused = true;

  @override
  Future<void> resume() async => paused = false;

  @override
  Future<String?> stop() async {
    recording = false;
    paused = false;
    return recordedPath ?? startedPath;
  }

  @override
  Future<bool> isRecording() async => recording;

  @override
  Future<bool> isPaused() async => paused;

  @override
  Future<void> dispose() async {}
}
