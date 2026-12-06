import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lauti/podcast_search/podcast_index_client.dart';

String _body(List<Map<String, Object?>> feeds) =>
    jsonEncode({'status': 'true', 'feeds': feeds, 'count': feeds.length});

PodcastIndexClient _client(MockClientHandler handler,
        {String key = 'KEY', String secret = 'SECRET'}) =>
    PodcastIndexClient(
      client: MockClient(handler),
      key: key,
      secret: secret,
      now: () => DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000),
    );

void main() {
  group('Feature: searching Podcast Index by title', () {
    test('Scenario: the request is signed as Podcast Index expects', () async {
      late http.Request sent;
      final client = _client((req) async {
        sent = req;
        return http.Response(_body([]), 200);
      });

      await client.search('  die maus ');

      expect(sent.url.host, 'api.podcastindex.org');
      expect(sent.url.path, '/api/1.0/search/byterm');
      expect(sent.url.queryParameters['q'], 'die maus');
      expect(sent.headers['X-Auth-Key'], 'KEY');
      expect(sent.headers['X-Auth-Date'], '1700000000');
      expect(sent.headers['Authorization'],
          sha1.convert(utf8.encode('KEYSECRET1700000000')).toString());
      expect(sent.headers['User-Agent'], startsWith('Lauti'));
    });

    test('Scenario: results are parsed, dead and URL-less feeds skipped',
        () async {
      final client = _client((_) async => http.Response(
          _body([
            {
              'title': 'Kakadu',
              'url': 'https://example.com/kakadu.xml',
              'author': 'Deutschlandfunk Kultur',
              'artwork': 'https://example.com/art.jpg',
              'image': 'https://example.com/img.jpg',
              'language': 'de',
              'dead': 0,
            },
            {
              'title': 'No artwork',
              'url': 'https://example.com/b.xml',
              'image': 'https://example.com/b.jpg',
            },
            {'title': 'Dead', 'url': 'https://example.com/dead.xml', 'dead': 1},
            {'title': 'No URL', 'url': ''},
          ]),
          200));

      final results = await client.search('x');

      expect(results.map((r) => r.title), ['Kakadu', 'No artwork']);
      expect(results.first.url, 'https://example.com/kakadu.xml');
      expect(results.first.author, 'Deutschlandfunk Kultur');
      expect(results.first.imageUrl, 'https://example.com/art.jpg');
      expect(results.first.language, 'de');
      expect(results.last.imageUrl, 'https://example.com/b.jpg');
    });

    test('Scenario: feeds in the app language come first, order kept',
        () async {
      final client = _client((_) async => http.Response(
          _body([
            {'title': 'A', 'url': 'https://a', 'language': 'en'},
            {'title': 'B', 'url': 'https://b', 'language': 'de-DE'},
            {'title': 'C', 'url': 'https://c', 'language': ''},
            {'title': 'D', 'url': 'https://d', 'language': 'de'},
          ]),
          200));

      final results = await client.search('x', preferredLanguage: 'de');

      expect(results.map((r) => r.title), ['B', 'D', 'A', 'C']);
    });

    test('Scenario: an HTTP error throws PodcastSearchException', () async {
      final client = _client((_) async => http.Response('nope', 401));
      expect(client.search('x'), throwsA(isA<PodcastSearchException>()));
    });

    test('Scenario: a broken response throws PodcastSearchException',
        () async {
      final client = _client((_) async => http.Response('<html>', 200));
      expect(client.search('x'), throwsA(isA<PodcastSearchException>()));
    });

    test('Scenario: being offline throws PodcastSearchException', () async {
      final client =
          _client((_) async => throw http.ClientException('no network'));
      expect(client.search('x'), throwsA(isA<PodcastSearchException>()));
    });

    test('Scenario: without an API key nothing is sent', () async {
      var calls = 0;
      final client = _client((_) async {
        calls++;
        return http.Response(_body([]), 200);
      }, key: '', secret: '');

      expect(client.isEnabled, isFalse);
      expect(await client.search('kakadu'), isEmpty);
      expect(calls, 0);
    });

    test('Scenario: an empty query sends nothing', () async {
      var calls = 0;
      final client = _client((_) async {
        calls++;
        return http.Response(_body([]), 200);
      });

      expect(await client.search('   '), isEmpty);
      expect(calls, 0);
    });
  });
}
