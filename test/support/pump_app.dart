import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/l10n/app_localizations.dart';

/// Pumps [home] inside a localized `MaterialApp` + `Scaffold` and settles.
Future<void> pumpLauti(
  WidgetTester tester,
  Widget home, {
  Locale locale = const Locale('en'),
}) async {
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: home),
  ));
  await tester.pumpAndSettle();
}
