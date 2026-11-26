import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:path_provider/path_provider.dart';

/// Keeps music server songs on the device so they aren't streamed again on
/// every play. Downloads only happen while
/// [NavidromeService.isCacheEnabled] is on, but files already on disk are
/// always used for playback. A file is removed once no media row references
/// its song id anymore (see [pruneUnused]).
class SubsonicCache {
  static final SubsonicCache instance = SubsonicCache._();
  SubsonicCache._();

  Directory? _directory;
  final Set<String> _inFlight = {};
  bool _isCachingAll = false;
  bool _rerunRequested = false;

  /// Progress of a running [cacheAll], or null when idle.
  final ValueNotifier<({int done, int total})?> progress = ValueNotifier(null);

  /// Bumped whenever a song file is added to or removed from the cache, so
  /// rows showing a downloaded/cloud indicator can re-check.
  final ValueNotifier<int> revision = ValueNotifier(0);

  @visibleForTesting
  static void overrideDirectoryForTest(Directory? directory) {
    instance._directory = directory;
  }

  Future<Directory> _cacheDir() async {
    if (_directory != null) return _directory!;
    final support = await getApplicationSupportDirectory();
    _directory = Directory('${support.path}/subsonic_cache');
    return _directory!;
  }

  static const _extension = '.mp3';
  static const _partExtension = '$_extension.part';

  String _fileName(String songId) =>
      '${songId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}$_extension';

  Future<File> _fileFor(String songId) async =>
      File('${(await _cacheDir()).path}/${_fileName(songId)}');

  /// The cached file for [songId], or null if it hasn't been downloaded.
  Future<File?> cachedFile(String songId) async {
    final file = await _fileFor(songId);
    return await file.exists() ? file : null;
  }

  /// Puts [source] into the cache as the file for [songId] (a song received
  /// from a coupled phone), replacing what was there. [source] is moved.
  Future<void> storeFile(String songId, File source) async {
    final file = await _fileFor(songId);
    await file.parent.create(recursive: true);
    try {
      await source.rename(file.path);
    } on FileSystemException {
      await source.copy(file.path);
      await source.delete();
    }
    revision.value++;
  }

  /// Downloads [songId] if caching is enabled (or [force] is set, used to
  /// hand songs to a coupled phone) and it isn't on disk yet.
  Future<void> ensureCached(String songId, {bool force = false}) async {
    if (songId.isEmpty) return;
    if (!force && !NavidromeService.instance.isCacheEnabled) return;
    if (force && !NavidromeService.instance.isConfigured) return;
    if (_inFlight.contains(songId)) return;
    _inFlight.add(songId);
    try {
      final file = await _fileFor(songId);
      if (await file.exists()) return;
      await file.parent.create(recursive: true);
      final ok = await NavidromeService.instance.downloadSong(songId, file);
      if (ok) {
        revision.value++;
      } else {
        log('SubsonicCache: download failed for $songId');
      }
    } finally {
      _inFlight.remove(songId);
    }
  }

  /// Downloads every music server song referenced by any playlist. A call
  /// made while a pass is running (e.g. a set imported during it) schedules
  /// one more pass so songs added meanwhile aren't missed.
  Future<void> cacheAll() async {
    if (!NavidromeService.instance.isCacheEnabled) return;
    if (_isCachingAll) {
      _rerunRequested = true;
      return;
    }
    _isCachingAll = true;
    try {
      do {
        _rerunRequested = false;
        final ids =
            (await LautiRepository.instance.loadSubsonicSongIds()).toList();
        progress.value = (done: 0, total: ids.length);
        for (var i = 0; i < ids.length; i++) {
          if (!NavidromeService.instance.isCacheEnabled) return;
          await ensureCached(ids[i]);
          progress.value = (done: i + 1, total: ids.length);
        }
      } while (_rerunRequested && NavidromeService.instance.isCacheEnabled);
    } finally {
      progress.value = null;
      _isCachingAll = false;
      _rerunRequested = false;
    }
  }

  /// Deletes cached files whose song no longer appears in any playlist, and
  /// covers no item references anymore.
  Future<void> pruneUnused() async {
    await SubsonicCoverCache.instance.pruneUnused();
    final dir = await _cacheDir();
    if (!await dir.exists()) return;
    final ids = await LautiRepository.instance.loadSubsonicSongIds();
    final keep = {
      for (final id in ids) _fileName(id),
      for (final id in _inFlight) ...[
        _fileName(id),
        '${_fileName(id)}.part',
      ],
    };
    var removedSong = false;
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      // `.part` files are leftovers of downloads interrupted by an app kill.
      final isCacheFile =
          name.endsWith(_extension) || name.endsWith(_partExtension);
      if (!isCacheFile || keep.contains(name)) continue;
      try {
        await entity.delete();
        if (name.endsWith(_extension)) removedSong = true;
      } catch (e) {
        log('SubsonicCache: could not delete $name: $e');
      }
    }
    if (removedSong) revision.value++;
  }
}
