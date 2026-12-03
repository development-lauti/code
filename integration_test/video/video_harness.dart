// Shared helpers for the YouTube journey recordings. See docs/VIDEOS.md.
//
// A journey test boots the real app with simulated NFC, seeds demo data,
// drives the UI at a watchable pace and collects timeline marks, printed by
// [VideoJourney.finish] as one `@@MARKS <base64 JSON lines>` line.
// scripts/record_journey.sh records the screen meanwhile and turns the marks
// into video/recordings/<journey>/marks.json, which the Motion Canvas scenes
// use for all their timing.

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/debug_locale.dart';
import 'package:lauti/export_import/lauti_importer.dart';
import 'package:lauti/main.dart';
import 'package:lauti/navidrome/subsonic_cover_cache.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// App language of the recording: `--dart-define=VIDEO_LANG=de`
/// (record_journey.sh passes `LAUTI_VIDEO_LANG`). Journeys find widgets by
/// their texts, so a language needs its own texts in the journey test.
const videoLanguage = String.fromEnvironment('VIDEO_LANG', defaultValue: 'en');

/// Initializes the integration test binding so frames render in real time,
/// as the screen recording needs them.
void initVideoBinding() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
}

/// Navidrome's public demo server (https://www.navidrome.org/demo/).
const navidromeDemo = (
  url: 'https://demo.navidrome.org',
  user: 'demo',
  password: 'demo',
);

/// The parent code the harness sets: indices of the four Kids Mode buttons.
const parentCode = [2, 0, 3, 1];

class VideoJourney {
  final WidgetTester tester;
  final NfcLinuxImpl nfc = NfcLinuxImpl();
  late final Lauti lauti;

  VideoJourney(this.tester);

  /// Boots the app exactly like `main()`, but with simulated NFC.
  ///
  /// The parent code is always preset (see [parentCode]). Unless [newUser],
  /// the product tour counts as done, so no tour hints show. With
  /// [demoSets], the website's demo sets are imported first (see
  /// [seedDemoSets]); [cardsFrom] (a demo set's file name, e.g. "bedtime")
  /// also puts that set's cards on the Cards page. With [musicServer], the
  /// public Navidrome demo server is already connected.
  Future<void> boot(
      {bool newUser = false,
      bool demoSets = false,
      String? cardsFrom,
      bool musicServer = false}) async {
    if (Platform.isLinux) {
      // On the desktop the app shares the developer's data. record_journey.sh
      // points XDG_DATA_HOME (preferences, support dir) at a scratch folder;
      // refuse to run without it, and put the database there as well.
      if (Platform.environment['LAUTI_VIDEO'] != '1') {
        throw TestFailure('Run video journeys via scripts/record_journey.sh');
      }
      final support = await getApplicationSupportDirectory();
      await databaseFactoryFfi.setDatabasesPath('${support.path}/db');
    }
    DebugLocale.hideTile = true;
    if (!newUser) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('onboarding_kids_mode_started', true);
      await prefs.setBool('onboarding_kids_mode_completed', true);
    }
    if (musicServer) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('navidrome_url', navidromeDemo.url);
      await prefs.setString('navidrome_user', navidromeDemo.user);
      await prefs.setString('navidrome_pass', navidromeDemo.password);
      await prefs.setBool('navidrome_ever_connected', true);
    }
    if (demoSets || cardsFrom != null) await seedDemoSets(cardsFrom: cardsFrom);
    _cardsOnCardsPage = cardsFrom != null;
    lauti = await bootstrap(nfc: nfc);
    DebugLocale.locale.value = const Locale(videoLanguage);
    // A parent's own code, so Kids Mode doesn't show the default-lock hint.
    lauti.passwordService.edit();
    for (final button in parentCode) {
      lauti.passwordService.addToPassword(button);
    }
  }

  bool _cardsOnCardsPage = false;

  /// Card ids of the demo sets' cards, by card name ("Moon Bear Lullabies").
  final Map<String, String> demoCards = {};

  /// Imports the website's demo sets (made by lauti-pages'
  /// `tools/make_demo_sets.py`; record_journey.sh builds them into
  /// video/demo/ and passes the folder as LAUTI_VIDEO_DEMO): "Bedtime",
  /// "Car trips" and "Big kids" with drawn covers and silent tracks.
  Future<void> seedDemoSets({String? cardsFrom}) async {
    final dir = Platform.environment['LAUTI_VIDEO_DEMO'] ??
        (throw TestFailure('LAUTI_VIDEO_DEMO not set'));
    await LautiDb.initialize();
    final imports = [
      for (final slug in ['bedtime', 'car-trips', 'big-kids']) (slug, false),
      if (cardsFrom != null) (cardsFrom, true),
    ];
    for (final (slug, cardsPage) in imports) {
      final path = '$dir/$slug.lauti';
      final manifest = jsonDecode(utf8.decode(ZipDecoder()
          .decodeBytes(await File(path).readAsBytes())
          .findFile('manifest.json')!
          .content as List<int>)) as Map<String, dynamic>;
      for (final card in manifest['cards'] as List<dynamic>) {
        demoCards[card['playlist']['name'] as String] =
            card['cardId'] as String;
      }
      // The set id '' is the Cards page.
      await LautiImporter.importSet(
          path, cardsPage ? '' : manifest['setId'] as String);
      // The importer derives ids from the clock; keep sets apart.
      await Future<void>.delayed(const Duration(milliseconds: 1100));
    }
    // One at a time: extracting the same cover in parallel races.
    final docs = await getApplicationDocumentsDirectory();
    for (final f in Directory('${docs.path}/audio').listSync()) {
      await SubsonicCoverCache.instance.extractLocalCover(f.path);
    }
  }

  /// Card id of the demo card named [name].
  String demoCard(String name) =>
      demoCards[name] ?? (throw TestFailure('No demo card "$name"'));

  final List<String> _marks = [];

  /// Prints the collected marks in one line that the test runner's progress
  /// output can't break up. Call at the very end of the journey.
  void finish() {
    final payload = base64.encode(utf8.encode(_marks.join('\n')));
    // ignore: avoid_print
    print('@@MARKS $payload');
  }

  /// Shows the app and tells record_journey.sh to start recording. Call after
  /// seeding. Waits a moment so the recorder is running before the first mark.
  ///
  /// The app loads its cards a moment after the first frame: with cards
  /// seeded onto the Cards page, recording starts only once they show (and
  /// their covers had time to load), so no clip opens on the empty page.
  Future<void> show() async {
    await tester.pumpWidget(LautiApp(lauti: lauti));
    if (_cardsOnCardsPage) {
      await waitFor(find.byType(LautiCardWidget));
      await hold(const Duration(seconds: 1));
    }
    await hold(const Duration(milliseconds: 500));
    // ignore: avoid_print
    print('@@REC');
    await hold(const Duration(seconds: 3));
  }

  /// Lets real time pass while frames keep rendering.
  Future<void> hold(Duration duration) async {
    final end = DateTime.now().add(duration);
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Waits until [finder] finds something (or fails after [timeout]).
  Future<void> waitFor(Finder finder,
      {Duration timeout = const Duration(seconds: 20)}) async {
    final end = DateTime.now().add(timeout);
    while (finder.evaluate().isEmpty) {
      if (DateTime.now().isAfter(end)) {
        throw TestFailure('Timed out waiting for $finder');
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Prints a timeline mark. With [at], the mark carries the centre of that
  /// widget as fractions of the screen (0..1), so overlays follow the layout.
  void mark(String name, {Finder? at, Offset? point}) {
    final data = <String, Object>{
      'name': name,
      't': DateTime.now().millisecondsSinceEpoch,
    };
    if (at != null) {
      final view = tester.view;
      final size = view.physicalSize / view.devicePixelRatio;
      final c = point ?? tester.getCenter(at.first);
      data['x'] = double.parse((c.dx / size.width).toStringAsFixed(4));
      data['y'] = double.parse((c.dy / size.height).toStringAsFixed(4));
    }
    _marks.add(jsonEncode(data));
  }

  /// Marks a tap at [finder], taps it and lets the result settle visually.
  /// [at] picks a point other than the centre (e.g. a spot on a slider).
  ///
  /// The scene's tap ripple starts at the mark, and the tap itself follows
  /// [before] later, so viewers see where the finger lands before the screen
  /// changes. With [nav] (the tap opens another page), the pause is
  /// [navBefore] unless [before] is given.
  Future<void> tap(String name, Finder finder,
      {Duration after = const Duration(milliseconds: 1500),
      Duration? before,
      bool nav = false,
      Alignment at = Alignment.center}) async {
    await waitFor(finder);
    final point = at.withinRect(tester.getRect(finder.first));
    mark(name, at: finder, point: point);
    await hold(before ?? (nav ? navBefore : tapBefore));
    await _tapWithoutCrosshair(point);
    await hold(after);
  }

  /// Pause between a tap's ripple and the tap, see [tap].
  static const tapBefore = Duration(milliseconds: 400);

  /// Same for taps that open another page.
  static const navBefore = Duration(milliseconds: 1000);

  Future<void> back(String name,
      {Duration after = const Duration(milliseconds: 1200)}) async {
    await tap(name, find.byType(BackButton), nav: true, after: after);
  }

  // ------------------------------------------------------- two phones

  /// Folder the two phones of a two-phone journey share
  /// (record_journey.sh sets LAUTI_VIDEO_SYNC).
  static String get _syncDir => Platform.environment['LAUTI_VIDEO_SYNC'] ??
      (throw TestFailure('LAUTI_VIDEO_SYNC not set'));

  /// Tells the other phone that [name] happened, with an optional [value].
  Future<void> signal(String name, [String value = '']) async {
    final tmp = File('$_syncDir/.$name');
    await tmp.writeAsString(value);
    await tmp.rename('$_syncDir/$name');
  }

  /// Waits (frames keep rendering) until the other phone sent [name];
  /// returns its value.
  Future<String> awaitSignal(String name,
      {Duration timeout = const Duration(minutes: 3)}) async {
    final file = File('$_syncDir/$name');
    final end = DateTime.now().add(timeout);
    while (!file.existsSync()) {
      if (DateTime.now().isAfter(end)) {
        throw TestFailure('Other phone never sent "$name"');
      }
      await hold(const Duration(milliseconds: 100));
    }
    return file.readAsString();
  }

  /// Opens a page of the navigation drawer by its [label] (Cards, Sets,
  /// History, Settings). Marks `<name>_menu` and `<name>`.
  Future<void> openPage(String name, String label,
      {Duration after = const Duration(milliseconds: 1500)}) async {
    await tap('${name}_menu', find.byIcon(Icons.menu),
        nav: true, after: const Duration(milliseconds: 900));
    await tap(
        name,
        find.descendant(
            of: find.byType(NavigationDrawer), matching: find.text(label)),
        nav: true,
        after: after);
  }

  /// Taps the text field [finder] and types [text] one character at a time.
  /// With [submit], presses Enter/Done afterwards.
  Future<void> type(String name, Finder finder, String text,
      {Duration perChar = const Duration(milliseconds: 110),
      Duration after = const Duration(milliseconds: 800),
      bool submit = false}) async {
    await tap(name, finder,
        before: const Duration(milliseconds: 200),
        after: const Duration(milliseconds: 400));
    for (var i = 1; i <= text.length; i++) {
      await tester.enterText(finder.first, text.substring(0, i));
      await hold(perChar);
    }
    if (submit) await tester.testTextInput.receiveAction(TextInputAction.done);
    await hold(after);
  }

  /// Closes the on-screen keyboard / removes the text cursor.
  Future<void> unfocus() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await hold(const Duration(milliseconds: 300));
  }

  /// Leaves Kids Mode by tapping [parentCode] on the four buttons. Marks each
  /// tap as `<name>_1` … `<name>_4`. The app resets a half-entered code after
  /// a second, so the taps come quickly.
  Future<void> enterParentCode(String name) async {
    for (final (i, button) in parentCode.indexed) {
      await tap('${name}_${i + 1}',
          find.byKey(ValueKey('password_button_$button')),
          before: Duration.zero,
          after: const Duration(milliseconds: 450));
    }
  }

  /// Simulates holding the NFC tag [cardId] to the phone.
  Future<void> attachCard(String name, String cardId,
      {Duration after = const Duration(seconds: 5)}) async {
    mark(name);
    nfc.simulateCardAttached(cardId);
    await hold(after);
  }

  /// Drags [finder] by [by] over [duration], like a finger (no crosshair).
  /// [hold] presses first, for long-press drags.
  Future<void> drag(String name, Finder finder, Offset by,
      {Duration duration = const Duration(milliseconds: 900),
      Duration hold = Duration.zero,
      Duration after = const Duration(milliseconds: 1500)}) async {
    await waitFor(finder);
    mark(name, at: finder);
    final binding = IntegrationTestWidgetsFlutterBinding.instance;
    binding.shouldPropagateDevicePointerEvents = true;
    final pointer = ++_pointer;
    final viewId = tester.view.viewId;
    void send(PointerEvent event) => binding.handlePointerEventForSource(event,
        source: TestBindingEventSource.device);
    var position = tester.getCenter(finder.first);
    send(PointerAddedEvent(
        pointer: pointer, position: position, viewId: viewId));
    send(PointerDownEvent(
        pointer: pointer, position: position, viewId: viewId));
    await this.hold(hold + const Duration(milliseconds: 80));
    const steps = 30;
    for (var i = 0; i < steps; i++) {
      final delta = by / steps.toDouble();
      position += delta;
      send(PointerMoveEvent(
          pointer: pointer, position: position, delta: delta, viewId: viewId));
      await tester.pump(duration ~/ steps);
    }
    await this.hold(const Duration(milliseconds: 200));
    send(PointerUpEvent(pointer: pointer, position: position, viewId: viewId));
    send(PointerRemovedEvent(
        pointer: pointer, position: position, viewId: viewId));
    binding.shouldPropagateDevicePointerEvents = false;
    await this.hold(after);
  }

  /// `tester.tap` makes the live test binding paint a crosshair at the tap.
  /// Events from the "device" source skip that and are handled normally.
  Future<void> _tapWithoutCrosshair(Offset position) async {
    final binding = IntegrationTestWidgetsFlutterBinding.instance;
    binding.shouldPropagateDevicePointerEvents = true;
    final pointer = ++_pointer;
    final viewId = tester.view.viewId;
    void send(PointerEvent event) => binding.handlePointerEventForSource(event,
        source: TestBindingEventSource.device);
    send(PointerAddedEvent(
        pointer: pointer, position: position, viewId: viewId));
    send(PointerDownEvent(
        pointer: pointer, position: position, viewId: viewId));
    await tester.pump(const Duration(milliseconds: 80));
    send(PointerUpEvent(pointer: pointer, position: position, viewId: viewId));
    send(PointerRemovedEvent(
        pointer: pointer, position: position, viewId: viewId));
    // The binding insists on finding the flag unchanged after the test.
    binding.shouldPropagateDevicePointerEvents = false;
  }

  static int _pointer = 1000;

  // ---------------------------------------------------------------- seeding

  /// Writes a quiet generated melody named [title] and returns its path.
  Future<String> demoTone(String title, {required List<double> notes}) async {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/demo_audio/$title.wav');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(_melodyWav(notes));
    return file.path;
  }

  /// The next [paths] are what "Local audio file" picks, one per call.
  void pickFilesInOrder(List<String> paths) {
    FilePicker.platform = _VideoFilePicker(List.of(paths));
  }

  /// Adds a card to the current set the way scanning a tag does, and names it.
  /// For journeys that start with cards already set up.
  Future<LautiCard> seedCard(String cardId, String name) async {
    nfc.simulateCardAttached(cardId);
    await hold(const Duration(milliseconds: 300));
    final card = lauti.currentSet.cards.firstWhere((c) => c.cardId == cardId);
    card.playlist.name = name;
    return card;
  }

  Future<LautiMedia> seedLocalTone(LautiCard card, String title,
      {required List<double> notes}) async {
    final path = await demoTone(title, notes: notes);
    final media = card.playlist.createMedia()..localUrl = path;
    await hold(const Duration(milliseconds: 300));
    return media;
  }

  /// Adds a podcast feed (latest episode) and waits until its title loaded.
  Future<LautiMedia> seedPodcast(LautiCard card, String feedUrl) async {
    final media = card.playlist.createMedia();
    media.rssOption = LautiRssOption.latest;
    media.rssUrl = feedUrl;
    final end = DateTime.now().add(const Duration(seconds: 20));
    while (media.name.isEmpty && DateTime.now().isBefore(end)) {
      await hold(const Duration(milliseconds: 200));
    }
    if (media.name.isEmpty) {
      throw TestFailure('Podcast feed did not load: $feedUrl');
    }
    return media;
  }
}

/// Stands in for the system file dialog, which a test can't drive.
class _VideoFilePicker extends FilePicker with MockPlatformInterfaceMixin {
  final List<String> _paths;
  _VideoFilePicker(this._paths);

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    if (_paths.isEmpty) return null;
    final path = _paths.removeAt(0);
    return FilePickerResult([
      PlatformFile(path: path, name: path.split('/').last, size: 0),
    ]);
  }
}

/// 16-bit mono WAV, a soft sine note per entry of [notes] (Hz), 0.5 s each,
/// repeated to about 30 s.
Uint8List _melodyWav(List<double> notes) {
  const rate = 16000;
  const noteSeconds = 0.5;
  final perNote = (rate * noteSeconds).round();
  final repeats = (30 / (notes.length * noteSeconds)).ceil();
  final samples = perNote * notes.length * repeats;
  final data = ByteData(44 + samples * 2);
  void str(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  data.setUint32(4, 36 + samples * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  str(36, 'data');
  data.setUint32(40, samples * 2, Endian.little);
  for (var i = 0; i < samples; i++) {
    final noteIndex = (i ~/ perNote) % notes.length;
    final inNote = (i % perNote) / perNote;
    final envelope = sin(pi * inNote); // soft attack and release
    final v = 0.15 * envelope * sin(2 * pi * notes[noteIndex] * i / rate);
    data.setInt16(44 + i * 2, (v * 32767).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}
