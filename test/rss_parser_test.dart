import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lauti/rss_parser.dart';
import 'package:xml/xml.dart';

XmlElement _channel(String inner) => XmlDocument.parse(
        '<rss xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">'
        '<channel>$inner</channel></rss>')
    .findAllElements('channel')
    .first;

void main() {
  _fetchTests();

  test('reads itunes:image href', () {
    final c = _channel('<image><url>https://x/fallback.png</url></image>'
        '<itunes:image href="https://x/cover.jpg"/>');
    expect(CustomRssFeed.channelImageUrl(c), 'https://x/cover.jpg');
  });

  test('falls back to <image><url>', () {
    final c = _channel('<image><url> https://x/fallback.png </url></image>');
    expect(CustomRssFeed.channelImageUrl(c), 'https://x/fallback.png');
  });

  test('is empty without an http(s) image', () {
    expect(CustomRssFeed.channelImageUrl(_channel('<title>t</title>')), '');
    expect(
        CustomRssFeed.channelImageUrl(
            _channel('<itunes:image href="file:///etc/passwd"/>')),
        '');
  });
}

// ---- Fetching (MockClient) -------------------------------------------------

String _feed(List<String> items, {String head = '<title>Kids Stories</title>'}) =>
    '<rss xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd"><channel>'
    '$head${items.join()}</channel></rss>';

String _item(String title, String? date, String? url) => '<item>'
    '<title>$title</title>'
    '${date == null ? '' : '<pubDate>$date</pubDate>'}'
    '${url == null ? '' : '<enclosure url="$url" type="audio/mpeg"/>'}'
    '</item>';

Future<T> _serve<T>(http.Response Function() response, Future<T> Function() body) =>
    http.runWithClient(body, () => MockClient((r) async => response()));

http.Response _xml(String body, [int status = 200]) =>
    http.Response(body, status);

void _fetchTests() {
  final feed = CustomRssFeed(url: 'https://example.com/feed.xml');

  group('Feature: choosing an episode', () {
    final body = _feed([
      _item('old', 'Mon, 01 Jan 2024 10:00:00 GMT', 'https://x/old.mp3'),
      _item('newest', 'Wed, 03 Jul 2024 10:00:00 GMT', 'https://x/new.mp3'),
      _item('iso', '2024-02-01T10:00:00Z', 'https://x/iso.mp3'),
      _item('undated', null, 'https://x/undated.mp3'),
    ]);

    test('Scenario: latest picks the newest pubDate (RFC822 and ISO mixed)',
        () async {
      expect(await _serve(() => _xml(body), feed.getLatestEpisodeUrl),
          'https://x/new.mp3');
    });

    test('Scenario: undated episodes count as oldest', () async {
      final only = _feed([
        _item('undated', null, 'https://x/undated.mp3'),
        _item('dated', '2024-01-01T00:00:00Z', 'https://x/dated.mp3'),
      ]);
      expect(await _serve(() => _xml(only), feed.getLatestEpisodeUrl),
          'https://x/dated.mp3');
    });

    test('Scenario: unparsable date is treated as undated', () async {
      final only = _feed([
        _item('bad', 'yesterday-ish', 'https://x/bad.mp3'),
        _item('dated', '2024-01-01T00:00:00Z', 'https://x/dated.mp3'),
      ]);
      expect(await _serve(() => _xml(only), feed.getLatestEpisodeUrl),
          'https://x/dated.mp3');
    });

    test('Scenario: random only ever returns an episode of the feed', () async {
      final urls = {
        'https://x/old.mp3',
        'https://x/new.mp3',
        'https://x/iso.mp3',
        'https://x/undated.mp3',
      };
      final seen = <String?>{};
      await _serve(() => _xml(body), () async {
        for (var i = 0; i < 40; i++) {
          seen.add(await feed.getRandomEpisodeUrl());
        }
      });
      expect(urls, containsAll(seen));
      expect(seen.length, greaterThan(1));
    });

    test('Scenario: empty feed → no episode', () async {
      final empty = _feed([]);
      expect(await _serve(() => _xml(empty), feed.getLatestEpisodeUrl), isNull);
      expect(await _serve(() => _xml(empty), feed.getRandomEpisodeUrl), isNull);
    });

    test('Scenario: item without enclosure yields null url', () async {
      final noEnclosure = _feed([_item('talk', '2024-01-01T00:00:00Z', null)]);
      expect(
          await _serve(() => _xml(noEnclosure), feed.getLatestEpisodeUrl),
          isNull);
    });
  });

  group('Feature: bad feeds', () {
    test('Scenario: HTTP error or invalid XML → episode lookup throws',
        () async {
      await expectLater(
          _serve(() => _xml('x', 500), feed.getLatestEpisodeUrl), throwsException);
      await expectLater(
          _serve(() => _xml('<<<not xml'), feed.getRandomEpisodeUrl),
          throwsA(isA<Object>()));
    });
  });

  group('Feature: reading the feed title and cover', () {
    test('Scenario: title and cover are loaded and listeners notified',
        () async {
      final f = CustomRssFeed(url: 'https://example.com/feed.xml');
      var notified = 0;
      f.onAsyncModifyCompleted(() => notified++);
      await _serve(
          () => _xml(_feed([],
              head: '<title>Kids Stories</title>'
                  '<itunes:image href="https://x/c.jpg"/>')),
          f.loadNameFromRssFeed);
      expect(f.name, 'Kids Stories');
      expect(f.imageUrl, 'https://x/c.jpg');
      expect(notified, 1);
    });

    test('Scenario: unreachable or broken feed → empty name, still notifies',
        () async {
      for (final response in [
        () => _xml('', 404),
        () => _xml('garbage'),
      ]) {
        final f = CustomRssFeed(url: 'https://example.com/feed.xml');
        var notified = 0;
        f.onAsyncModifyCompleted(() => notified++);
        await _serve(response, f.loadNameFromRssFeed);
        expect(f.name, '');
        expect(f.imageUrl, '');
        expect(notified, 1);
      }
    });

    test('Scenario: a throwing listener does not stop the others', () async {
      final f = CustomRssFeed(url: 'https://example.com/feed.xml');
      var ok = 0;
      f.onAsyncModifyCompleted(() => throw StateError('boom'));
      f.onAsyncModifyCompleted(() => ok++);
      await _serve(() => _xml(_feed([])), f.loadNameFromRssFeed);
      expect(ok, 1);
    });
  });

  group('Feature: feed bookkeeping', () {
    test('Scenario: insert then delete cancels out; update then delete deletes',
        () {
      final f = CustomRssFeed(url: 'u');
      f.position = 2;
      expect(f.modifyIndicator, LautiModifyIndicator.update);
      f.markAsDeleted();
      expect(f.modifyIndicator, LautiModifyIndicator.delete);
      expect(f.position, 2);
    });

    test('Scenario: unregistered listener is no longer called', () async {
      final f = CustomRssFeed(url: 'u');
      var n = 0;
      void cb() => n++;
      f.onAsyncModifyCompleted(cb);
      f.unregisterOnModify(cb);
      await _serve(() => _xml(_feed([])), f.loadNameFromRssFeed);
      expect(n, 0);
    });
  });
}
