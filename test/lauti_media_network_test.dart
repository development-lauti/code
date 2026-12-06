import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/navidrome/navidrome_service.dart';

import 'support/builders.dart';
import 'support/harness.dart';

void main() {
  useLautiHarness();

  group('Feature: backfilling info of older music-server items', () {
    setUp(() async {
      await NavidromeService.instance.load();
      await NavidromeService.instance.save('https://m.example.com', 'u', 'p');
    });

    Future<T> serve<T>(String body, Future<T> Function() f, {int status = 200}) =>
        http.runWithClient(
            f, () => MockClient((r) async => http.Response(body, status)));

    const song = '{"subsonic-response":{"status":"ok","song":'
        '{"duration":180,"albumId":"al1","coverArt":"al-1"}}}';

    test('Scenario: item without duration/album gets them once', () async {
      final media = aSubsonicMedia(aCard().playlist, songId: 's1');
      expect(media.durationInSeconds, 0);
      var calls = 0;
      await http.runWithClient(() async {
        await media.refreshSubsonicInfoIfMissing();
        await media.refreshSubsonicInfoIfMissing();
      }, () => MockClient((r) async {
            calls++;
            return http.Response(song, 200);
          }));
      expect(media.durationInSeconds, 180);
      expect(media.albumId, 'al1');
      expect(media.coverArtId, 'al-1');
      expect(calls, 1);
    });

    test('Scenario: complete item is left alone', () async {
      final media = aCard().playlist.createMedia()
        ..setSubsonicSong(
            songId: 's1',
            title: 'T',
            artist: 'A',
            durationInSeconds: 90,
            albumId: 'x',
            coverArtId: 'c');
      var calls = 0;
      await http.runWithClient(media.refreshSubsonicInfoIfMissing,
          () => MockClient((r) async {
                calls++;
                return http.Response(song, 200);
              }));
      expect(calls, 0);
      expect(media.durationInSeconds, 90);
      expect(media.albumId, 'x');
    });

    test('Scenario: server offline → item unchanged', () async {
      final media = aSubsonicMedia(aCard().playlist, songId: 's1');
      await serve('', media.refreshSubsonicInfoIfMissing, status: 500);
      expect(media.durationInSeconds, 0);
      expect(media.albumId, '');
    });

    test('Scenario: item with album but no cover gets the cover', () async {
      final media = aCard().playlist.createMedia()
        ..setSubsonicSong(
            songId: 's1',
            title: 'T',
            artist: 'A',
            durationInSeconds: 90,
            albumId: 'x');
      await serve(song, media.refreshSubsonicInfoIfMissing);
      expect(media.albumId, 'x');
      expect(media.coverArtId, 'al-1');
    });

    test('Scenario: failed fetch is retried on the next call', () async {
      final media = aSubsonicMedia(aCard().playlist, songId: 's1');
      await serve('', media.refreshSubsonicInfoIfMissing, status: 500);
      await serve(song, media.refreshSubsonicInfoIfMissing);
      expect(media.coverArtId, 'al-1');
    });
  });

  group('Feature: backfilling podcast covers', () {
    const feed = '<rss xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">'
        '<channel><title>T</title><itunes:image href="https://x/c.jpg"/>'
        '</channel></rss>';

    test('Scenario: rss item without cover learns it from the feed', () async {
      final media = anRssMedia(aCard().playlist, coverArtId: '');
      await http.runWithClient(media.refreshRssInfoIfMissing,
          () => MockClient((r) async => http.Response(feed, 200)));
      expect(media.coverArtId, 'https://x/c.jpg');
    });

    test('Scenario: feed without image leaves cover empty', () async {
      final media = anRssMedia(aCard().playlist, coverArtId: '');
      await http.runWithClient(media.refreshRssInfoIfMissing,
          () => MockClient((r) async =>
              http.Response('<rss><channel><title>T</title></channel></rss>', 200)));
      expect(media.coverArtId, '');
    });

    test('Scenario: item that already has a cover does no request', () async {
      final media = anRssMedia(aCard().playlist);
      var calls = 0;
      await http.runWithClient(media.refreshRssInfoIfMissing,
          () => MockClient((r) async {
                calls++;
                return http.Response(feed, 200);
              }));
      expect(calls, 0);
    });

    test('Scenario: getNextRssEpisode returns the episode with its title',
        () async {
      const body = '<rss><channel>'
          '<item><title>Old</title><pubDate>2024-01-01T00:00:00Z</pubDate><enclosure url="https://x/1.mp3"/></item>'
          '<item><title>New</title><pubDate>2024-06-01T00:00:00Z</pubDate><enclosure url="https://x/2.mp3"/></item>'
          '</channel></rss>';
      final media = anRssMedia(aCard().playlist);
      media.rssOption = LautiRssOption.latest;
      final episode = await http.runWithClient(media.getNextRssEpisode,
          () => MockClient((r) async => http.Response(body, 200)));
      expect(episode?.title, 'New');
      expect(episode?.enclosureUrl, 'https://x/2.mp3');
    });

    test('Scenario: getNextRssUrl follows the item\'s latest/random option',
        () async {
      const body = '<rss><channel>'
          '<item><pubDate>2024-01-01T00:00:00Z</pubDate><enclosure url="https://x/1.mp3"/></item>'
          '<item><pubDate>2024-06-01T00:00:00Z</pubDate><enclosure url="https://x/2.mp3"/></item>'
          '</channel></rss>';
      final media = anRssMedia(aCard().playlist);
      media.rssOption = LautiRssOption.latest;
      expect(
          await http.runWithClient(media.getNextRssUrl,
              () => MockClient((r) async => http.Response(body, 200))),
          'https://x/2.mp3');
      media.rssOption = LautiRssOption.random;
      expect(
          await http.runWithClient(media.getNextRssUrl,
              () => MockClient((r) async => http.Response(body, 200))),
          anyOf('https://x/1.mp3', 'https://x/2.mp3'));
    });
  });
}
