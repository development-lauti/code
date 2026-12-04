import 'dart:async';
import 'dart:developer' show log;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_audio.dart';
import 'package:lauti/card_id_settings.dart';
import 'package:lauti/debug_locale.dart';
import 'package:lauti/extras_password.dart';
import 'package:lauti/kiosk_util.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/pages/lauti_page.dart';
import 'package:lauti/navidrome/navidrome_service.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/onboarding/onboarding_service.dart';
import 'package:lauti/stats/stats_service.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:lauti/sync/coupling_service.dart';
import 'package:lauti/sync/device_identity.dart';
import 'package:lauti/sync/lan_link.dart';
import 'package:lauti/theme_settings.dart';
import 'l10n/app_localizations.dart';

void main() async {
  final lauti = await bootstrap();
  runApp(LautiApp(lauti: lauti));
}

/// Initializes all services in the required order and returns the root
/// [Lauti]. Shared by [main] and the video journeys in
/// `integration_test/video/`, which pass [nfc] to simulate card taps.
Future<Lauti> bootstrap({Nfc? nfc}) async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  JustAudioMediaKit.ensureInitialized();
  if (nfc != null) {
    NfcFactory.setInstance(nfc);
  } else if (Platform.isLinux) {
    NfcFactory.setInstance(NfcLinuxImpl());
  }

  await LautiDb.initialize();
  Lauti lauti = Lauti();
  await lauti.initialize();
  if (Platform.isAndroid) {
    // Lock-screen/notification media controls. Never let a MediaSession
    // problem keep the app from starting.
    try {
      await initSystemMediaControls(lauti.audio);
    } catch (e) {
      log('Could not enable system media controls: $e');
    }
  }

  await PasswordService.initialize();
  await KioskModeSettings.initialize();
  await ThemeSettings.initialize();
  await CardIdSettings.initialize();
  await NavidromeService.instance.load();
  // Retry songs whose download failed earlier (e.g. while offline).
  unawaited(SubsonicCache.instance.cacheAll());
  unawaited(SubsonicCoverCache.instance.cacheAll());
  await StatsService.instance.initialize();
  await OnboardingService.instance.initialize();
  await _startCoupling(lauti);
  return lauti;
}

/// Sets up syncing of coupled sets. Never keeps the app from starting.
Future<void> _startCoupling(Lauti lauti) async {
  try {
    final identity = await DeviceIdentity.loadOrCreate();
    final service = CouplingService(
      lauti: lauti,
      deviceId: identity.publicKey,
      privateKey: identity.privateKey,
      links: [LanLink()],
    );
    CouplingService.install(service);
    await service.load();
    unawaited(service.connect());
  } catch (e) {
    log('Could not start set coupling: $e');
  }
}

class LautiApp extends StatefulWidget {
  final Lauti lauti;
  const LautiApp({super.key, required this.lauti});

  @override
  State<LautiApp> createState() => _LautiAppState();
}

class _LautiAppState extends State<LautiApp> with WidgetsBindingObserver {
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Closing a pending undo snackbar commits its deletion, so it isn't lost
    // if the app gets killed while in the background.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _scaffoldMessengerKey.currentState?.hideCurrentSnackBar();
    }
    if (state == AppLifecycleState.resumed) {
      unawaited(CouplingService.instance?.refresh());
      unawaited(NfcFactory.getInstance().restart());
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeSettings.mode,
      builder: (context, themeMode, _) => ValueListenableBuilder<Locale?>(
        valueListenable: DebugLocale.locale,
        builder: (context, debugLocale, _) => _buildApp(debugLocale, themeMode),
      ),
    );
  }

  Widget _buildApp(Locale? debugLocale, ThemeMode themeMode) {
    return MaterialApp(
      locale: debugLocale,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      title: 'Lauti',
      debugShowCheckedModeBanner: false,
      theme: lautiTheme(Brightness.light),
      darkTheme: lautiTheme(Brightness.dark),
      themeMode: themeMode,
      navigatorObservers: [SwipeActionNavigatorObserver()],
      home: LautiHome(lauti: widget.lauti),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
