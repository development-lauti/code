import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_audio.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/extras_password.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/onboarding/onboarding_service.dart';
import 'package:lauti/stats/stats_service.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/fakes.dart';

void main() {
  final fakeNfc = FakeNfc();

  setUp(() async {
    await LautiDb.initForTest();
    NfcFactory.setInstance(fakeNfc);
    LautiAudioFactory.register(() => FakeLautiAudio());
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    StatsService.instance.resetForTest();
    await StatsService.instance.initialize();
    OnboardingService.instance.resetForTest();
    await OnboardingService.instance.initialize();
    await PasswordService.initialize();
  });

  tearDown(() {
    NfcFactory.setInstance(null);
    LautiAudioFactory.register(null);
  });

  test('fresh install gets the default left-to-right password', () async {
    final lauti = Lauti();
    expect(lauti.passwordService.password, equals([0, 1, 2, 3]));
    expect(lauti.passwordService.isPasswordUserDefined, isFalse);
  });

  test('setting a code marks it user-defined and persists across a reload',
      () async {
    final lauti = Lauti();
    lauti.passwordService.edit();
    lauti.passwordService.addToPassword(3);
    lauti.passwordService.addToPassword(1);
    lauti.passwordService.addToPassword(0);
    lauti.passwordService.addToPassword(2);

    expect(lauti.passwordService.isPasswordUserDefined, isTrue);
    expect(lauti.passwordService.password, equals([3, 1, 0, 2]));

    await PasswordService.initialize();
    final reloaded = Lauti();
    expect(reloaded.passwordService.isPasswordUserDefined, isTrue);
    expect(reloaded.passwordService.password, equals([3, 1, 0, 2]));
  });

  testWidgets('startKidsMode is blocked until a card has media',
      (tester) async {
    final lauti = Lauti();
    fakeNfc.attachCard('card-1');

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => startKidsMode(context, lauti.currentSet),
            child: const Text('go'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('go'));
    await tester.pump();
    expect(lauti.mode, equals(LautiMode.parent),
        reason: 'no media assigned yet');
    expect(lauti.currentSet.lastPlayedAt, isNull,
        reason: 'a blocked start does not stamp the set');
    expect(
        find.text(AppLocalizations.of(tester.element(find.text('go')))!
            .msgNoMediaInSet),
        findsOneWidget);

    lauti.currentSet.cards.first.playlist.createMedia();

    await tester.tap(find.text('go'));
    await tester.pump();
    expect(lauti.mode, equals(LautiMode.kid),
        reason: 'a card now has media, and the default password is in effect');
    expect(lauti.currentSet.lastPlayedAt, isNotNull,
        reason: 'starting Kids Mode stamps the set');

    // Let the set's DB write finish outside the fake clock.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
  });

  test('exiting Kids Mode with the default code marks onboarding complete',
      () async {
    final lauti = Lauti();
    fakeNfc.attachCard('card-1');
    lauti.currentSet.cards.first.playlist.createMedia();
    lauti.setMode(LautiMode.kid);

    expect(OnboardingService.instance.kidsModeCompleted, isFalse);

    // Default password is the buttons left -> right.
    for (final b in [0, 1, 2, 3]) {
      lauti.passwordService.addToPassword(b);
    }

    expect(lauti.mode, equals(LautiMode.parent));
    await Future<void>.delayed(Duration.zero); // let the unawaited save run
    expect(OnboardingService.instance.kidsModeCompleted, isTrue);
  });
}
