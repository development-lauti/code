import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:isolate';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:path_provider/path_provider.dart';

/// Keeps album covers of music server songs, and cover images of podcast
/// feeds, on the device. A cover id starting with `http` is an image URL
/// (podcast), one starting with `local_` is an image embedded in a local
/// audio file (see [extractLocalCover]); anything else is a music server
/// cover art id. Unlike the song
/// cache ([SubsonicCache]) this isn't gated by a setting: covers are small
/// and are fetched the first time an avatar asks for them. A file is removed
/// once no media row references its cover id anymore (see [pruneUnused]).
class SubsonicCoverCache {
  static final SubsonicCoverCache instance = SubsonicCoverCache._();
  SubsonicCoverCache._();

  Directory? _directory;
  final Map<String, Future<File?>> _inFlight = {};

  /// Bumped when a cover file is added, so coupled sets notice new covers.
  final ValueNotifier<int> revision = ValueNotifier(0);

  /// Covers already found on disk this session, so avatars that are rebuilt
  /// can show them on the first frame instead of flashing the fallback.
  final Map<String, File> _known = {};

  @visibleForTesting
  static void overrideDirectoryForTest(Directory? directory) {
    instance._directory = directory;
  }

  Future<Directory> _cacheDir() async {
    if (_directory != null) return _directory!;
    final support = await getApplicationSupportDirectory();
    _directory = Directory('${support.path}/subsonic_covers');
    return _directory!;
  }

  static const _extension = '.img';
  static const _partExtension = '$_extension.part';

  static bool _isUrl(String id) =>
      id.startsWith('http://') || id.startsWith('https://');

  static const _localPrefix = 'local_';

  /// Whether [id] names a cover extracted from a local audio file. Such
  /// covers can't be downloaded, only re-extracted from the file.
  static bool isLocalId(String id) => id.startsWith(_localPrefix);

  // URLs are hashed: they are long and the 'u_' prefix keeps them from ever
  // colliding with a music server id.
  String _fileName(String coverArtId) => _isUrl(coverArtId)
      ? 'u_${md5.convert(utf8.encode(coverArtId))}$_extension'
      : '${coverArtId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}$_extension';

  Future<File> _fileFor(String coverArtId) async =>
      File('${(await _cacheDir()).path}/${_fileName(coverArtId)}');

  /// The cover image for [coverArtId], downloading it first if it isn't on
  /// disk yet. Null if it can't be fetched (e.g. server offline).
  Future<File?> coverFile(String coverArtId) {
    if (coverArtId.isEmpty) return Future.value(null);
    // Block body on purpose: returning the removed Future from whenComplete
    // would make this Future wait on itself.
    return _inFlight[coverArtId] ??= _load(coverArtId).whenComplete(() {
      _inFlight.remove(coverArtId);
    });
  }

  /// Downloads every cover referenced by any media item, e.g. after a set
  /// import, so they don't wait for an avatar to be shown.
  Future<void> cacheAll() async {
    final ids = await LautiRepository.instance.loadCoverArtIds();
    for (final id in ids) {
      await coverFile(id);
    }
  }

  /// The cover for [coverArtId] if it is on disk, without downloading it.
  Future<File?> existingFile(String coverArtId) async {
    if (coverArtId.isEmpty) return null;
    final file = await _fileFor(coverArtId);
    return await file.exists() ? file : null;
  }

  /// Puts [source] into the cache as the cover for [coverArtId] (received
  /// from a coupled phone). [source] is moved.
  Future<void> storeFile(String coverArtId, File source) async {
    final file = await _fileFor(coverArtId);
    await file.parent.create(recursive: true);
    try {
      await source.rename(file.path);
    } on FileSystemException {
      await source.copy(file.path);
      await source.delete();
    }
    _known[coverArtId] = file;
    revision.value++;
  }

  /// The cover for [coverArtId] if [coverFile] already found it this session.
  File? knownFile(String coverArtId) => _known[coverArtId];

  Future<File?> _load(String coverArtId) async {
    final file = await _fileFor(coverArtId);
    if (await file.exists()) return _known[coverArtId] = file;
    if (isLocalId(coverArtId)) return null;
    await file.parent.create(recursive: true);
    final ok = _isUrl(coverArtId)
        ? await _downloadImage(Uri.parse(coverArtId), file)
        : await NavidromeService.instance.downloadCoverArt(coverArtId, file);
    if (!ok) {
      log('SubsonicCoverCache: download failed for $coverArtId');
      return null;
    }
    revision.value++;
    return _known[coverArtId] = file;
  }

  /// Reads the cover image embedded in the local audio file at [audioPath]
  /// (ID3v2 APIC, MP4 covr, FLAC/OGG picture), stores it and returns its id.
  /// Null if the file has no picture or can't be parsed.
  Future<String?> extractLocalCover(String audioPath) async {
    if (audioPath.isEmpty || !await File(audioPath).exists()) return null;
    final Uint8List? bytes;
    try {
      bytes = await Isolate.run(() => _embeddedPicture(audioPath));
    } catch (e) {
      log('SubsonicCoverCache: no cover in $audioPath: $e');
      return null;
    }
    if (bytes == null || bytes.isEmpty) return null;
    return storeLocalCover(bytes);
  }

  static Uint8List? _embeddedPicture(String audioPath) {
    final file = File(audioPath);
    if (!file.existsSync()) return null;
    final pictures = readMetadata(file, getImage: true).pictures;
    if (pictures.isEmpty) return null;
    final front = pictures
        .where((p) => p.pictureType == PictureType.coverFront)
        .firstOrNull;
    return (front ?? pictures.first).bytes;
  }

  /// Stores [bytes] as a local cover. The id is a hash of the image, so the
  /// tracks of one album share a cover id (and a card shows its cover).
  ///
  /// Concurrent stores of the same image (e.g. the tracks of one album,
  /// extracted at once on import) share one write: separate writes would
  /// race on the same `.part` file and all but one would fail.
  Future<String?> storeLocalCover(Uint8List bytes) {
    final id = '$_localPrefix${md5.convert(bytes)}';
    // Block body on purpose, see [coverFile].
    return _storing[id] ??= _storeLocalCover(id, bytes).whenComplete(() {
      _storing.remove(id);
    });
  }

  final Map<String, Future<String?>> _storing = {};

  Future<String?> _storeLocalCover(String id, Uint8List bytes) async {
    final file = await _fileFor(id);
    if (!await file.exists()) {
      final partFile = File('${file.path}.part');
      try {
        await file.parent.create(recursive: true);
        await partFile.writeAsBytes(bytes, flush: true);
        await partFile.rename(file.path);
        revision.value++;
      } catch (e) {
        log('SubsonicCoverCache: could not store $id: $e');
        if (await partFile.exists()) await partFile.delete();
        // Same content under the same name: if it is there now, we're fine.
        if (!await file.exists()) return null;
      }
    }
    _known[id] = file;
    return id;
  }

  Future<bool> _downloadImage(Uri uri, File target) async {
    final partFile = File('${target.path}.part');
    final client = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', uri))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return false;
      final contentType = response.headers['content-type'] ?? '';
      if (contentType.isNotEmpty && !contentType.startsWith('image/')) {
        return false;
      }
      await response.stream.pipe(partFile.openWrite());
      await partFile.rename(target.path);
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close();
      if (await partFile.exists()) await partFile.delete();
    }
  }

  /// Deletes cover files no media item references anymore.
  Future<void> pruneUnused() async {
    final dir = await _cacheDir();
    if (!await dir.exists()) return;
    final ids = await LautiRepository.instance.loadCoverArtIds();
    final keep = {
      for (final id in ids) _fileName(id),
      for (final id in _inFlight.keys) ...[
        _fileName(id),
        '${_fileName(id)}.part',
      ],
    };
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      final isCacheFile =
          name.endsWith(_extension) || name.endsWith(_partExtension);
      if (!isCacheFile || keep.contains(name)) continue;
      try {
        _known.removeWhere((_, file) => file.path == entity.path);
        await entity.delete();
      } catch (e) {
        log('SubsonicCoverCache: could not delete $name: $e');
      }
    }
  }
}
