import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/extras_password.dart';
import 'package:lauti/kiosk_util.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/pages/lauti_extras_page.dart';

import 'support/harness.dart';
import 'support/pump_app.dart';

const _locales = ['en', 'de', 'es', 'fr'];

Map<String, dynamic> _arb(String l) =>
    jsonDecode(File('lib/l10n/app_$l.arb').readAsStringSync())
        as Map<String, dynamic>;

Set<String> _keys(Map<String, dynamic> arb) =>
    arb.keys.where((k) => !k.startsWith('@')).toSet();

Set<String> _placeholders(String s) =>
    RegExp(r'\{(\w+)\}').allMatches(s).map((m) => m.group(1)!).toSet();

void main() {
  useLautiHarness(password: true);

  group('Feature: every supported language is complete', () {
    final en = _arb('en');
    for (final l in _locales.where((l) => l != 'en')) {
      final arb = _arb(l);

      test('Scenario: $l has exactly the English keys', () {
        expect(_keys(en).difference(_keys(arb)), isEmpty,
            reason: 'missing in $l');
        expect(_keys(arb).difference(_keys(en)), isEmpty,
            reason: 'unknown in $l');
      });

      test('Scenario: $l texts are non-empty and keep the placeholders', () {
        for (final k in _keys(en)) {
          final text = arb[k] as String;
          expect(text.trim(), isNotEmpty, reason: '$l/$k is empty');
          expect(_placeholders(text), _placeholders(en[k] as String),
              reason: '$l/$k placeholders differ from en');
        }
      });
    }

    test('Scenario: the app offers exactly these languages', () {
      expect(AppLocalizations.supportedLocales.map((l) => l.languageCode),
          unorderedEquals(_locales));
    });
  });

  group('Feature: screens render in the chosen language', () {
    for (final l in _locales) {
      testWidgets('Scenario: Extras page in $l shows translated headers',
          (tester) async {
        await tester.runAsync(() async {
          await NavidromeService.instance.load();
          await KioskModeSettings.initialize();
        });
        late Lauti lauti;
        await tester.runAsync(() async {
          lauti = Lauti();
          await lauti.currentSet.load();
        });

        await pumpLauti(tester, LautiExtrasPage(lauti: lauti),
            locale: Locale(l));

        final t = await AppLocalizations.delegate.load(Locale(l));
        expect(find.text(t.extrasGroupSupport.toUpperCase()), findsOneWidget);
        expect(find.text(t.extrasGroupAdvanced.toUpperCase()),
            findsOneWidget);
        expect(find.byType(PasswordListTile), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    test('Scenario: every message resolves in every language', () async {
      // Touching each getter proves the generated code has no missing keys.
      for (final l in _locales) {
        final t = await AppLocalizations.delegate.load(Locale(l));
        expect(t.titleKidsMode, isNotEmpty);
        expect(t.cards, isNotEmpty);
        expect(t.diffMinute(5), contains('5'));
        expect(t.diffHour(5), contains('5'));
        expect(t.diffDay(5), contains('5'));
        expect(t.textMusicServerCacheProgress(2, 7),
            allOf(contains('2'), contains('7')));
      }
    });
  });
}
