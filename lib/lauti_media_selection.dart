import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

/// Audio container extensions we let the user pick for a local playlist item.
/// Used both as the file-picker filter and as a post-pick sanity check (the
/// picker filter is loose on some Android devices for uncommon MIME types).
const List<String> kSupportedAudioExtensions = [
  'mp3', 'm4a', 'aac', 'mp4', 'wav', 'ogg', 'oga', 'opus',
  'flac', 'wma', 'aif', 'aiff', 'caf', 'mka', 'weba', 'webm',
];

bool isSupportedAudioFile(String filePath) => kSupportedAudioExtensions
    .contains(p.extension(filePath).replaceFirst('.', '').toLowerCase());


class MediaSelection {
  static Future<String?> pickFile() async {
    String? path;
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: kSupportedAudioExtensions,
    );

    if (result != null) {
      path = result.files.single.path;
    }
    return path;
  }
}
