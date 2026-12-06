import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_rss_sheet.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/podcast_search/podcast_index_client.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:lauti/storage/lauti_repository.dart';

/// Points the sheet at a fake Podcast Index answering every query with
/// [feeds] (or [status]), and records the queries sent.
List<String> _fakeDirectory(List<Map<String, Object?>> feeds,
    {int status = 200}) {
  final queries = <String>[];
  PodcastIndexClient.instance = PodcastIndexClient(
    key: 'k',
    secret: 's',
    client: MockClient((req) async {
      queries.add(req.url.queryParameters['q']!);
      return http.Response(jsonEncode({'feeds': feeds}), status);
    }),
  );
  return queries;
}

/// Types [text] into the title field and lets the local and online searches
/// run.
Future<void> _typeTitle(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).first, text);
  await tester.pump(const Duration(milliseconds: 700)); // both debounces
  // Let the real sqflite I/O behind searchFeeds() actually run.
  await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)));
  await tester.pumpAndSettle();
}

Widget _host(void Function(RssSheetResult?) onDone) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () async {
              final r = await showRssSheet(context);
              onDone(r);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() async {
    await LautiDb.initForTest();
    _fakeDirectory([]);
  });

  tearDown(() async {
    PodcastIndexClient.instance = null;
    await (await LautiDb.instance.database).close();
  });

  testWidgets('renders without layout errors and returns a hand-typed URL',
      (tester) async {
    RssSheetResult? result;
    await tester.pumpWidget(_host((r) => result = r));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(LautiRssSheet), findsOneWidget);
    expect(find.byIcon(Icons.new_releases), findsOneWidget);
    expect(find.byIcon(Icons.casino), findsOneWidget);

    await tester.enterText(
        find.byType(TextField).last, 'https://example.com/my-feed.xml');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.url, 'https://example.com/my-feed.xml');
    expect(result!.option, LautiRssOption.latest);
  });

  testWidgets('typing a known title shows a suggestion that fills both fields',
      (tester) async {
    await tester.runAsync(() => LautiRepository.instance.saveFeed(FeedRecord(
          url: 'https://www.kakadu.de/kakadu-104.xml',
          name: 'Kakadu – Der Kinderpodcast',
          addedAt: DateTime.now(),
        )));
    RssSheetResult? result;
    await tester.pumpWidget(_host((r) => result = r));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await _typeTitle(tester, 'kakadu');

    expect(find.text('Kakadu – Der Kinderpodcast'), findsOneWidget);
    await tester.tap(find.text('Kakadu – Der Kinderpodcast'));
    await tester.pumpAndSettle();

    expect(find.text('https://www.kakadu.de/kakadu-104.xml'), findsOneWidget);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(result!.url, 'https://www.kakadu.de/kakadu-104.xml');
    expect(result!.title, 'Kakadu – Der Kinderpodcast');
  });

  group('Feature: online search on Podcast Index', () {
    testWidgets(
        'Scenario: online results follow the remembered feeds, '
        'without duplicates, and a tap fills both fields', (tester) async {
      await tester.runAsync(() => LautiRepository.instance.saveFeed(FeedRecord(
            url: 'https://example.com/mine.xml',
            name: 'Moon Tales (mine)',
            addedAt: DateTime.now(),
          )));
      final queries = _fakeDirectory([
        {'title': 'Moon Tales', 'url': 'https://example.com/mine.xml'},
        {
          'title': 'Moon Stories',
          'url': 'https://example.com/stories.xml',
          'author': 'Luna Radio',
        },
      ]);
      RssSheetResult? result;
      await tester.pumpWidget(_host((r) => result = r));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await _typeTitle(tester, 'moon');

      expect(queries, ['moon']);
      expect(find.text('Moon Tales (mine)'), findsOneWidget);
      expect(find.text('Added before'), findsOneWidget);
      expect(find.text('Found online'), findsOneWidget);
      // Remembered feeds show no raw URL.
      expect(find.text('https://example.com/mine.xml'), findsNothing);
      // The remembered URL isn't offered a second time.
      expect(find.text('Moon Tales'), findsNothing);
      expect(find.text('Luna Radio'), findsOneWidget);
      expect(
          tester.getTopLeft(find.text('Moon Tales (mine)')).dy,
          lessThan(tester.getTopLeft(find.text('Moon Stories')).dy));

      await tester.tap(find.text('Moon Stories'));
      await tester.pumpAndSettle();
      expect(find.text('Found online'), findsNothing);

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(result!.url, 'https://example.com/stories.xml');
      expect(result!.title, 'Moon Stories');
    });

    testWidgets('Scenario: fewer than three letters are not searched online',
        (tester) async {
      final queries = _fakeDirectory([
        {'title': 'Mo', 'url': 'https://example.com/mo.xml'},
      ]);
      await tester.pumpWidget(_host((_) {}));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await _typeTitle(tester, 'mo');

      expect(queries, isEmpty);
      expect(find.text('Found online'), findsNothing);
      // Nothing was added before, so no header for it either.
      expect(find.text('Added before'), findsNothing);
    });

    testWidgets('Scenario: typing on sends one query for the final text',
        (tester) async {
      final queries = _fakeDirectory([]);
      await tester.pumpWidget(_host((_) {}));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'moo');
      await tester.pump(const Duration(milliseconds: 300));
      await _typeTitle(tester, 'moon tales');

      expect(queries, ['moon tales']);
    });

    testWidgets('Scenario: a failed search says so; local results stay',
        (tester) async {
      await tester.runAsync(() => LautiRepository.instance.saveFeed(FeedRecord(
            url: 'https://example.com/mine.xml',
            name: 'Moon Tales (mine)',
            addedAt: DateTime.now(),
          )));
      _fakeDirectory([], status: 503);
      await tester.pumpWidget(_host((_) {}));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await _typeTitle(tester, 'moon');

      expect(find.text('Moon Tales (mine)'), findsOneWidget);
      expect(find.text('Online search not available'), findsOneWidget);
    });

    testWidgets('Scenario: without an API key the online part stays hidden',
        (tester) async {
      PodcastIndexClient.instance = PodcastIndexClient(
          key: '',
          secret: '',
          client: MockClient((_) async => fail('no request expected')));
      await tester.pumpWidget(_host((_) {}));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await _typeTitle(tester, 'moon');

      expect(find.text('Found online'), findsNothing);
      expect(find.text('Online search not available'), findsNothing);
    });
  });

  testWidgets('Add with an empty URL closes with no result', (tester) async {
    RssSheetResult? result;
    var called = false;
    await tester.pumpWidget(_host((r) {
      result = r;
      called = true;
    }));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(called, isTrue);
    expect(result, isNull);
  });

  testWidgets('URL field is multi-line (max 5) and whitespace is stripped',
      (tester) async {
    RssSheetResult? result;
    await tester.pumpWidget(_host((r) => result = r));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final urlField = tester.widget<TextField>(find.byType(TextField).last);
    expect(urlField.maxLines, 5);
    expect(urlField.keyboardType, TextInputType.multiline);

    await tester.enterText(
        find.byType(TextField).last, 'https://example.com/\nmy-feed.xml ');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(result!.url, 'https://example.com/my-feed.xml');
  });
}
