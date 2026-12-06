import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:lauti/storage/lauti_repository.dart';

void main() {
  setUp(() async {
    await LautiDb.initForTest();
  });

  // sqflite reuses the ':memory:' handle, so close it between tests to make
  // each one start from an empty lauti_feeds table.
  tearDown(() async {
    await (await LautiDb.instance.database).close();
  });

  Future<void> save(String url, String name, DateTime addedAt) =>
      LautiRepository.instance
          .saveFeed(FeedRecord(url: url, name: name, addedAt: addedAt));

  test('a fresh DB has no feeds (there is no curated list anymore)', () async {
    expect(await LautiRepository.instance.loadAllFeeds(), isEmpty);
  });

  group('searchFeeds', () {
    test('empty / whitespace query returns nothing', () async {
      expect(await LautiRepository.instance.searchFeeds(''), isEmpty);
      expect(await LautiRepository.instance.searchFeeds('   '), isEmpty);
    });

    test('finds feeds by name and by URL fragment, newest first', () async {
      await save('https://example.com/old.xml', 'Cuentos viejos',
          DateTime(2025));
      await save('https://wbur.org/circle', 'Circle Round', DateTime(2026));
      await save('https://example.com/new.xml', 'Cuentos nuevos',
          DateTime(2026, 6));

      final byName = await LautiRepository.instance.searchFeeds('cuentos');
      expect(byName.map((f) => f.name), ['Cuentos nuevos', 'Cuentos viejos']);

      final byUrl = await LautiRepository.instance.searchFeeds('wbur.org');
      expect(byUrl.map((f) => f.name), ['Circle Round']);
    });

    test('respects the limit', () async {
      for (var i = 0; i < 5; i++) {
        await save('https://example.com/$i.xml', 'Feed $i', DateTime(2026));
      }
      final results = await LautiRepository.instance.searchFeeds('e', limit: 3);
      expect(results.length, lessThanOrEqualTo(3));
    });

    test('a feed takes its cover from a podcast item with the same URL',
        () async {
      await save('https://example.com/a.xml', 'Feed A', DateTime(2026));
      await save('https://example.com/b.xml', 'Feed B', DateTime(2025));
      final db = await LautiDb.instance.database;
      for (final (id, cover) in [(1, ''), (2, 'https://img.example/a.jpg')]) {
        await db.insert('lauti_media', {
          'media_id': id,
          'playlist_id': 1,
          'position': id,
          'type': 'rss',
          'url': 'https://example.com/a.xml',
          'cover_art_id': cover,
        });
      }

      final hits = await LautiRepository.instance.searchFeeds('feed');
      expect({for (final f in hits) f.name: f.imageUrl},
          {'Feed A': 'https://img.example/a.jpg', 'Feed B': ''});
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

    test('deleteFeed drops a dead feed from suggestions', () async {
      const url = 'https://www.kakadu.de/kakadu-104.xml';
      await save(url, 'Kakadu', DateTime(2026));
      await LautiRepository.instance.deleteFeed(url);
      final hits = await LautiRepository.instance.searchFeeds('kakadu');
      expect(hits, isEmpty);

      // deleting something that isn't there is a no-op
      await LautiRepository.instance.deleteFeed('https://nope.example/x.xml');
    });

    test('re-saving a feed keeps its original added_at', () async {
      const url = 'https://example.com/a.xml';
      await save(url, 'A', DateTime(2025));
      await save('https://example.com/b.xml', 'B', DateTime(2026));
      await save(url, 'A renamed', DateTime(2027));

      final all = await LautiRepository.instance.loadAllFeeds();
      expect(all.map((f) => f.name), ['B', 'A renamed']);
      expect(all.last.addedAt, DateTime(2025));
    });
  });
}
