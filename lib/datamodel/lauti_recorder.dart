import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Thin wrapper around `package:record`'s [AudioRecorder], following the same
/// singleton/testability pattern as [LautiAudioFactory] so kids-mode widgets
/// can fake recording in tests.
class LautiRecorder {
  final AudioRecorder _recorder = AudioRecorder();

  Future<bool> hasPermission() => _recorder.hasPermission();

  Future<void> start(String path) => _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );

  Future<void> pause() => _recorder.pause();

  Future<void> resume() => _recorder.resume();

  /// Stops recording and returns the file path, or null if nothing was
  /// recorded.
  Future<String?> stop() => _recorder.stop();

  Future<bool> isRecording() => _recorder.isRecording();

  Future<bool> isPaused() => _recorder.isPaused();

  Future<void> dispose() => _recorder.dispose();
}

/// Resolves the file path a recording for [mediaId] should be written to.
/// Deterministic per media id, so re-recording overwrites the same file
/// instead of leaving orphaned recordings behind. Mirrors the `audio/`
/// directory convention already used by `LautiImporter` for imported files.
Future<String> resolveRecordingPath(int mediaId) async {
  final docsDir = await getApplicationDocumentsDirectory();
  final audioDir = Directory('${docsDir.path}/audio');
  await audioDir.create(recursive: true);
  return '${audioDir.path}/record_$mediaId.m4a';
}

class LautiRecorderFactory {
  static LautiRecorder Function()? _factory;

  static LautiRecorder create() => (_factory ?? () => LautiRecorder())();

  static void register(LautiRecorder Function()? factory) {
    _factory = factory;
  }
}
