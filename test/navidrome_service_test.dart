import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

Future<T> _withServer<T>(
    Future<http.Response> Function(http.Request) handler, Future<T> Function() body) {
  return http.runWithClient(
      body, () => MockClient((r) => handler(r)));
}

http.Response _json(Object body, [int status = 200]) => http.Response(
    jsonEncode(body), status,
    headers: {'content-type': 'application/json'});

Map<String, dynamic> _ok(Map<String, dynamic> extra) => {
      'subsonic-response': {'status': 'ok', ...extra}
    };

void main() {
  useLautiHarness();
  final service = NavidromeService.instance;

  Future<void> givenServer() async {
    await service.load();
    await service.save('https://music.example.com/', ' alice ', 'secret');
  }

  group('Feature: connecting to a music server', () {
    test('Scenario: unconfigured service never touches the network', () async {
      await service.load();
      var calls = 0;
      await _withServer((r) async {
        calls++;
        return _json(_ok({}));
      }, () async {
        expect(service.isConfigured, isFalse);
        expect(await service.testConnection(), isFalse);
        expect(await service.search('x'), isEmpty);
        expect(await service.fetchSongInfo('1'), isNull);
        expect(await service.downloadSong('1', File('/tmp/never')), isFalse);
      });
      expect(calls, 0);
    });

    test('Scenario: saving trims the URL and username and persists', () async {
      await givenServer();
      expect(service.serverUrl, 'https://music.example.com');
      expect(service.username, 'alice');
      await service.load();
      expect(service.serverUrl, 'https://music.example.com');
      expect(service.isConfigured, isTrue);
    });

    test('Scenario: ping ok → connected and remembered as ever-connected',
        () async {
      await givenServer();
      expect(service.hasEverConnected, isFalse);
      final ok = await _withServer(
          (r) async => _json(_ok({})), service.testConnection);
      expect(ok, isTrue);
      expect(service.hasEverConnected, isTrue);
      await service.load();
      expect(service.hasEverConnected, isTrue);
    });

    test('Scenario: ping sends salted-token auth, never the password',
        () async {
      await givenServer();
      late Uri uri;
      await _withServer((r) async {
        uri = r.url;
        return _json(_ok({}));
      }, service.testConnection);

      final q = uri.queryParameters;
      expect(uri.path, '/rest/ping');
      expect(q['u'], 'alice');
      expect(q['v'], '1.16.1');
      expect(q['c'], 'lauti');
      expect(q['f'], 'json');
      expect(q['s'], hasLength(8));
      expect(q['t'], md5.convert(utf8.encode('secret${q['s']}')).toString());
      expect(uri.toString(), isNot(contains('secret')));
      expect(q.containsKey('p'), isFalse);
    });

    test('Scenario: every request uses a fresh salt', () async {
      await givenServer();
      final salts = <String>{};
      await _withServer((r) async {
        salts.add(r.url.queryParameters['s']!);
        return _json(_ok({}));
      }, () async {
        for (var i = 0; i < 5; i++) {
          await service.testConnection();
        }
      });
      expect(salts.length, greaterThan(1));
    });

    test('Scenario: wrong credentials, HTTP error, junk body, timeout → '
        'not connected', () async {
      await givenServer();
      final failures = <Future<http.Response> Function(http.Request)>[
        (r) async => _json({
              'subsonic-response': {
                'status': 'failed',
                'error': {'code': 40}
              }
            }),
        (r) async => http.Response('nope', 500),
        (r) async => http.Response('<html>not json</html>', 200),
        (r) async => _json({'other': 1}),
        (r) async => throw TimeoutException('slow'),
        (r) async => throw const SocketException('offline'),
      ];
      for (final f in failures) {
        expect(await _withServer(f, service.testConnection), isFalse);
      }
      expect(service.hasEverConnected, isFalse);
    });

    test('Scenario: a ping that never answers gives up after 8 seconds',
        () async {
      await givenServer();
      final never = Completer<http.Response>();
      final stopwatch = Stopwatch()..start();
      // The service's own 8 s timeout must fire (the outer 12 s is a guard
      // that would flip the result to true).
      final result = await _withServer((r) => never.future, () async {
        return service
            .testConnection()
            .timeout(const Duration(seconds: 12), onTimeout: () => true);
      });
      expect(result, isFalse);
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 11)));
    }, timeout: const Timeout(Duration(seconds: 20)));
  });

  group('Feature: searching the music server', () {
    test('Scenario: search3 results are parsed into songs', () async {
      await givenServer();
      late Uri uri;
      final songs = await _withServer((r) async {
        uri = r.url;
        return _json(_ok({
          'searchResult3': {
            'song': [
              {
                'id': 's1',
                'title': 'Lullaby',
                'artist': 'Mum',
                'album': 'Night',
                'albumId': 'al1',
                'coverArt': 'al-al1',
                'duration': 125,
              },
              {'id': 's2'},
            ]
          }
        }));
      }, () => service.search('  lull  '));

      expect(uri.path, '/rest/search3');
      expect(uri.queryParameters['query'], 'lull');
      expect(uri.queryParameters['songCount'], '30');
      expect(songs, hasLength(2));
      expect(songs[0].id, 's1');
      expect(songs[0].title, 'Lullaby');
      expect(songs[0].artist, 'Mum');
      expect(songs[0].albumId, 'al1');
      expect(songs[0].coverArt, 'al-al1');
      expect(songs[0].durationSeconds, 125);
      // Missing optional fields default to empty / zero.
      expect(songs[1].title, '');
      expect(songs[1].durationSeconds, 0);
    });

    test('Scenario: blank query, no hits, failed or broken response → empty',
        () async {
      await givenServer();
      var calls = 0;
      Future<http.Response> count(http.Response r) async {
        calls++;
        return r;
      }

      expect(await service.search('   '), isEmpty);
      expect(calls, 0);

      final responses = [
        _json(_ok({})), // no searchResult3
        _json(_ok({'searchResult3': {}})), // no songs
        _json({
          'subsonic-response': {'status': 'failed'}
        }),
        http.Response('err', 503),
        http.Response('garbage', 200),
      ];
      for (final response in responses) {
        expect(
            await _withServer((r) => count(response), () => service.search('x')),
            isEmpty);
      }
      expect(calls, responses.length);
    });
  });

  group('Feature: stream URLs', () {
    test('Scenario: stream URL carries id, format and auth', () async {
      await givenServer();
      final uri = Uri.parse(service.getStreamUrl('song 1'));
      expect(uri.path, '/rest/stream');
      expect(uri.host, 'music.example.com');
      expect(uri.queryParameters['id'], 'song 1');
      expect(uri.queryParameters['format'], 'mp3');
      expect(uri.queryParameters['maxBitRate'], '320');
      expect(uri.queryParameters['u'], 'alice');
    });
  });

  group('Feature: getSong backfill', () {
    test('Scenario: duration, album and cover come back', () async {
      await givenServer();
      late Uri uri;
      final info = await _withServer((r) async {
        uri = r.url;
        return _json(_ok({
          'song': {
            'duration': 200,
            'albumId': 'al9',
            'coverArt': 'al-9',
            'artist': 'Rolf Zuckowski'
          }
        }));
      }, () => service.fetchSongInfo('s9'));

      expect(uri.path, '/rest/getSong');
      expect(uri.queryParameters['id'], 's9');
      expect(info, isNotNull);
      expect(info!.duration, 200);
      expect(info.albumId, 'al9');
      expect(info.coverArt, 'al-9');
      expect(info.artist, 'Rolf Zuckowski');
    });

    test('Scenario: sparse song, failed status, HTTP error, offline → '
        'defaults or null', () async {
      await givenServer();
      final sparse = await _withServer(
          (r) async => _json(_ok({'song': <String, dynamic>{}})),
          () => service.fetchSongInfo('s'));
      expect(sparse!.duration, 0);
      expect(sparse.albumId, '');
      expect(sparse.artist, '');

      final bad = <Future<http.Response> Function(http.Request)>[
        (r) async => _json(_ok({})), // no song
        (r) async => _json({
              'subsonic-response': {'status': 'failed'}
            }),
        (r) async => http.Response('x', 404),
        (r) async => throw const SocketException('offline'),
      ];
      for (final f in bad) {
        expect(await _withServer(f, () => service.fetchSongInfo('s')), isNull);
      }
    });
  });

  group('Feature: downloads', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('navidrome_dl'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<bool> download(http.StreamedResponse Function(http.BaseRequest) f,
        File target) {
      return http.runWithClient(() => service.downloadSong('s1', target),
          () => _StreamClient(f));
    }

    test('Scenario: audio response is written atomically (no .part left)',
        () async {
      await givenServer();
      final target = File('${dir.path}/s1.mp3');
      final ok = await download(
          (r) => http.StreamedResponse(
              Stream.value([1, 2, 3]), 200,
              headers: {'content-type': 'audio/mpeg'}),
          target);
      expect(ok, isTrue);
      expect(target.readAsBytesSync(), [1, 2, 3]);
      expect(File('${target.path}.part').existsSync(), isFalse);
    });

    test('Scenario: server error reported as 200 JSON/XML is rejected',
        () async {
      await givenServer();
      for (final type in ['application/json', 'text/xml; charset=utf-8']) {
        final target = File('${dir.path}/err.mp3');
        final ok = await download(
            (r) => http.StreamedResponse(Stream.value(utf8.encode('{}')), 200,
                headers: {'content-type': type}),
            target);
        expect(ok, isFalse, reason: type);
        expect(target.existsSync(), isFalse);
      }
    });

    test('Scenario: HTTP failure or broken stream leaves nothing behind',
        () async {
      await givenServer();
      final target = File('${dir.path}/x.mp3');
      expect(
          await download(
              (r) => http.StreamedResponse(const Stream.empty(), 404), target),
          isFalse);
      expect(
          await download(
              (r) => http.StreamedResponse(
                  Stream<List<int>>.multi((c) {
                    c.add([1]);
                    c.addError(const SocketException('drop'));
                    c.close();
                  }),
                  200,
                  headers: {'content-type': 'audio/mpeg'}),
              target),
          isFalse);
      expect(target.existsSync(), isFalse);
      expect(File('${target.path}.part').existsSync(), isFalse);
    });

    test('Scenario: cover art request asks for the size, token-authenticated',
        () async {
      await givenServer();
      late Uri uri;
      final target = File('${dir.path}/c.img');
      final ok = await http.runWithClient(
          () => service.downloadCoverArt('al-1', target, size: 128),
          () => _StreamClient((r) {
                uri = r.url;
                return http.StreamedResponse(Stream.value([9]), 200,
                    headers: {'content-type': 'image/jpeg'});
              }));
      expect(ok, isTrue);
      expect(uri.path, '/rest/getCoverArt');
      expect(uri.queryParameters['id'], 'al-1');
      expect(uri.queryParameters['size'], '128');
      expect(uri.queryParameters.containsKey('t'), isTrue);
    });
  });

  group('Feature: cache switch setting', () {
    test('Scenario: defaults off, survives reload', () async {
      await service.load();
      expect(service.isCacheEnabled, isFalse);
      await service.setCacheEnabled(true);
      SharedPreferences.getInstance(); // already mocked; reload from prefs
      await service.load();
      expect(service.isCacheEnabled, isTrue);
      await service.setCacheEnabled(false);
    });
  });
}

class _StreamClient extends http.BaseClient {
  _StreamClient(this._handler);
  final http.StreamedResponse Function(http.BaseRequest) _handler;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      _handler(request);
}
