import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/extras_password.dart';
import 'package:lauti/l10n/app_localizations.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';
import 'support/pump_app.dart';

void main() {
  useLautiHarness(password: true);

  Finder button(int i) => find.byKey(ValueKey('password_button_$i'));
  String labelOf(WidgetTester tester, int i) => tester
      .widget<Text>(find.descendant(of: button(i), matching: find.byType(Text)))
      .data!;

  Future<void> tapAll(WidgetTester tester, List<int> buttons) async {
    for (final b in buttons) {
      await tester.tap(button(b));
      await tester.pump();
    }
  }

  AppLocalizations l10n(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(PasswordSettingsBody)))!;

  group('Feature: choosing the Kids Mode code', () {
    testWidgets(
        'Scenario: the default code is shown as 1-2-3-4 from left to right',
        (tester) async {
      final lauti = Lauti();
      await pumpLauti(tester, PasswordSettingsBody(lauti: lauti));

      expect([for (var i = 0; i < 4; i++) labelOf(tester, i)],
          ['1', '2', '3', '4']);
      expect(find.text(l10n(tester).buttonTextEdit), findsOneWidget);
    });

    testWidgets(
        'Scenario: editing clears the numbers, and each press numbers a button',
        (tester) async {
      final lauti = Lauti();
      await pumpLauti(tester, PasswordSettingsBody(lauti: lauti));

      await tester.tap(find.text(l10n(tester).buttonTextEdit));
      await tester.pumpAndSettle();
      expect(
          [for (var i = 0; i < 4; i++) labelOf(tester, i)], ['', '', '', '']);
      expect(find.text(l10n(tester).buttonTextCancel), findsOneWidget);

      await tapAll(tester, [2, 0]);
      expect(labelOf(tester, 2), '1');
      expect(labelOf(tester, 0), '2');
      expect(labelOf(tester, 1), '');
    });

    testWidgets('Scenario: a button can only be used once in a code',
        (tester) async {
      final lauti = Lauti();
      await pumpLauti(tester, PasswordSettingsBody(lauti: lauti));
      await tester.tap(find.text(l10n(tester).buttonTextEdit));
      await tester.pumpAndSettle();

      await tapAll(tester, [1, 1, 1, 0]);

      expect(labelOf(tester, 1), '1');
      expect(labelOf(tester, 0), '2');
      expect(lauti.passwordService.mode, PasswordMode.edit,
          reason: 'only two distinct buttons so far, nothing saved');
      expect(lauti.passwordService.isPasswordUserDefined, isFalse);
    });

    testWidgets('Scenario: pressing the fourth distinct button saves the code',
        (tester) async {
      final lauti = Lauti();
      await pumpLauti(tester, PasswordSettingsBody(lauti: lauti));
      await tester.tap(find.text(l10n(tester).buttonTextEdit));
      await tester.pumpAndSettle();

      await tapAll(tester, [3, 1, 0, 2]);
      await tester.pumpAndSettle();

      expect(lauti.passwordService.password, [3, 1, 0, 2]);
      expect(lauti.passwordService.isPasswordUserDefined, isTrue);
      expect(lauti.passwordService.mode, PasswordMode.display);
      expect(find.text(l10n(tester).buttonTextEdit), findsOneWidget);
      expect([for (var i = 0; i < 4; i++) labelOf(tester, i)],
          ['3', '2', '4', '1']);
    });

    testWidgets('Scenario: cancelling an edit keeps the previous code',
        (tester) async {
      final lauti = Lauti();
      await pumpLauti(tester, PasswordSettingsBody(lauti: lauti));
      await tester.tap(find.text(l10n(tester).buttonTextEdit));
      await tester.pumpAndSettle();
      await tapAll(tester, [3, 2]);

      await tester.tap(find.text(l10n(tester).buttonTextCancel));
      await tester.pumpAndSettle();

      expect(lauti.passwordService.password, [0, 1, 2, 3]);
      expect(lauti.passwordService.isPasswordUserDefined, isFalse);
      expect(find.text(l10n(tester).buttonTextEdit), findsOneWidget);
    });

    testWidgets('Scenario: leaving the page mid-edit rolls the edit back',
        (tester) async {
      final lauti = Lauti();
      await pumpLauti(tester, PasswordSettingsBody(lauti: lauti));
      await tester.tap(find.text(l10n(tester).buttonTextEdit));
      await tester.pumpAndSettle();
      await tapAll(tester, [3]);

      await tester.pumpWidget(const SizedBox());

      expect(lauti.passwordService.mode, PasswordMode.display);
      expect(lauti.passwordService.password, [0, 1, 2, 3]);
    });

    testWidgets(
        'Scenario: typing a code after leaving the page does not touch the old page',
        (tester) async {
      final lauti = Lauti();
      await pumpLauti(tester, PasswordSettingsBody(lauti: lauti));
      await tester.pumpWidget(const SizedBox());

      lauti.passwordService.edit();
      lauti.passwordService.addToPassword(1); // would throw on a defunct State

      expect(tester.takeException(), isNull);
    });

    testWidgets('Scenario: a note says that the default code is in effect',
        (tester) async {
      final note = find.byKey(const ValueKey('passwordDefaultNote'));
      final lauti = Lauti();
      await pumpLauti(tester, PasswordSettingsBody(lauti: lauti));
      expect(note, findsOneWidget);
      final buttons = tester.getRect(button(0));

      await tester.tap(find.text(l10n(tester).buttonTextEdit));
      await tester.pumpAndSettle();
      expect(note, findsNothing);
      expect(tester.getRect(button(0)).center.dy, buttons.center.dy,
          reason: 'the buttons stay in place');

      await tester.tap(find.text(l10n(tester).buttonTextCancel));
      await tester.pumpAndSettle();
      expect(note, findsOneWidget);

      await tester.tap(find.text(l10n(tester).buttonTextEdit));
      await tester.pumpAndSettle();
      await tapAll(tester, [3, 1, 0, 2]);
      await tester.pumpAndSettle();
      expect(note, findsNothing);
    });

    testWidgets('Scenario: a saved code survives an app restart',
        (tester) async {
      final lauti = Lauti();
      await pumpLauti(tester, PasswordSettingsBody(lauti: lauti));
      await tester.tap(find.text(l10n(tester).buttonTextEdit));
      await tester.pumpAndSettle();
      await tapAll(tester, [1, 3, 2, 0]);
      await tester.pumpAndSettle();

      await tester.runAsync(PasswordService.initialize);

      final reloaded = Lauti();
      expect(reloaded.passwordService.password, [1, 3, 2, 0]);
      expect(reloaded.passwordService.isPasswordUserDefined, isTrue);
    });
  });

  group('Feature: password entry on the Extras page', () {
    testWidgets('Scenario: the list tile says whether a code is configured',
        (tester) async {
      final lauti = Lauti();
      await pumpLauti(tester, PasswordListTile(lauti: lauti));
      final l10n =
          AppLocalizations.of(tester.element(find.byType(PasswordListTile)))!;
      expect(find.text(' ${l10n.textPasswordNotConfigured}'), findsOneWidget);

      SharedPreferences.setMockInitialValues({
        'password': ['0', '1', '2', '3'],
      });
      await tester.runAsync(PasswordService.initialize);
      await pumpLauti(tester, PasswordListTile(lauti: lauti));

      expect(find.text(' ${l10n.textPasswordConfigured}'), findsOneWidget);
    });
  });
}
