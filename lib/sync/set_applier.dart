import 'dart:async';
import 'package:lauti/sync/sync_log.dart';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/sync/set_snapshot.dart';
import 'package:path_provider/path_provider.dart';

/// Where audio received from coupled phones lives: `<docs>/audio/sync/`,
/// one file per content hash so equal files are stored once and never
/// overwrite each other.
class BlobStore {
  static Directory? _override;

  @visibleForTesting
  static void overrideDirectoryForTest(Directory? dir) => _override = dir;

  /// Tests run several phones on one file system; this hides another
  /// phone's files from [localAudioByHash].
  @visibleForTesting
  static bool Function(String path)? visibleLocalFileForTest;

  static Future<Directory> directory() async {
    if (_override != null) return _override!;
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/audio/sync');
  }

  static Future<String> audioPathFor(SnapshotFile file) async =>
      '${(await directory()).path}/${file.sha256}${file.ext}';

  /// Local and recorded audio already on this phone, by content hash
  /// (hashes are cached, so this is cheap after the first time).
  static Future<Map<String, String>> localAudioByHash() async {
    final byHash = <String, String>{};
    for (final path in await LautiRepository.instance.loadMediaFilePaths()) {
      if (!(visibleLocalFileForTest?.call(path) ?? true)) continue;
      final hash = await FileHasher.hash(File(path));
      if (hash != null) byHash.putIfAbsent(hash.sha256, () => path);
    }
    return byHash;
  }

  /// Where this phone keeps [file]: the copy it already has, or else the
  /// received-files folder.
  static Future<String> localPathFor(
          SnapshotFile file, Map<String, String> local) async =>
      local[file.sha256] ?? await audioPathFor(file);

  /// Files of [snapshot] this device doesn't have yet, keyed by hash.
  static Future<Map<String, SnapshotFile>> missingFiles(
      SetSnapshot snapshot) async {
    final missing = <String, SnapshotFile>{};
    final local = await localAudioByHash();
    for (final card in snapshot.cards) {
      for (final m in card.media) {
        final file = m.file;
        if (m.isFileType &&
            file != null &&
            !missing.containsKey(file.sha256) &&
            !await File(await localPathFor(file, local)).exists()) {
          missing[file.sha256] = file;
        }
        final cover = m.cover;
        if (cover != null &&
            SubsonicCoverCache.isLocalId(m.coverArtId) &&
            !missing.containsKey(cover.sha256) &&
            await SubsonicCoverCache.instance.existingFile(m.coverArtId) ==
                null) {
          missing[cover.sha256] = cover;
        }
      }
    }
    return missing;
  }

  /// Deletes received audio no item refers to anymore.
  static Future<void> pruneUnused() async {
    final dir = await directory();
    if (!await dir.exists()) return;
    final used = await LautiRepository.instance.loadMediaFilePaths();
    await for (final entity in dir.list()) {
      if (entity is File && !used.contains(entity.path)) {
        try {
          await entity.delete();
        } catch (e) {
          log('BlobStore: could not delete ${entity.path}: $e');
        }
      }
    }
  }
}

/// Replaces the content of a set with a snapshot received from a coupled
/// phone.
class SetApplier {
  static Future<void> _storeLocalAudio(SetSnapshot snapshot,
      Map<String, File> staged, Map<String, String> local) async {
    final audioDir = await BlobStore.directory();
    await audioDir.create(recursive: true);
    for (final card in snapshot.cards) {
      for (final m in card.media) {
        if (!m.isFileType || m.file == null) continue;
        final dest = File(await BlobStore.localPathFor(m.file!, local));
        if (await dest.exists()) continue;
        final source = staged[m.file!.sha256];
        if (source != null && await source.exists()) {
          await source.copy(dest.path);
        }
      }
    }
  }

  /// Covers extracted from local audio can't be downloaded; they come with
  /// the snapshot.
  static Future<void> _storeLocalCovers(
      SetSnapshot snapshot, Map<String, File> staged) async {
    var copyIndex = 0;
    Future<File?> copyOf(SnapshotFile? file) async {
      final source = file == null ? null : staged[file.sha256];
      if (source == null || !await source.exists()) return null;
      return source.copy('${source.path}.${copyIndex++}');
    }

    for (final card in snapshot.cards) {
      for (final m in card.media) {
        if (SubsonicCoverCache.isLocalId(m.coverArtId)) {
          final cover = await copyOf(m.cover);
          if (cover != null) {
            await SubsonicCoverCache.instance.storeFile(m.coverArtId, cover);
          }
        }
      }
    }
  }

  /// Writes [snapshot] into the set [targetSetId] (created if needed),
  /// replacing its cards. [staged] holds the downloaded files by hash; they
  /// are copied into place and may be deleted by the caller afterwards.
  /// Taps and last-attached times of cards that already existed are kept,
  /// since those are this device's own statistics.
  static Future<void> apply(
    Lauti lauti,
    String targetSetId,
    SetSnapshot snapshot,
    Map<String, File> staged,
  ) async {
    final repo = LautiRepository.instance;
    final target = lauti.getOrCreateSet(targetSetId);
    await target.load();
    final localStats = {
      for (final c in target.cards) '${c.cardId}|${c.isVirtual}': c
    };

    // Files this phone already has, looked up before the old rows (which
    // name them) are deleted.
    final local = await BlobStore.localAudioByHash();
    // Local audio first, so the rows below point at existing files.
    await _storeLocalAudio(snapshot, staged, local);

    for (final card in List.of(target.cards)) {
      await repo.deleteCard(card.cardId, targetSetId);
    }
    final existing = await repo.loadSet(targetSetId);
    await repo.saveSet(SetRecord(
      setId: targetSetId,
      kidsModeControls: snapshot.kidsModeControls,
      maxVolume: snapshot.maxVolume,
      lastPlayedAt: existing?.lastPlayedAt,
    ));

    final idBase = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < snapshot.cards.length; i++) {
      final card = snapshot.cards[i];
      final playlistId = idBase + i;
      final mine = localStats[card.key];
      await repo.savePlaylist(PlaylistRecord(
        playlistId: playlistId,
        cardId: card.cardId,
        setId: targetSetId,
        isVirtual: card.isVirtual,
        name: card.playlistName,
        sort: card.sort,
        repeat: card.repeat,
        resumeEnabled: card.resumeEnabled,
      ));
      await repo.saveCard(CardRecord(
        cardId: card.cardId,
        setId: targetSetId,
        isVirtual: card.isVirtual,
        lastAttached: mine?.lastAttached ?? card.lastAttached,
        cardAttachCounter: mine?.cardAttachCounter ?? card.attachCounter,
        playlistId: playlistId,
      ));
      for (var j = 0; j < card.media.length; j++) {
        final m = card.media[j];
        var url = m.url;
        if (m.isFileType) {
          url = m.file == null
              ? ''
              : await BlobStore.localPathFor(m.file!, local);
        }
        await repo.saveMedia(MediaRecord(
          mediaId: idBase + i * 10000 + j,
          playlistId: playlistId,
          position: m.position,
          type: m.type,
          url: url,
          name: m.name,
          durationInSeconds: m.durationInSeconds,
          rssOption: m.rssOption,
          albumId: m.albumId,
          coverArtId: m.coverArtId,
          artist: m.artist,
        ));
      }
    }

    // Covers go into their cache now that rows reference them, so a
    // concurrent prune doesn't drop them.
    await _storeLocalCovers(snapshot, staged);

    final set = lauti.getOrCreateSet(targetSetId);
    set.applyRecord(SetRecord(
      setId: targetSetId,
      kidsModeControls: snapshot.kidsModeControls,
      maxVolume: snapshot.maxVolume,
      lastPlayedAt: existing?.lastPlayedAt,
    ));
    await set.reload();
    unawaited(SubsonicCache.instance
        .pruneUnused()
        .then((_) => BlobStore.pruneUnused())
        .catchError((Object e) => log('SetApplier: prune failed: $e')));
  }

  /// Downloads the music server songs and covers of [set] that aren't on
  /// this phone yet, from this phone's own server. Coupled phones never
  /// hand songs to each other. Does nothing without a configured server.
  static Future<void> downloadFromServer(LautiSet set) async {
    try {
      await set.load();
      for (final card in set.cards) {
        for (final m in card.playlist.media) {
          if (m.type == LautiMediaType.subsonic) {
            await SubsonicCache.instance.ensureCached(m.url, force: true);
          }
          if (m.coverArtId.isNotEmpty &&
              !SubsonicCoverCache.isLocalId(m.coverArtId)) {
            await SubsonicCoverCache.instance.coverFile(m.coverArtId);
          }
        }
      }
    } catch (e) {
      log('SetApplier: downloading server files of ${set.setId} failed: $e');
    }
  }
}
