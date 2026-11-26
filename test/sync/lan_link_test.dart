import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/sync/coupling.dart';
import 'package:lauti/sync/coupling_service.dart';
import 'package:lauti/sync/lan_link.dart';
import 'package:lauti/sync/set_applier.dart';
import 'package:lauti/sync/sync_link.dart';

import '../support/harness.dart';
import 'coupling_service_test.dart' show seedSet;

void main() {
  useLautiHarness();
  late Directory tmp;
  late String audioPath;

  setUp(() async {
    // flutter_test answers every HttpClient request with 400; these tests
    // talk to real local servers.
    HttpOverrides.global = _RealHttp();
    tmp = await Directory.systemTemp.createTemp('lauti_lan');
    BlobStore.overrideDirectoryForTest(Directory('${tmp.path}/blobs'));
    audioPath = '${tmp.path}/song.mp3';
    // Bigger than one chunk, so the file travels in several frames.
    await File(audioPath).writeAsBytes(List.generate(300000, (i) => i % 253));
    await seedSet('A', audioPath);
  });

  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    BlobStore.overrideDirectoryForTest(null);
    BlobStore.visibleLocalFileForTest = null;
    HttpOverrides.global = null;
    await tmp.delete(recursive: true);
  });

  Future<(CouplingService, LanLink, Lauti)> phone(String id, String set) async {
    final lauti = Lauti();
    await lauti.initialize();
    final link = LanLink(useMdns: false);
    final service = CouplingService(
      lauti: lauti,
      deviceId: id,
      links: [link],
      ownsSet: (s) => s == set,
      publishDelay: const Duration(hours: 1),
      prefetchServerFiles: false,
      lanDiscoveryWait: Duration.zero,
    );
    await service.start();
    return (service, link, lauti);
  }

  test('Scenario: two phones on the same Wi-Fi couple, edit and pull',
      () async {
    final (a, linkA, lautiA) = await phone('aaaaaaaaaaaaaaaa', 'A');
    final (b, linkB, lautiB) = await phone('bbbbbbbbbbbbbbbb', 'B');
    final code = await a.couple('A', approve: (_) async => true); // starts A's server
    await b.ensureLinks();
    linkB.addPeerForTest(a.deviceId, '127.0.0.1', linkA.port!);
    final preview = await b.fetchForJoin(code);
    expect(preview.cardCount, 2);
    // Phone B doesn't have phone A's song (they share the test database).
    BlobStore.visibleLocalFileForTest = (path) => path != audioPath;
    final progress = <(int, int)>[];
    await b.completeJoin(preview, 'B',
        onProgress: (done, total) => progress.add((done, total)));
    // The 300 KB song arrives in several frames, each one reported.
    expect(progress.length, greaterThan(3));
    expect(progress.first.$1, 0);
    expect(progress.last.$1, progress.last.$2);
    expect(progress.last.$2, 300000);
    for (var i = 1; i < progress.length; i++) {
      expect(progress[i].$1, greaterThan(progress[i - 1].$1));
    }
    linkA.addPeerForTest(b.deviceId, '127.0.0.1', linkB.port!);

    final media = lautiB.getOrCreateSet('B').cards
        .firstWhere((c) => c.cardId == 'card-0')
        .playlist
        .media
        .single;
    expect(await File(media.url).readAsBytes(),
        await File(audioPath).readAsBytes());

    lautiA.getOrCreateSet('A').cards.first.playlist.name = 'Over Wi-Fi';
    await settleDb();
    await a.checkNow();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(b.couplingFor('B')!.state, CouplingState.changesAvailable);

    final result = await b.pull('B', onConflict: () async => null);
    expect(result.status, PullStatus.updated);
    expect(result.diff.modified, 1);
    await a.stop();
    await b.stop();
  });

  group('Limits for strangers', () {
    Future<int> post(int port, {String? tag, List<int> body = const [1, 2, 3]}) async {
      final client = HttpClient();
      try {
        final request = await client.postUrl(
            Uri(scheme: 'http', host: '127.0.0.1', port: port, path: '/sync'));
        if (tag != null) request.headers.set('x-lauti-tag', tag);
        request.contentLength = body.length;
        request.add(body);
        final response = await request.close();
        await response.drain<void>();
        return response.statusCode;
      } on HttpException {
        // Refused before the body was read: the connection may be cut.
        return -1;
      } on SocketException {
        return -1;
      } finally {
        client.close(force: true);
      }
    }

    test('Scenario: a request for an unknown group is refused', () async {
      final (a, linkA, _) = await phone('aaaaaaaaaaaaaaaa', 'A');
      await a.ensureLinks();
      expect(await post(linkA.port!, tag: 'unknown'), HttpStatus.notFound);
      expect(await post(linkA.port!), HttpStatus.notFound);
      await a.stop();
    });

    test('Scenario: an oversized request is refused', () async {
      final (a, linkA, _) = await phone('aaaaaaaaaaaaaaaa', 'A');
      final code = await a.couple('A', approve: (_) async => true);
      final status = await post(linkA.port!,
          tag: code.inviteTag, body: Uint8List(LanLink.maxBodyBytes + 1));
      expect(status, anyOf(HttpStatus.requestEntityTooLarge, -1));
      await a.stop();
    });

    test('Scenario: an address that keeps sending bad requests is blocked',
        () async {
      final (a, linkA, _) = await phone('aaaaaaaaaaaaaaaa', 'A');
      final code = await a.couple('A', approve: (_) async => true);
      for (var i = 0; i < LanLink.strikeLimit; i++) {
        // Right tag, but not sealed with the code's key.
        expect(await post(linkA.port!, tag: code.inviteTag), HttpStatus.ok);
      }
      expect(await post(linkA.port!, tag: code.inviteTag),
          HttpStatus.tooManyRequests);
      await a.stop();
    });
  });

  test('frames survive arbitrary chunking', () async {
    final frames = [
      for (var i = 0; i < 5; i++) Uint8List.fromList(List.generate(i * 7, (j) => j))
    ];
    final bytes = [for (final f in frames) ...FrameCodec.encode(f)];
    final chunked = Stream.fromIterable([
      for (var i = 0; i < bytes.length; i += 3)
        bytes.sublist(i, i + 3 > bytes.length ? bytes.length : i + 3)
    ]);
    final decoded = await FrameCodec.decode(chunked).toList();
    expect(decoded.map((f) => f.toList()), frames.map((f) => f.toList()));
  });
}


class _RealHttp extends HttpOverrides {}
