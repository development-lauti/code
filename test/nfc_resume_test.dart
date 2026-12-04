import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/main.dart';

import 'support/harness.dart';

void main() {
  final h = useLautiHarness(password: true);

  // Android drops NFC reader mode when the screen goes off; the app must
  // re-arm it on resume or new cards are never seen.
  testWidgets('Scenario: NFC scanning is re-armed when the app resumes',
      (tester) async {
    late Lauti lauti;
    await tester.runAsync(() async {
      lauti = Lauti();
      await lauti.currentSet.load();
    });
    await tester.pumpWidget(LautiApp(lauti: lauti));
    await tester.pump();
    expect(h.nfc.restartCount, 0);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(h.nfc.restartCount, 1);
  });
}
