import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _saveSubsonic(int mediaId, int playlistId, String songId,
        {String coverArtId = ''}) =>
    LautiRepository.instance.saveMedia(MediaRecord(
      mediaId: mediaId,
      playlistId: playlistId,
      position: mediaId,
      type: LautiMediaType.subsonic,
      url: songId,
      name: songId,
      coverArtId: coverArtId,
    ));

void main() {
  late Directory cacheDir;
  late Directory coverDir;

  setUp(() async {
    await LautiDb.initForTest();
    SharedPreferences.setMockInitialValues({});
    await NavidromeService.instance.load();
    cacheDir = await Directory.systemTemp.createTemp('subsonic_cache_test');
    SubsonicCache.overrideDirectoryForTest(cacheDir);
    coverDir = await Directory.systemTemp.createTemp('subsonic_cover_test');
    SubsonicCoverCache.overrideDirectoryForTest(coverDir);
  });

  tearDown(() async {
    SubsonicCache.overrideDirectoryForTest(null);
    SubsonicCoverCache.overrideDirectoryForTest(null);
    if (await cacheDir.exists()) await cacheDir.delete(recursive: true);
    if (await coverDir.exists()) await coverDir.delete(recursive: true);
  });

  test('loadSubsonicSongIds returns distinct song ids only', () async {
    await _saveSubsonic(1, 1, 'a');
    await _saveSubsonic(1, 2, 'a');
    await _saveSubsonic(2, 2, 'b');
    await LautiRepository.instance.saveMedia(const MediaRecord(
        mediaId: 3,
        playlistId: 2,
        position: 3,
        type: LautiMediaType.local,
        url: '/x.mp3'));

    expect(await LautiRepository.instance.loadSubsonicSongIds(),
        equals({'a', 'b'}));
  });

  test('pruneUnused keeps songs still used in another playlist', () async {
    await _saveSubsonic(1, 1, 'shared');
    await _saveSubsonic(1, 2, 'shared');
    await _saveSubsonic(2, 1, 'only-here');
    for (final id in ['shared', 'only-here']) {
      await File('${cacheDir.path}/$id.mp3').writeAsString('audio');
    }
    final unrelated = File('${cacheDir.path}/notes.txt')
      ..writeAsStringSync('x');

    // Remove both items from playlist 1: "shared" is still in playlist 2.
    await LautiRepository.instance.deleteMedia(1, 1);
    await LautiRepository.instance.deleteMedia(2, 1);
    await SubsonicCache.instance.pruneUnused();

    expect(await SubsonicCache.instance.cachedFile('shared'), isNotNull);
    expect(await SubsonicCache.instance.cachedFile('only-here'), isNull);
    expect(unrelated.existsSync(), isTrue);
  });

  test('pruneUnused removes covers no item references anymore', () async {
    await _saveSubsonic(1, 1, 'a', coverArtId: 'al-keep');
    await _saveSubsonic(2, 1, 'b', coverArtId: 'al-drop');
    final keep = File('${coverDir.path}/al-keep.img')..writeAsStringSync('img');
    final drop = File('${coverDir.path}/al-drop.img')..writeAsStringSync('img');

    await LautiRepository.instance.deleteMedia(2, 1);
    await SubsonicCache.instance.pruneUnused();

    expect(keep.existsSync(), isTrue);
    expect(drop.existsSync(), isFalse);
    expect(await SubsonicCoverCache.instance.coverFile('al-keep'), isNotNull);
  });

  test('pruneUnused keeps podcast covers referenced by an rss item', () async {
    const url = 'https://example.com/cover.jpg';
    await LautiRepository.instance.saveMedia(MediaRecord(
      mediaId: 7,
      playlistId: 1,
      position: 0,
      type: LautiMediaType.rss,
      url: 'https://example.com/feed.xml',
      name: 'Podcast',
      coverArtId: url,
    ));
    // Pre-seed the file under the hashed name so no network is needed.
    final cover =
        File('${coverDir.path}/u_${md5.convert(utf8.encode(url))}.img')
          ..writeAsStringSync('img');
    final orphan = File('${coverDir.path}/u_deadbeef.img')
      ..writeAsStringSync('img');

    await SubsonicCache.instance.pruneUnused();

    expect(cover.existsSync(), isTrue);
    expect(orphan.existsSync(), isFalse);
    expect(await SubsonicCoverCache.instance.coverFile(url), isNotNull);
  });

  test('ensureCached does nothing while caching is off', () async {
    await _saveSubsonic(1, 1, 'a');
    expect(NavidromeService.instance.isCacheEnabled, isFalse);

    await SubsonicCache.instance.ensureCached('a');
    await SubsonicCache.instance.cacheAll();

    expect(cacheDir.listSync(), isEmpty);
  });

  test('cache setting defaults to off and persists', () async {
    expect(NavidromeService.instance.isCacheEnabled, isFalse);
    await NavidromeService.instance.setCacheEnabled(true);
    await NavidromeService.instance.load();
    expect(NavidromeService.instance.isCacheEnabled, isTrue);
    await NavidromeService.instance.setCacheEnabled(false);
  });

  test('pruneUnused bumps revision only when a song file is removed', () async {
    await _saveSubsonic(1, 1, 'kept');
    await File('${cacheDir.path}/kept.mp3').writeAsString('audio');
    final start = SubsonicCache.instance.revision.value;

    await SubsonicCache.instance.pruneUnused();
    expect(SubsonicCache.instance.revision.value, start);

    await LautiRepository.instance.deleteMedia(1, 1);
    await SubsonicCache.instance.pruneUnused();
    expect(SubsonicCache.instance.revision.value, start + 1);
  });

  test('pruneUnused removes leftover .part files of unused songs', () async {
    await _saveSubsonic(1, 1, 'kept');
    final stale = File('${cacheDir.path}/gone.mp3.part')
      ..writeAsStringSync('partial');

    await SubsonicCache.instance.pruneUnused();

    expect(stale.existsSync(), isFalse);
  });

  test('cacheAll called during a pass runs one more pass', () async {
    await _saveSubsonic(1, 1, 'a');
    await NavidromeService.instance.setCacheEnabled(true);
    var passes = 0;
    void onProgress() {
      if (SubsonicCache.instance.progress.value?.done == 0) passes++;
    }

    SubsonicCache.instance.progress.addListener(onProgress);
    try {
      final first = SubsonicCache.instance.cacheAll();
      await SubsonicCache.instance.cacheAll();
      await first;
    } finally {
      SubsonicCache.instance.progress.removeListener(onProgress);
      await NavidromeService.instance.setCacheEnabled(false);
    }

    expect(passes, 2);
  });

  group('Feature: downloading songs (cache switch on)', () {
    final requested = <String>[];
    late http.Client client;

    setUp(() {
      requested.clear();
      client = _AudioClient(requested);
    });

    Future<void> givenServer() async {
      await NavidromeService.instance.save('https://m.example.com', 'u', 'p');
    }

    test('Scenario: ensureCached downloads once, then reuses the file',
        () async {
      await givenServer();
      await NavidromeService.instance.setCacheEnabled(true);
      final start = SubsonicCache.instance.revision.value;

      await http.runWithClient(() async {
        await SubsonicCache.instance.ensureCached('a');
        await SubsonicCache.instance.ensureCached('a');
      }, () => client);

      expect(requested, ['a']);
      expect(await SubsonicCache.instance.cachedFile('a'), isNotNull);
      expect(SubsonicCache.instance.revision.value, start + 1);
      await NavidromeService.instance.setCacheEnabled(false);
    });

    test('Scenario: a cached song stays usable after the switch is turned off',
        () async {
      await givenServer();
      await NavidromeService.instance.setCacheEnabled(true);
      await http.runWithClient(
          () => SubsonicCache.instance.ensureCached('a'), () => client);
      await NavidromeService.instance.setCacheEnabled(false);

      await http.runWithClient(
          () => SubsonicCache.instance.ensureCached('b'), () => client);

      expect(await SubsonicCache.instance.cachedFile('a'), isNotNull);
      expect(await SubsonicCache.instance.cachedFile('b'), isNull);
      expect(requested, ['a']);
    });

    test('Scenario: cacheAll fetches every distinct song and reports progress',
        () async {
      await givenServer();
      await _saveSubsonic(1, 1, 'a');
      await _saveSubsonic(1, 2, 'a');
      await _saveSubsonic(2, 2, 'b');
      await NavidromeService.instance.setCacheEnabled(true);
      final progress = <({int done, int total})>[];
      void listen() {
        final p = SubsonicCache.instance.progress.value;
        if (p != null) progress.add(p);
      }

      SubsonicCache.instance.progress.addListener(listen);
      await http.runWithClient(
          () => SubsonicCache.instance.cacheAll(), () => client);
      SubsonicCache.instance.progress.removeListener(listen);

      expect(requested.toSet(), {'a', 'b'});
      expect(progress.last, (done: 2, total: 2));
      expect(SubsonicCache.instance.progress.value, isNull);
      await NavidromeService.instance.setCacheEnabled(false);
    });

    test('Scenario: failed download is not cached and retried next time',
        () async {
      await givenServer();
      await NavidromeService.instance.setCacheEnabled(true);
      await http.runWithClient(
          () => SubsonicCache.instance.ensureCached('a'),
          () => _AudioClient(requested, status: 500));
      expect(await SubsonicCache.instance.cachedFile('a'), isNull);

      await http.runWithClient(
          () => SubsonicCache.instance.ensureCached('a'), () => client);
      expect(await SubsonicCache.instance.cachedFile('a'), isNotNull);
      await NavidromeService.instance.setCacheEnabled(false);
    });

    test('Scenario: switching off mid-pass stops further downloads', () async {
      await givenServer();
      await _saveSubsonic(1, 1, 'a');
      await _saveSubsonic(2, 1, 'b');
      await NavidromeService.instance.setCacheEnabled(true);
      final stopping = _AudioClient(requested,
          onRequest: () => NavidromeService.instance.setCacheEnabled(false));
      await http.runWithClient(
          () => SubsonicCache.instance.cacheAll(), () => stopping);
      expect(requested, hasLength(1));
    });
  });
}

class _AudioClient extends http.BaseClient {
  _AudioClient(this.requested, {this.status = 200, this.onRequest});
  final List<String> requested;
  final int status;
  final void Function()? onRequest;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requested.add(request.url.queryParameters['id'] ?? '');
    onRequest?.call();
    return http.StreamedResponse(Stream.value([1, 2]), status,
        headers: {'content-type': 'audio/mpeg'});
  }
}
