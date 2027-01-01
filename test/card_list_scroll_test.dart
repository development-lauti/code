import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/l10n/app_localizations.dart';

import 'support/harness.dart';

void main() {
  useLautiHarness();

  Future<(Lauti, LautiSet)> pumpCards(WidgetTester tester) async {
    final lauti = Lauti();
    final set = lauti.currentSet;
    await tester.runAsync(() async {
      await set.load();
      for (var i = 0; i < 20; i++) {
        lauti.testCardAttached('card-$i');
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    });
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: LautiSetWidget(lautiSet: set)),
    ));
    await tester.pumpAndSettle();
    return (lauti, set);
  }

  ScrollPosition position(WidgetTester tester) => tester
      .state<ScrollableState>(find
          .descendant(
              of: find.byType(ListView), matching: find.byType(Scrollable))
          .first)
      .position;

  Future<void> scrollDown(WidgetTester tester) async {
    position(tester).jumpTo(position(tester).maxScrollExtent);
    await tester.pumpAndSettle();
    expect(position(tester).pixels, greaterThan(0));
  }

  /// Attaching saves to the database, which needs real time: under the fake
  /// clock its timer could still be pending when the test ends.
  Future<void> attach(WidgetTester tester, Lauti lauti, String cardId) =>
      tester.runAsync(() async {
        lauti.testCardAttached(cardId);
        await settleDb();
      });

  testWidgets('attaching a known card scrolls the list to the top',
      (tester) async {
    final (lauti, set) = await pumpCards(tester);
    await scrollDown(tester);

    await attach(tester, lauti, 'card-0');
    await tester.pumpAndSettle();

    expect(position(tester).pixels, 0);
    expect(set.cards.first.cardId, 'card-0');
  });

  testWidgets('attaching a new card scrolls the list to the top',
      (tester) async {
    final (lauti, set) = await pumpCards(tester);
    await scrollDown(tester);

    await attach(tester, lauti, 'brand-new');
    await tester.pumpAndSettle();

    expect(position(tester).pixels, 0);
    expect(set.cards.first.cardId, 'brand-new');
  });

  testWidgets('Kids Mode attach does not scroll the card list', (tester) async {
    final (lauti, _) = await pumpCards(tester);
    await scrollDown(tester);
    final before = position(tester).pixels;

    lauti.setMode(LautiMode.kid);
    await attach(tester, lauti, 'card-0');
    await tester.pumpAndSettle();

    expect(position(tester).pixels, before);
  });
}
