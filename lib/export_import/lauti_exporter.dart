import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart' show Share, XFile;

class LautiExporter {
  /// Default export name for the Cards page, e.g. `2026-10-03-14-05-09`.
  static String defaultCardsName([DateTime? now]) {
    final d = now ?? DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}'
        '-${two(d.hour)}-${two(d.minute)}-${two(d.second)}';
  }

  static Future<void> exportSet(LautiSet set, {String? name}) async {
    final exportName = name ?? set.setId;
    final zipBytes = await buildArchiveBytes(set, name: exportName);

    final tmpDir = await getTemporaryDirectory();
    final safeId = exportName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    final zipPath = '${tmpDir.path}/$safeId.lauti';
    await File(zipPath).writeAsBytes(zipBytes);

    await shareFile(zipPath, exportName);
  }

  /// Hands the written `.lauti` file to the system: the share sheet, or on
  /// Linux its folder. The journey videos replace it, since they can't drive
  /// a system share sheet.
  static Future<void> Function(String path, String name) shareFile =
      _shareFile;

  static Future<void> _shareFile(String path, String name) async {
    if (Platform.isLinux) {
      await Process.run('xdg-open', [p.dirname(path)]);
    } else {
      await Share.shareXFiles([XFile(path)], subject: name);
    }
  }

  /// The `.lauti` zip (manifest + audio files) for [set], without sharing it.
  static Future<List<int>> buildArchiveBytes(LautiSet set,
      {String? name}) async {
    await set.load();

    final archive = Archive();
    final cardsList = <Map<String, dynamic>>[];

    for (final card in set.cards) {
      final mediaList = <Map<String, dynamic>>[];
      for (final m in card.playlist.media) {
        final entry = <String, dynamic>{
          'position': m.position,
          'type': m.type.name,
          'name': m.name,
          'durationInSeconds': m.durationInSeconds,
          'rssOption': m.rssOption.name,
        };
        if (m.type == LautiMediaType.local ||
            (m.type == LautiMediaType.record && m.url.isNotEmpty)) {
          final basename = p.basename(m.url);
          final zipPath = 'audio/${m.mediaId}_$basename';
          entry['filename'] = zipPath;
          final file = File(m.url);
          if (await file.exists()) {
            final bytes = await file.readAsBytes();
            archive.addFile(ArchiveFile(zipPath, bytes.length, bytes));
          }
        } else {
          entry['url'] = m.url;
        }
        // Only cover ids are exported, not images: the importing device
        // fetches and stores them itself (SubsonicCoverCache).
        if (m.type == LautiMediaType.subsonic) {
          entry['albumId'] = m.albumId;
          entry['coverArtId'] = m.coverArtId;
          if (m.artist.isNotEmpty) entry['artist'] = m.artist;
        } else if (m.type == LautiMediaType.rss) {
          entry['coverArtId'] = m.coverArtId;
        }
        mediaList.add(entry);
      }

      cardsList.add({
        'cardId': card.cardId,
        'isVirtual': card.isVirtual,
        'lastAttached': card.lastAttached.toIso8601String(),
        'attachCounter': card.cardAttachCounter,
        'playlist': {
          'name': card.playlist.name,
          'sort': card.playlist.sort.name,
          'repeat': card.playlist.repeat.name,
          'resumeEnabled': card.playlist.resumeEnabled,
          'media': mediaList,
        },
      });
    }

    final manifest = {
      'version': 1,
      'setId': name ?? set.setId,
      // Kept for older app versions, which only know on/off.
      'isAudioControlEnabled': set.kidsModeControls.hasAudioControls,
      'kidsModeControls': set.kidsModeControls.name,
      'maxVolume': set.maxVolume,
      'cards': cardsList,
    };

    final manifestBytes = utf8.encode(jsonEncode(manifest));
    archive.addFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));

    return ZipEncoder().encode(archive);
  }
}
