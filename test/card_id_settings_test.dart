import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/card_id_settings.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/pages/lauti_extras_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';
import 'support/pump_app.dart';

void main() {
  useLautiHarness();
  tearDown(() => CardIdSettings.visible.value = false);

  group('Feature: pseudo card ID', () {
    test('Scenario: the ID has seven base-36 characters', () {
      for (final id in ['', 'card-1', '04:A2:3B:1C:55:80', 'x' * 200]) {
        expect(shortCardId(id), matches(RegExp(r'^[0-9a-z]{7}$')));
      }
    });

    test('Scenario: the same card always gets the same ID', () {
      expect(shortCardId('04:A2:3B:1C:55:80'),
          shortCardId('04:A2:3B:1C:55:80'));
    });

    test('Scenario: different cards get different IDs', () {
      final ids = {for (var i = 0; i < 100; i++) shortCardId('card-$i')};
      expect(ids, hasLength(100));
    });
  });

  group('Feature: "Show card ID" setting', () {
    test('Scenario: it is off by default', () async {
      await CardIdSettings.initialize();
      expect(CardIdSettings.visible.value, isFalse);
    });

    test('Scenario: the choice survives a restart', () async {
      await CardIdSettings.setVisible(true);
      CardIdSettings.visible.value = false; // forget the in-memory state

      await CardIdSettings.initialize();

      expect(CardIdSettings.visible.value, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(CardIdSettings.prefsKey), isTrue);
    });

    testWidgets(
        'Scenario: the toggle sits right above About in Extras and switches it on',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 2000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      late Lauti lauti;
      await tester.runAsync(() async {
        lauti = Lauti();
        await lauti.currentSet.load();
      });
      await pumpLauti(tester, LautiExtrasPage(lauti: lauti));

      final tile = find.byType(CardIdListTile);
      expect(find.text('Show card ID'), findsOneWidget);
      expect(tester.getTopLeft(tile).dy,
          lessThan(tester.getTopLeft(find.byType(AboutLautiListTile)).dy));

      final toggle = find.descendant(of: tile, matching: find.byType(Switch));
      expect(tester.widget<Switch>(toggle).value, isFalse);

      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(CardIdSettings.visible.value, isTrue);
      expect(tester.widget<Switch>(toggle).value, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(CardIdSettings.prefsKey), isTrue);
    });
  });
}
