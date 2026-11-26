import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_rss_sheet.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/storage/lauti_db.dart';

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
  });

  testWidgets('renders without layout errors and returns a hand-typed URL',
      (tester) async {
    RssSheetResult? result;
    await tester.pumpWidget(_host((r) => result = r));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(LautiRssSheet), findsOneWidget);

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
    RssSheetResult? result;
    await tester.pumpWidget(_host((r) => result = r));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'kakadu');
    await tester.pump(const Duration(milliseconds: 300)); // fire the debounce
    // Let the real sqflite I/O behind searchFeeds() actually run.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();

    expect(find.text('Kakadu – Der Kinderpodcast'), findsOneWidget);
    await tester.tap(find.text('Kakadu – Der Kinderpodcast'));
    await tester.pumpAndSettle();

    expect(find.text('https://www.kakadu.de/kakadu-104.xml'), findsOneWidget);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(result!.url, 'https://www.kakadu.de/kakadu-104.xml');
    expect(result!.title, 'Kakadu – Der Kinderpodcast');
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
