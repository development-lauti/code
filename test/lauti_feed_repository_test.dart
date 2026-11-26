import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/storage/default_feeds.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:lauti/storage/lauti_repository.dart';

void main() {
  setUp(() async {
    await LautiDb.initForTest();
  });

  // sqflite reuses the ':memory:' handle, so close it between tests to make
  // each one start from a freshly-seeded lauti_feeds table.
  tearDown(() async {
    await (await LautiDb.instance.database).close();
  });

  group('default feed seeding', () {
    test('curated feeds are present after a fresh DB is created', () async {
      final all = await LautiRepository.instance.loadAllFeeds();
      expect(all.length, kDefaultPodcastFeeds.length);
      expect(all.every((f) => f.isSeed), isTrue);
    });

    test('search finds a seed by name and by URL fragment', () async {
      final byName = await LautiRepository.instance.searchFeeds('kakadu');
      expect(byName.map((f) => f.name), contains('Kakadu – Der Kinderpodcast'));

      final byUrl = await LautiRepository.instance.searchFeeds('wbur.org');
      expect(byUrl.map((f) => f.name), contains('Circle Round'));
    });

    test('every supported locale ships at least eight feeds', () {
      for (final lang in ['de', 'en', 'es', 'fr']) {
        final count =
            kDefaultPodcastFeeds.where((f) => f.language == lang).length;
        expect(count, greaterThanOrEqualTo(8), reason: 'locale $lang');
      }
    });
  });

  group('searchFeeds', () {
    test('empty / whitespace query returns nothing', () async {
      expect(await LautiRepository.instance.searchFeeds(''), isEmpty);
      expect(await LautiRepository.instance.searchFeeds('   '), isEmpty);
    });

    test('user-added feeds sort ahead of seeds', () async {
      await LautiRepository.instance.saveFeed(FeedRecord(
        url: 'https://example.com/cuentos.xml',
        name: 'Cuentos de prueba',
        language: 'es',
        addedAt: DateTime.now(),
      ));
      final results = await LautiRepository.instance.searchFeeds('cuentos');
      expect(results.first.name, 'Cuentos de prueba');
      expect(results.first.isSeed, isFalse);
      expect(results.length, greaterThan(1)); // also matched some seeds
    });

    test('respects the limit', () async {
      final results = await LautiRepository.instance.searchFeeds('e', limit: 3);
      expect(results.length, lessThanOrEqualTo(3));
    });

    test('LIKE wildcards in the query are treated literally', () async {
      expect(await LautiRepository.instance.searchFeeds('%'), isEmpty);
    });
  });

  group('saveFeed', () {
    test('re-saving the same URL updates the name without adding a row',
        () async {
      final url = 'https://example.com/feed.xml';
      await LautiRepository.instance.saveFeed(
          FeedRecord(url: url, name: 'First name', addedAt: DateTime.now()));
      await LautiRepository.instance.saveFeed(
          FeedRecord(url: url, name: 'Renamed feed', addedAt: DateTime.now()));

      final matches = await LautiRepository.instance.searchFeeds('example.com');
      final row = matches.where((f) => f.url == url).toList();
      expect(row.length, 1);
      expect(row.single.name, 'Renamed feed');
    });

    test('deleteFeed drops a dead feed from suggestions, seeds included',
        () async {
      const seedUrl = 'https://www.kakadu.de/kakadu-104.xml';
      await LautiRepository.instance.deleteFeed(seedUrl);
      final hits = await LautiRepository.instance.searchFeeds('kakadu');
      expect(hits.where((f) => f.url == seedUrl), isEmpty);

      // deleting something that isn't there is a no-op
      await LautiRepository.instance.deleteFeed('https://nope.example/x.xml');
    });

    test('re-saving a seed URL keeps its is_seed flag', () async {
      const seedUrl = 'https://www.kakadu.de/kakadu-104.xml';
      await LautiRepository.instance.saveFeed(FeedRecord(
        url: seedUrl,
        name: 'Kakadu (renamed by user)',
        addedAt: DateTime.now(),
      ));
      final match = (await LautiRepository.instance.searchFeeds('kakadu'))
          .firstWhere((f) => f.url == seedUrl);
      expect(match.isSeed, isTrue);
      expect(match.name, 'Kakadu (renamed by user)');
    });
  });
}
