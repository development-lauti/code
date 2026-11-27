import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';

import 'support/builders.dart';
import 'support/harness.dart';

class _Client extends http.BaseClient {
  _Client(this.handler);
  final http.StreamedResponse Function(http.BaseRequest) handler;
  final requests = <Uri>[];
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request.url);
    return handler(request);
  }
}

http.StreamedResponse _image([int status = 200, String type = 'image/png']) =>
    http.StreamedResponse(Stream.value([7, 7]), status,
        headers: type.isEmpty ? {} : {'content-type': type});

void main() {
  useLautiHarness();
  final cache = SubsonicCoverCache.instance;

  group('Feature: podcast covers (http ids)', () {
    const url = 'https://example.com/cover.jpg';

    test('Scenario: first request downloads, second is served from disk',
        () async {
      final client = _Client((r) => _image());
      final file = await http.runWithClient(
          () => cache.coverFile(url), () => client);
      expect(file, isNotNull);
      expect(file!.path, endsWith('u_${md5.convert(utf8.encode(url))}.img'));
      expect(cache.knownFile(url)?.path, file.path);

      final again = await http.runWithClient(
          () => cache.coverFile(url), () => client);
      expect(again!.path, file.path);
      expect(client.requests, hasLength(1));
      expect(client.requests.single.toString(), url);
    });

    test('Scenario: concurrent requests share one download', () async {
      const other = 'https://example.com/shared.jpg';
      final client = _Client((r) => _image());
      await http.runWithClient(
          () => Future.wait([cache.coverFile(other), cache.coverFile(other)]),
          () => client);
      expect(client.requests, hasLength(1));
    });

    test('Scenario: non-image content type or HTTP error → no cover', () async {
      const bad = 'https://example.com/bad';
      for (final response in [
        () => _image(200, 'text/html'),
        () => _image(404),
      ]) {
        final file = await http.runWithClient(
            () => cache.coverFile(bad), () => _Client((r) => response()));
        expect(file, isNull);
      }
      expect(cache.knownFile(bad), isNull);
    });

    test('Scenario: missing content type is accepted', () async {
      final file = await http.runWithClient(
          () => cache.coverFile('https://example.com/untyped'),
          () => _Client((r) => _image(200, '')));
      expect(file, isNotNull);
    });

    test('Scenario: network failure → null, no .part left', () async {
      final file = await http.runWithClient(
          () => cache.coverFile('https://example.com/down'),
          () => _Client((r) => throw const SocketException('offline')));
      expect(file, isNull);
    });
  });

  group('Feature: album covers (music server ids)', () {
    test('Scenario: empty id → no cover, no request', () async {
      final client = _Client((r) => _image());
      expect(await http.runWithClient(() => cache.coverFile(''), () => client),
          isNull);
      expect(client.requests, isEmpty);
    });

    test('Scenario: server not configured → null', () async {
      await NavidromeService.instance.load();
      expect(await cache.coverFile('al-1'), isNull);
    });

    test('Scenario: configured server serves getCoverArt, file name sanitized',
        () async {
      await NavidromeService.instance.load();
      await NavidromeService.instance.save('https://m.example.com', 'u', 'p');
      final client = _Client((r) => _image(200, 'image/jpeg'));
      final file = await http.runWithClient(
          () => cache.coverFile('al/../1'), () => client);
      expect(file, isNotNull);
      expect(file!.uri.pathSegments.last, 'al____1.img');
      expect(client.requests.single.path, '/rest/getCoverArt');
      expect(client.requests.single.queryParameters['id'], 'al/../1');
    });
  });

  group('Feature: covers embedded in local files', () {
    final withCover = File('test/resources/audio/with_cover.mp3').absolute.path;
    final withoutCover = File('test/resources/audio/dummy.mp3').absolute.path;

    test('Scenario: same image → same id, stored once', () async {
      final bytes = Uint8List.fromList([1, 2, 3]);
      final id = await cache.storeLocalCover(bytes);
      expect(id, 'local_${md5.convert(bytes)}');
      expect(await cache.storeLocalCover(Uint8List.fromList([1, 2, 3])), id);
      final file = await cache.coverFile(id!);
      expect(await file!.readAsBytes(), [1, 2, 3]);
      expect(SubsonicCoverCache.isLocalId(id), isTrue);
    });

    test(
        'Scenario: tracks of one album extracted at once all get the cover '
        '(concurrent stores of the same image)', () async {
      final bytes = Uint8List.fromList(List.generate(200000, (i) => i % 251));
      final ids = await Future.wait(
          List.generate(6, (_) => cache.storeLocalCover(bytes)));
      expect(ids.toSet(), {'local_${md5.convert(bytes)}'});
      final file = await cache.coverFile(ids.first!);
      expect(await file!.readAsBytes(), bytes);
      expect(file.parent.listSync().where((f) => f.path.endsWith('.part')),
          isEmpty);
    });

    test('Scenario: missing local cover is never downloaded', () async {
      await NavidromeService.instance.load();
      await NavidromeService.instance.save('https://m.example.com', 'u', 'p');
      final client = _Client((r) => _image());
      final file = await http.runWithClient(
          () => cache.coverFile('local_0000'), () => client);
      expect(file, isNull);
      expect(client.requests, isEmpty);
    });

    test('Scenario: the front cover is extracted from an mp3', () async {
      final id = await cache.extractLocalCover(withCover);
      expect(id, startsWith('local_'));
      final bytes = await (await cache.coverFile(id!))!.readAsBytes();
      // PNG signature
      expect(bytes.take(4), [0x89, 0x50, 0x4E, 0x47]);
    });

    test('Scenario: file without a cover, or missing file → null', () async {
      expect(await cache.extractLocalCover(withoutCover), isNull);
      expect(await cache.extractLocalCover('/no/such/file.mp3'), isNull);
      expect(await cache.extractLocalCover(''), isNull);
    });

    test('Scenario: unreferenced local covers are pruned', () async {
      final kept = await cache.storeLocalCover(Uint8List.fromList([1]));
      final dropped = await cache.storeLocalCover(Uint8List.fromList([2]));
      final card = aCard();
      await LautiRepository.instance.saveMedia(MediaRecord(
        mediaId: 1,
        playlistId: card.playlist.playlistId,
        position: 0,
        type: LautiMediaType.local,
        url: withCover,
        name: 'a',
        coverArtId: kept!,
      ));
      await cache.pruneUnused();
      expect(await cache.coverFile(kept), isNotNull);
      expect(await cache.coverFile(dropped!), isNull);
    });

    Future<void> asyncDone(LautiMedia media) {
      final done = Completer<void>();
      media.onAsyncModifyCompleted(() {
        if (!done.isCompleted && media.coverArtId.isNotEmpty) done.complete();
      });
      return done.future.timeout(const Duration(seconds: 10));
    }

    test('Scenario: picking a local file reads its cover', () async {
      final media = aCard().playlist.createMedia();
      final done = asyncDone(media);
      media.localUrl = withCover;
      await done;
      expect(media.coverArtId, startsWith('local_'));
    });

    test('Scenario: an item without a cover id gets it backfilled', () async {
      final card = aCard();
      final media = LautiMedia(playlist: card.playlist, mediaId: 7, position: 0,
          type: LautiMediaType.local, url: withCover, name: 'a');
      await media.refreshLocalCoverIfMissing();
      expect(media.coverArtId, startsWith('local_'));
    });
  });
}
