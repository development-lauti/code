import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lauti/navidrome/navidrome_search_sheet.dart';
import 'package:lauti/navidrome/navidrome_service.dart';

import 'support/harness.dart';
import 'support/pump_app.dart';

http.Response _songs(List<Map<String, Object>> songs) => http.Response(
    jsonEncode({
      'subsonic-response': {
        'status': 'ok',
        'searchResult3': {'song': songs}
      }
    }),
    200,
    headers: {'content-type': 'application/json'});

void main() {
  useLautiHarness();

  late List<String> queries;
  late http.Response Function(String query) answer;

  setUp(() {
    queries = [];
    answer = (_) => _songs([]);
  });

  /// Opens the dialog from a button and runs [body] with a mocked server.
  /// Everything (including the tap that opens it) runs inside the mocked
  /// client's zone, because the search continues in that zone.
  Future<NavidromeSong?> withDialog(
      WidgetTester tester, Future<void> Function() body) async {
    NavidromeSong? picked;
    await tester.runAsync(() async {
      await NavidromeService.instance.load();
      await NavidromeService.instance
          .save('https://music.example.com', 'alice', 'secret');
    });
    await http.runWithClient(() async {
      await pumpLauti(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await showNavidromeSearchSheet(context);
            },
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await body();
    },
        () => MockClient((r) async {
              final q = r.url.queryParameters['query']!;
              queries.add(q);
              return answer(q);
            }));
    return picked;
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(const Duration(milliseconds: 450)); // debounce
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  group('Feature: searching songs on the music server', () {
    testWidgets('Scenario: before typing, only the hint is shown',
        (tester) async {
      await withDialog(tester, () async {
        expect(find.text('Search songs…'), findsWidgets);
        expect(find.byType(ListTile), findsNothing);
        expect(queries, isEmpty);
      });
    });

    testWidgets('Scenario: typing lists matching songs', (tester) async {
      answer = (_) => _songs([
            {'id': 's1', 'title': 'Lullaby', 'artist': 'Mum', 'album': 'Night'},
            {'id': 's2', 'title': 'Morning', 'artist': 'Dad', 'album': 'Day'},
          ]);

      await withDialog(tester, () async {
        await type(tester, 'lul');

        expect(queries, ['lul']);
        expect(find.text('Lullaby'), findsOneWidget);
        expect(find.text('Mum · Night'), findsOneWidget);
        expect(find.text('Morning'), findsOneWidget);
      });
    });

    testWidgets('Scenario: no hits says so', (tester) async {
      await withDialog(tester, () async {
        await type(tester, 'zzz');

        expect(find.text('No songs found'), findsOneWidget);
      });
    });

    testWidgets(
        'Scenario: clearing the field empties the list without a search',
        (tester) async {
      answer = (_) => _songs([
            {'id': 's1', 'title': 'Lullaby', 'artist': 'Mum', 'album': 'Night'},
          ]);

      await withDialog(tester, () async {
        await type(tester, 'lul');
        expect(find.text('Lullaby'), findsOneWidget);

        await tester.enterText(find.byType(TextField), '   ');
        await tester.pumpAndSettle();

        expect(find.text('Lullaby'), findsNothing);
        expect(queries, ['lul']);
      });
    });

    testWidgets('Scenario: typing quickly only searches once', (tester) async {
      await withDialog(tester, () async {
        await tester.enterText(find.byType(TextField), 'l');
        await tester.pump(const Duration(milliseconds: 100));
        await tester.enterText(find.byType(TextField), 'lu');
        await tester.pump(const Duration(milliseconds: 100));
        await tester.enterText(find.byType(TextField), 'lul');
        await type(tester, 'lull');

        expect(queries, ['lull']);
      });
    });

    testWidgets('Scenario: tapping a song returns it', (tester) async {
      answer = (_) => _songs([
            {'id': 's1', 'title': 'Lullaby', 'artist': 'Mum', 'album': 'Night'},
          ]);

      final picked = await withDialog(tester, () async {
        await type(tester, 'lul');
        await tester.tap(find.text('Lullaby'));
        await tester.pumpAndSettle();
      });

      expect(picked?.id, 's1');
      expect(find.byType(NavidromeSearchSheet), findsNothing);
    });

    testWidgets('Scenario: Cancel returns nothing', (tester) async {
      final picked = await withDialog(tester, () async {
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      });

      expect(picked, isNull);
      expect(find.byType(NavidromeSearchSheet), findsNothing);
    });
  });
}
