import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/export_import/lauti_exporter.dart';
import 'package:lauti/export_import/lauti_importer.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/storage/lauti_repository.dart';

import 'support/harness.dart';

const _pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

Future<void> _seedSet(String setId,
    {required String audioPath,
    KidsModeControls controls = KidsModeControls.buttons}) async {
  final repo = LautiRepository.instance;
  await repo.saveSet(SetRecord(
      setId: setId, kidsModeControls: controls, maxVolume: 0.4));
  await repo.savePlaylist(PlaylistRecord(
      playlistId: 1,
      cardId: 'card-1',
      setId: setId,
      name: 'Bedtime',
      sort: PlaylistSort.shuffle,
      repeat: PlaylistRepeat.repeat,
      resumeEnabled: true));
  await repo.saveCard(CardRecord(
      cardId: 'card-1',
      setId: setId,
      lastAttached: DateTime.parse('2026-05-06T07:08:09.000'),
      cardAttachCounter: 3,
      playlistId: 1));
  await repo.saveMedia(MediaRecord(
      mediaId: 1,
      playlistId: 1,
      position: 0,
      type: LautiMediaType.local,
      url: audioPath,
      name: 'lullaby',
      durationInSeconds: 61));
  await repo.saveMedia(MediaRecord(
      mediaId: 2,
      playlistId: 1,
      position: 1,
      type: LautiMediaType.rss,
      url: 'https://example.com/feed.xml',
      name: 'Podcast',
      rssOption: LautiRssOption.random,
      coverArtId: 'https://example.com/cover.jpg'));
  await repo.saveMedia(MediaRecord(
      mediaId: 3,
      playlistId: 1,
      position: 2,
      type: LautiMediaType.subsonic,
      url: 'song-42',
      name: 'Song',
      albumId: 'alb-1',
      coverArtId: 'cover-1',
      artist: 'Rolf Zuckowski'));
}

void main() {
  useLautiHarness();
  late Directory tmp;
  late Directory docs;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('lauti_export_import');
    docs = Directory('${tmp.path}/docs')..createSync();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProviderChannel, (call) async => docs.path);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProviderChannel, null);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await tmp.delete(recursive: true);
  });

  Future<String> exportToFile(String setId) async {
    final lauti = Lauti();
    await lauti.initialize(); // loads set settings like app start does
    final set = lauti.getOrCreateSet(setId);
    final bytes = await LautiExporter.buildArchiveBytes(set);
    final file = File('${tmp.path}/export.lauti')..writeAsBytesSync(bytes);
    return file.path;
  }

  File writeAudio() =>
      File('${tmp.path}/lullaby.mp3')..writeAsBytesSync([1, 2, 3, 4, 5]);

  group('Feature: export name', () {
    test('Scenario: the Cards default name is a yyyy-mm-dd-hh-mm-ss timestamp', () {
      expect(LautiExporter.defaultCardsName(DateTime(2026, 10, 3, 14, 5, 9)),
          '2026-10-03-14-05-09');
    });

    test('Scenario: an explicit name becomes the suggested import name',
        () async {
      final lauti = Lauti();
      await lauti.initialize();
      final set = lauti.getOrCreateSet('');
      final bytes =
          await LautiExporter.buildArchiveBytes(set, name: '2026-10-03-14-05-09');
      final file = File('${tmp.path}/named.lauti')..writeAsBytesSync(bytes);

      expect(await LautiImporter.readSuggestedName(file.path),
          '2026-10-03-14-05-09');
    });
  });

  group('Feature: export → import round-trip', () {
    test('Scenario: the card-list Kids Mode survives export and import',
        () async {
      final audio = writeAudio();
      await _seedSet('Original',
          audioPath: audio.path, controls: KidsModeControls.list);
      final file = await exportToFile('Original');

      await LautiImporter.importSet(file, 'Copy');

      final set = (await LautiRepository.instance.loadSet('Copy'))!;
      expect(set.kidsModeControls, KidsModeControls.list);
    });

    test('Scenario: an exported set is imported under a new name unchanged',
        () async {
      final audio = writeAudio();
      await _seedSet('Original', audioPath: audio.path);
      final file = await exportToFile('Original');

      await LautiImporter.importSet(file, 'Copy');

      final repo = LautiRepository.instance;
      final set = (await repo.loadSet('Copy'))!;
      expect(set.kidsModeControls, KidsModeControls.buttons);
      expect(set.maxVolume, 0.4);

      final card = (await repo.loadCards('Copy')).single;
      expect(card.cardId, 'card-1');
      expect(card.cardAttachCounter, 3);
      expect(card.lastAttached, DateTime.parse('2026-05-06T07:08:09.000'));

      final playlist = (await repo.loadPlaylist(card.playlistId!))!;
      expect(playlist.name, 'Bedtime');
      expect(playlist.sort, PlaylistSort.shuffle);
      expect(playlist.repeat, PlaylistRepeat.repeat);
      expect(playlist.resumeEnabled, isTrue);

      final media = await repo.loadMedia(card.playlistId!);
      expect(media.map((m) => m.type),
          [LautiMediaType.local, LautiMediaType.rss, LautiMediaType.subsonic]);
      expect(media[0].name, 'lullaby');
      expect(media[0].durationInSeconds, 61);
      expect(media[1].url, 'https://example.com/feed.xml');
      expect(media[1].rssOption, LautiRssOption.random);
      expect(media[1].coverArtId, 'https://example.com/cover.jpg');
      expect(media[2].url, 'song-42');
      expect(media[2].albumId, 'alb-1');
      expect(media[2].artist, 'Rolf Zuckowski');
      expect(media[2].coverArtId, 'cover-1');
    });

    test('Scenario: local audio is bundled and restored into app storage',
        () async {
      final audio = writeAudio();
      await _seedSet('Original', audioPath: audio.path);
      final file = await exportToFile('Original');

      await LautiImporter.importSet(file, 'Copy');

      final card = (await LautiRepository.instance.loadCards('Copy')).single;
      final local = (await LautiRepository.instance.loadMedia(card.playlistId!))
          .first;
      expect(local.url, startsWith('${docs.path}/audio/'));
      expect(File(local.url).readAsBytesSync(), [1, 2, 3, 4, 5]);
    });

    test('Scenario: the original set is untouched by the import', () async {
      final audio = writeAudio();
      await _seedSet('Original', audioPath: audio.path);
      final file = await exportToFile('Original');

      await LautiImporter.importSet(file, 'Copy');

      final repo = LautiRepository.instance;
      expect((await repo.loadCards('Original')).single.playlistId, 1);
      expect(await repo.loadMedia(1), hasLength(3));
    });

    test('Scenario: the suggested name is the exported set name', () async {
      await _seedSet('Original', audioPath: '/nowhere.mp3');
      final file = await exportToFile('Original');

      expect(await LautiImporter.readSuggestedName(file), 'Original');
    });

    test('Scenario: a missing audio file exports without crashing and '
        'imports as an empty local item', () async {
      await _seedSet('Original', audioPath: '/does/not/exist.mp3');
      final file = await exportToFile('Original');

      await LautiImporter.importSet(file, 'Copy');

      final card = (await LautiRepository.instance.loadCards('Copy')).single;
      final media = await LautiRepository.instance.loadMedia(card.playlistId!);
      expect(media.first.type, LautiMediaType.local);
      expect(media.first.url, '');
    });
  });

  group('Feature: importing music-server items', () {
    test('Scenario: with caching on, the imported songs are downloaded',
        () async {
      await _seedSet('Original', audioPath: '/nowhere.mp3');
      final file = await exportToFile('Original');
      await NavidromeService.instance.save('https://music.example', 'u', 'p');
      await NavidromeService.instance.setCacheEnabled(true);
      final requested = <Uri>[];

      await http.runWithClient(() async {
        await LautiImporter.importSet(file, 'Copy');
        for (var i = 0; i < 100 && requested.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }, () => MockClient.streaming((request, _) async {
            requested.add(request.url);
            return http.StreamedResponse(
                Stream.value([1, 2, 3]), 200,
                headers: {'content-type': 'audio/mpeg'});
          }));

      final stream = requested.where((u) => u.path == '/rest/stream');
      expect(stream, isNotEmpty);
      expect(stream.first.queryParameters['id'], 'song-42');
      await NavidromeService.instance.setCacheEnabled(false);
    });

    test('Scenario: with caching off, nothing is downloaded', () async {
      await _seedSet('Original', audioPath: '/nowhere.mp3');
      final file = await exportToFile('Original');
      await NavidromeService.instance.save('https://music.example', 'u', 'p');
      await NavidromeService.instance.setCacheEnabled(false);
      final requested = <Uri>[];

      await http.runWithClient(() async {
        await LautiImporter.importSet(file, 'Copy');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }, () => MockClient((request) async {
            requested.add(request.url);
            return http.Response('', 200);
          }));

      // Covers are always fetched on import; only songs are gated by the switch.
      expect(requested.where((u) => u.path.contains('/rest/stream')), isEmpty);
      expect(await LautiRepository.instance.loadSet('Copy'), isNotNull);
    });
  });

  group('Feature: malformed import files are rejected without data loss', () {
    Future<void> expectRejected(String path) async {
      await _seedSet('Existing', audioPath: '/a.mp3');
      final repo = LautiRepository.instance;
      final setsBefore = (await repo.loadAllSets()).length;

      await expectLater(LautiImporter.importSet(path, 'Imported'), throwsA(anything));

      expect(await repo.loadSet('Imported'), isNull);
      expect((await repo.loadAllSets()).length, setsBefore);
      expect(await repo.loadMedia(1), hasLength(3));
    }

    test('Scenario: a file that is not a zip', () async {
      final f = File('${tmp.path}/bad.lauti')..writeAsStringSync('hello');

      await expectRejected(f.path);
      expect(await LautiImporter.readSuggestedName(f.path), isNull);
    });

    test('Scenario: a zip without a manifest', () async {
      final archive = Archive()..addFile(ArchiveFile('x.txt', 1, [1]));
      final f = File('${tmp.path}/nomanifest.lauti')
        ..writeAsBytesSync(ZipEncoder().encode(archive));

      await expectRejected(f.path);
      expect(await LautiImporter.readSuggestedName(f.path), isNull);
    });

    test('Scenario: a manifest that is not JSON', () async {
      final bytes = utf8.encode('not json');
      final archive = Archive()
        ..addFile(ArchiveFile('manifest.json', bytes.length, bytes));
      final f = File('${tmp.path}/badjson.lauti')
        ..writeAsBytesSync(ZipEncoder().encode(archive));

      await expectRejected(f.path);
      expect(await LautiImporter.readSuggestedName(f.path), isNull);
    });

    test('Scenario: a file that does not exist', () async {
      await expectRejected('${tmp.path}/missing.lauti');
    });
  });
}
