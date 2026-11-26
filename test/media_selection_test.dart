import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/lauti_media_selection.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _FakeFilePicker extends FilePicker with MockPlatformInterfaceMixin {
  String? path;
  List<String>? lastExtensions;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    lastExtensions = allowedExtensions;
    final p = path;
    if (p == null) return null;
    return FilePickerResult([PlatformFile(path: p, name: 'x', size: 0)]);
  }
}

void main() {
  group('Feature: choosing a local audio file', () {
    test('Scenario: common audio formats are accepted, any case', () {
      for (final f in ['/m/a.mp3', '/m/b.M4A', '/m/c.FLAC', '/m/d.opus']) {
        expect(isSupportedAudioFile(f), isTrue, reason: f);
      }
    });

    test('Scenario: other files are rejected', () {
      for (final f in ['/m/a.pdf', '/m/b.txt', '/m/mp3', '/m/.hidden']) {
        expect(isSupportedAudioFile(f), isFalse, reason: f);
      }
    });

    test('Scenario: the picker is limited to audio and returns the path',
        () async {
      final picker = _FakeFilePicker()..path = '/music/song.mp3';
      FilePicker.platform = picker;

      expect(await MediaSelection.pickFile(), '/music/song.mp3');
      expect(picker.lastExtensions, kSupportedAudioExtensions);
    });

    test('Scenario: cancelling the picker returns nothing', () async {
      FilePicker.platform = _FakeFilePicker();

      expect(await MediaSelection.pickFile(), isNull);
    });
  });
}
