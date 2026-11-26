import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_audio.dart';
import 'package:lauti/datamodel/lauti_recorder.dart';
import 'package:lauti/extras_password.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/onboarding/onboarding_service.dart';
import 'package:lauti/stats/stats_service.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// The fakes a scenario can drive and inspect. Created fresh per test.
class LautiHarness {
  final FakeNfc nfc = FakeNfc();
  FakeLautiAudio audio = FakeLautiAudio();
  FakeLautiRecorder recorder = FakeLautiRecorder();
}

/// Registers `setUp`/`tearDown` that give every test an in-memory database,
/// fake NFC/audio/recorder and clean singleton services. Call once at the top
/// of `main()` (or inside a `group`) and use the returned harness in tests:
///
/// ```dart
/// final h = useLautiHarness();
/// test('Scenario: ...', () { final lauti = Lauti(); h.nfc.attachCard('c1'); });
/// ```
///
/// Swap the audio fake with `h.audio = ControllableFakeLautiAudio()` *before*
/// `Lauti()` is constructed (the factory hands out [LautiHarness.audio]).
/// Pass [password] when the test needs `PasswordService` loaded.
LautiHarness useLautiHarness({
  Map<String, Object> prefs = const {},
  bool password = false,
}) {
  final h = LautiHarness();
  Directory? cacheDir;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    h
      ..audio = FakeLautiAudio()
      ..recorder = FakeLautiRecorder();
    h.nfc.available = true;
    // The ffi in-memory database is shared by path, so wipe the previous
    // test's data by closing it before opening a fresh one.
    await LautiDb.closeForTest();
    await LautiDb.initForTest();
    cacheDir = Directory.systemTemp.createTempSync('lauti_harness_cache');
    SubsonicCache.overrideDirectoryForTest(cacheDir);
    SubsonicCoverCache.overrideDirectoryForTest(cacheDir);
    NfcFactory.setInstance(h.nfc);
    LautiAudioFactory.register(() => h.audio);
    LautiRecorderFactory.register(() => h.recorder);
    SharedPreferences.setMockInitialValues(Map.of(prefs));
    StatsService.instance.resetForTest();
    await StatsService.instance.initialize();
    OnboardingService.instance.resetForTest();
    await OnboardingService.instance.initialize();
    if (password) await PasswordService.initialize();
  });

  tearDown(() async {
    // Let fire-and-forget work (cache pruning does real file IO) finish
    // before its directory is removed.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    SubsonicCache.overrideDirectoryForTest(null);
    SubsonicCoverCache.overrideDirectoryForTest(null);
    cacheDir?.deleteSync(recursive: true);
    NfcFactory.setInstance(null);
    LautiAudioFactory.register(null);
    LautiRecorderFactory.register(null);
  });

  return h;
}

/// Waits for fire-and-forget SQLite work to land. The database runs on its own
/// isolate, so `pumpEventQueue()` (microtasks/timers only) can return before a
/// save or delete finished and make tests flaky; this gives it real time.
Future<void> settleDb() =>
    Future<void>.delayed(const Duration(milliseconds: 60));
