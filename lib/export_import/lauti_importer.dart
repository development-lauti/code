import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class LautiImporter {
  static Future<String?> readSuggestedName(String filePath) async {
    try {
      final bytes = await File(filePath).readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      final manifestFile = archive.findFile('manifest.json');
      if (manifestFile == null) return null;
      final manifest = jsonDecode(
              utf8.decode(manifestFile.content as List<int>))
          as Map<String, dynamic>;
      return manifest['setId'] as String?;
    } catch (_) {
      return null;
    }
  }

  static Future<void> importSet(String filePath, String newSetId) async {
    final bytes = await File(filePath).readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    final manifestFile = archive.findFile('manifest.json');
    if (manifestFile == null) {
      throw Exception('Invalid .lauti file: missing manifest');
    }

    final manifest =
        jsonDecode(utf8.decode(manifestFile.content as List<int>))
            as Map<String, dynamic>;

    final docsDir = await getApplicationDocumentsDirectory();
    final audioDir = Directory('${docsDir.path}/audio');
    await audioDir.create(recursive: true);

    // Extract audio files, mapping zip path -> local absolute path
    final audioFileMap = <String, String>{};
    for (final file in archive.files) {
      if (file.isFile && file.name.startsWith('audio/')) {
        final basename = p.basename(file.name);
        final destPath = '${audioDir.path}/$basename';
        await File(destPath).writeAsBytes(file.content as List<int>);
        audioFileMap[file.name] = destPath;
      }
    }

    final repo = LautiRepository.instance;

    await repo.saveSet(SetRecord(
      setId: newSetId,
      kidsModeControls: KidsModeControls.fromJson(
          manifest['kidsModeControls'], manifest['isAudioControlEnabled']),
      maxVolume: (manifest['maxVolume'] as num?)?.toDouble() ?? 1.0,
    ));

    final cards = manifest['cards'] as List<dynamic>? ?? [];
    var hasSubsonicMedia = false;
    final idBase = DateTime.now().millisecondsSinceEpoch;

    for (int i = 0; i < cards.length; i++) {
      final cardData = cards[i] as Map<String, dynamic>;
      final cardId = cardData['cardId'] as String;
      final playlistId = idBase + i;
      final playlistData = cardData['playlist'] as Map<String, dynamic>;

      await repo.savePlaylist(PlaylistRecord(
        playlistId: playlistId,
        cardId: cardId,
        setId: newSetId,
        isVirtual: cardData['isVirtual'] as bool? ?? false,
        name: playlistData['name'] as String? ?? '',
        sort: playlistData['sort'] == 'shuffle'
            ? PlaylistSort.shuffle
            : PlaylistSort.inOrder,
        repeat: PlaylistRepeat.fromName(playlistData['repeat']),
        resumeEnabled: playlistData['resumeEnabled'] as bool? ?? false,
      ));

      await repo.saveCard(CardRecord(
        cardId: cardId,
        setId: newSetId,
        isVirtual: cardData['isVirtual'] as bool? ?? false,
        lastAttached:
            DateTime.tryParse(cardData['lastAttached'] as String? ?? '') ??
                DateTime.now(),
        cardAttachCounter: cardData['attachCounter'] as int? ?? 0,
        playlistId: playlistId,
      ));

      final mediaList = playlistData['media'] as List<dynamic>? ?? [];
      for (int j = 0; j < mediaList.length; j++) {
        final m = mediaList[j] as Map<String, dynamic>;
        final typeStr = m['type'] as String? ?? 'none';
        final mediaType = LautiMediaType.values.firstWhere(
          (e) => e.name == typeStr,
          orElse: () => LautiMediaType.none,
        );

        if (mediaType == LautiMediaType.subsonic) hasSubsonicMedia = true;
        String url = m['url'] as String? ?? '';
        if (mediaType == LautiMediaType.local || mediaType == LautiMediaType.record) {
          final filename = m['filename'] as String? ?? '';
          if (filename.isNotEmpty) {
            url = audioFileMap[filename] ?? '';
          }
        }

        await repo.saveMedia(MediaRecord(
          mediaId: idBase + i * 10000 + j,
          playlistId: playlistId,
          position: m['position'] as int? ?? j,
          type: mediaType,
          url: url,
          name: m['name'] as String? ?? '',
          durationInSeconds:
              (m['durationInSeconds'] as num?)?.toDouble() ?? 0.0,
          rssOption: LautiRssOption.values.firstWhere(
            (e) => e.name == (m['rssOption'] as String? ?? 'none'),
            orElse: () => LautiRssOption.none,
          ),
          albumId: m['albumId'] as String? ?? '',
          coverArtId: m['coverArtId'] as String? ?? '',
          artist: m['artist'] as String? ?? '',
        ));
      }
    }

    // Imported rows bypass LautiMedia.setSubsonicSong, so download their
    // songs here (no-op while caching is off; already-cached songs skipped).
    if (hasSubsonicMedia) {
      unawaited(SubsonicCache.instance.cacheAll());
    }
    // Covers are always on (not gated by the song cache switch).
    unawaited(SubsonicCoverCache.instance.cacheAll());
  }
}
