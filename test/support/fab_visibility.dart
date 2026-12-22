import 'package:flutter_test/flutter_test.dart';

/// Checks whether the page's floating button is there for the user, i.e.
/// reacts to taps (see `HideWhileSettingsOpen`).
void expectFabVisible(WidgetTester tester, Finder label, bool visible) {
  expect(label.hitTestable(), visible ? findsOneWidget : findsNothing);
}
