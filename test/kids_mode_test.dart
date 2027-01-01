import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/features.dart';
import 'package:lauti/kids_mode.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/onboarding/onboarding_service.dart';
import 'package:lauti/widgets/audio_player_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/builders.dart';
import 'support/fakes.dart';
import 'support/harness.dart';
import 'support/pump_app.dart';

/// Audio fake that reports playback state and logs the calls Kids Mode makes.
class _RecordingAudio extends ControllableFakeLautiAudio {
  final List<String> calls = [];
  LautiMedia? loaded;

  /// The player bar shows the first item of what was last played; it stays
  /// collapsed until something was.
  @override
  LautiMedia? get currentMedia {
    final media = lastPlaylist?.media;
    return media == null || media.isEmpty ? null : media.first;
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    playing = false;
  }

  @override
  Future<void> loadMedia(LautiMedia m) async {
    calls.add('loadMedia');
    loaded = m;
  }

  @override
  Future<void> playOrPause() async {
    calls.add('playOrPause');
    playing = !playing;
  }

  @override
  Future<void> seekToNext() async => calls.add('next');

  @override
  Future<void> seekToPrevious() async => calls.add('previous');
}

const _pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

void main() {
  final h = useLautiHarness(password: true);
  // Recorder is switched off in the app; these tests cover it switched on.
  setUp(() => Features.recorder = true);
  tearDown(() => Features.recorder = false);
  late _RecordingAudio audio;
  late Directory docs;

  setUp(() {
    audio = _RecordingAudio();
    h.audio = audio;
    docs = Directory.systemTemp.createTempSync('lauti_kids_docs');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            _pathProviderChannel, (call) async => docs.path);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProviderChannel, null);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    docs.deleteSync(recursive: true);
  });

  /// Domain code talks to SQLite on real isolates, which never completes under
  /// the fake clock of `testWidgets` — run anything that saves via `runAsync`.
  Future<void> real(WidgetTester tester, FutureOr<void> Function() body) async {
    await tester.runAsync(() async {
      await body();
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await real(tester, () => tester.tap(finder));
    await tester.pump();
  }

  Future<void> attachCard(WidgetTester tester, String cardId) async {
    await real(tester, () => h.nfc.attachCard(cardId));
    await tester.pumpAndSettle();
  }

  /// Given a set with one card (and optionally a Record slot) in Kids Mode.
  /// [code] makes the parent pick their own code first.
  Future<(Lauti, LautiSet)> givenKidsMode(
    WidgetTester tester, {
    KidsModeControls controls = KidsModeControls.buttons,
    List<String> extraCards = const [],
    bool withRecordSlot = false,
    bool attach = true,
    List<int>? code,
    double? volume,
  }) async {
    late Lauti lauti;
    await real(tester, () {
      lauti = Lauti();
      if (code != null) {
        lauti.passwordService.edit();
        code.forEach(lauti.passwordService.addToPassword);
      }
      h.nfc.attachCard('card-1');
      final set = lauti.currentSet;
      set.kidsModeControls = controls;
      if (volume != null) set.setMaxVolume(volume);
      final playlist =
          set.cards.firstWhere((c) => c.cardId == 'card-1').playlist;
      playlist.name = 'Card One';
      withRecordSlot ? aRecordPlaceholder(playlist) : aLocalMedia(playlist);
      // Extra cards get media and a name, except ids ending in "-empty".
      for (final id in extraCards) {
        h.nfc.attachCard(id);
        if (id.endsWith('-empty')) continue;
        final extra = set.cards.firstWhere((c) => c.cardId == id).playlist;
        extra.name = 'Name $id';
        aLocalMedia(extra);
      }
      lauti.setMode(LautiMode.kid);
    });
    await pumpLauti(tester, Stack(children: [KidsModeCard(lauti: lauti)]));
    if (attach) await attachCard(tester, 'card-1');
    return (lauti, lauti.currentSet);
  }

  /// PasswordService forgets a half-typed code after 1 s of real time. Its
  /// static buffer is shared between instances, so let a test's timers fire
  /// before the next test starts typing.
  Future<void> flushPasswordTimer(WidgetTester tester) => tester
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));

  Future<void> whenParentPresses(WidgetTester tester, List<int> buttons) async {
    for (final b in buttons) {
      await tap(tester, find.byKey(ValueKey('password_button_$b')));
      await tester.pump();
    }
  }

  final recordIcon = find.byIcon(Icons.fiber_manual_record);

  group('Feature: Kids Mode overlay', () {
    testWidgets(
        'Scenario: with audio control off, only the four password buttons are shown',
        (tester) async {
      await givenKidsMode(tester, controls: KidsModeControls.none);

      expect(find.byType(ElevatedButton), findsNWidgets(4));
      expect(find.byType(IconButton), findsNothing);
      // The code buttons carry no digits, so a child can't read the code off.
      for (final i in [0, 1, 2, 3]) {
        final button = find.byKey(ValueKey('password_button_$i'));
        expect(find.descendant(of: button, matching: find.text('')),
            findsOneWidget);
        expect(find.descendant(of: button, matching: find.text('${i + 1}')),
            findsNothing);
      }
    });

    testWidgets(
        'Scenario: with audio control on, the child gets transport buttons',
        (tester) async {
      await givenKidsMode(tester);

      expect(find.byIcon(Icons.fast_rewind), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.fast_forward), findsOneWidget);
      await tap(tester, find.byIcon(Icons.fast_forward));
      await tap(tester, find.byIcon(Icons.fast_rewind));
      await tap(tester, find.byIcon(Icons.play_arrow));
      expect(audio.calls, ['next', 'previous', 'playOrPause']);
    });

    testWidgets('Scenario: while the default code is in use, a hint is shown',
        (tester) async {
      await givenKidsMode(tester);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(KidsModeCard)))!;

      expect(find.text(l10n.kidsModeDefaultPasswordHint), findsOneWidget);
    });

    testWidgets(
        'Scenario: once the parent has set their own code, no hint is shown',
        (tester) async {
      await givenKidsMode(tester, code: [2, 0, 3, 1], attach: false);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(KidsModeCard)))!;

      expect(find.text(l10n.kidsModeDefaultPasswordHint), findsNothing);
    });
  });

  group('Feature: leaving Kids Mode with the code', () {
    testWidgets(
        'Scenario: the correct sequence returns to parent mode and completes onboarding',
        (tester) async {
      final (lauti, _) = await givenKidsMode(tester, attach: false);
      expect(OnboardingService.instance.kidsModeCompleted, isFalse);

      await whenParentPresses(tester, [0, 1, 2, 3]);

      expect(lauti.mode, LautiMode.parent);
      expect(OnboardingService.instance.kidsModeCompleted, isTrue);
      // Onboarding progress is persisted, not just held in memory.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('onboarding_kids_mode_completed'), isTrue);
      await flushPasswordTimer(tester);
    });

    testWidgets('Scenario: a wrong sequence keeps Kids Mode locked',
        (tester) async {
      final (lauti, _) = await givenKidsMode(tester, attach: false);

      await whenParentPresses(tester, [3, 2, 1, 0]);

      expect(lauti.mode, LautiMode.kid);
      expect(OnboardingService.instance.kidsModeCompleted, isFalse);
      await flushPasswordTimer(tester);
    });

    testWidgets(
        'Scenario: a slip is forgotten, so retyping the code from the start works',
        (tester) async {
      final (lauti, _) = await givenKidsMode(tester, attach: false);

      await whenParentPresses(tester, [0, 1, 3]); // slip on the third button
      expect(lauti.mode, LautiMode.kid);
      await whenParentPresses(tester, [0, 1, 2, 3]);

      expect(lauti.mode, LautiMode.parent);
      await flushPasswordTimer(tester);
    });

    testWidgets(
        'Scenario: a half-typed code expires after a second of inactivity',
        (tester) async {
      final (lauti, _) = await givenKidsMode(tester, attach: false);

      await whenParentPresses(tester, [0, 1]);
      await flushPasswordTimer(tester);
      await whenParentPresses(tester, [2, 3]);

      expect(lauti.mode, LautiMode.kid, reason: '0,1 were forgotten');
      await flushPasswordTimer(tester);
    });

    testWidgets(
        "Scenario: the parent's own code is required instead of the default",
        (tester) async {
      final (lauti, _) =
          await givenKidsMode(tester, code: [3, 1, 0, 2], attach: false);

      await whenParentPresses(tester, [0, 1, 2, 3]);
      expect(lauti.mode, LautiMode.kid);
      await flushPasswordTimer(tester);
      await whenParentPresses(tester, [3, 1, 0, 2]);
      expect(lauti.mode, LautiMode.parent);
      await flushPasswordTimer(tester);
    });
  });

  group('Feature: Kids Mode with the card list', () {
    final list = find.byKey(const ValueKey('kidsModeCardList'));
    Finder row(String id) => find.byKey(ValueKey('kidsModeCard-$id'));

    testWidgets(
        'Scenario: cards with media are listed above the player bar and the password buttons',
        (tester) async {
      await givenKidsMode(tester,
          controls: KidsModeControls.list,
          extraCards: ['card-2', 'card-3-empty']);

      expect(list, findsOneWidget);
      expect(row('card-1'), findsOneWidget);
      expect(row('card-2'), findsOneWidget);
      expect(row('card-3-empty'), findsNothing,
          reason: 'a card without media has nothing to play');
      expect(find.text('Card One'), findsOneWidget);
      expect(find.text('Name card-2'), findsOneWidget);
      expect(find.byType(ElevatedButton), findsNWidgets(4));
      final passwordY =
          tester.getCenter(find.byKey(const ValueKey('password_button_0'))).dy;
      final listY = tester.getCenter(list).dy;
      final barY = tester.getCenter(find.byType(AudioPlayerBar)).dy;
      expect(listY, lessThan(barY));
      expect(barY, lessThan(passwordY));
    });

    testWidgets('Scenario: it is always dark, even with a light app theme',
        (tester) async {
      await givenKidsMode(tester, controls: KidsModeControls.list);

      expect(Theme.of(tester.element(row('card-1'))).brightness,
          Brightness.dark);
    });

    testWidgets(
        "Scenario: tapping a card plays it like attaching it, and nothing else happens",
        (tester) async {
      final (_, set) = await givenKidsMode(tester,
          controls: KidsModeControls.list,
          attach: false,
          volume: 0.4,
          extraCards: ['card-2']);
      final card2 = set.cards.firstWhere((c) => c.cardId == 'card-2');

      await tap(tester, row('card-2'));
      await tester.pumpAndSettle();

      expect(audio.playPlaylistCalls, 1);
      expect(audio.lastPlaylist, same(card2.playlist));
      expect(audio.lastVolume, 0.4);
      expect(set.currentlyPlayingCard, same(card2));
      expect(card2.cardAttachCounter, 1);
      // Still on the Kids Mode list: no playlist editor was opened.
      expect(list, findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
    });

    testWidgets('Scenario: cards are listed in alphabetical order',
        (tester) async {
      // Tall enough for the lazy list to build every row.
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (_, set) = await givenKidsMode(tester,
          controls: KidsModeControls.list,
          extraCards: ['card-2', 'card-3', 'card-4', 'card-5']);
      const names = {
        'card-1': 'Zebra',
        'card-2': 'Folge 10',
        'card-3': 'folge 2',
        'card-4': 'Äpfel',
        'card-5': 'Bär',
      };
      await real(tester, () {
        for (final c in set.cards) {
          c.playlist.name = names[c.cardId]!;
        }
      });
      // Playing another card rebuilds the list.
      await tap(tester, row('card-2'));
      await tester.pumpAndSettle();

      final shown = names.keys.toList()
        ..sort((a, b) => tester
            .getTopLeft(row(a))
            .dy
            .compareTo(tester.getTopLeft(row(b)).dy));
      expect([for (final id in shown) names[id]],
          ['Äpfel', 'Bär', 'folge 2', 'Folge 10', 'Zebra']);
    });

    testWidgets("Scenario: the list order doesn't change while playing",
        (tester) async {
      await givenKidsMode(tester,
          controls: KidsModeControls.list,
          attach: false,
          extraCards: ['card-2', 'card-3']);
      List<double> order() => [
            for (final id in ['card-1', 'card-2', 'card-3'])
              tester.getTopLeft(row(id)).dy
          ];
      final before = order();

      await tap(tester, row('card-1'));
      await tester.pumpAndSettle();

      expect(order(), before);
    });

    testWidgets('Scenario: a swipe does nothing to a card',
        (tester) async {
      final (_, set) = await givenKidsMode(tester,
          controls: KidsModeControls.list, extraCards: ['card-2']);

      await tester.drag(row('card-2'), const Offset(-300, 0));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.delete), findsNothing);
      expect(set.cards.length, 2);
    });

    testWidgets('Scenario: the transport buttons control playback',
        (tester) async {
      await givenKidsMode(tester, controls: KidsModeControls.list);

      expect(find.byType(AudioPlayerBar), findsOneWidget,
          reason: 'the same controls as in parent mode');
      await tap(tester, find.byIcon(Icons.skip_next));
      await tap(tester, find.byIcon(Icons.skip_previous));
      await tap(tester, find.byIcon(Icons.play_arrow));
      expect(audio.calls, ['next', 'previous', 'playOrPause']);
    });
  });

  group('Feature: the card list always shows the player bar', () {
    testWidgets('Scenario: before anything has played, the bar is shown but disabled',
        (tester) async {
      await givenKidsMode(tester,
          controls: KidsModeControls.list, attach: false);
      final bar = find.byKey(const ValueKey('kidsModePlayerBar'));

      expect(bar, findsOneWidget);
      final buttons = tester.widgetList<IconButton>(
          find.descendant(of: bar, matching: find.byType(IconButton)));
      expect(buttons, isNotEmpty);
      expect(buttons.every((b) => b.onPressed == null), isTrue);
    });
  });

  group('Feature: recording from the card list', () {
    testWidgets(
        'Scenario: tapping a Record card offers recording, and the player bar is disabled meanwhile',
        (tester) async {
      final (_, set) = await givenKidsMode(tester,
          controls: KidsModeControls.list,
          withRecordSlot: true,
          attach: false);
      final media = set.cards.single.playlist.media.single;
      h.recorder.recordedPath =
          '${docs.path}/audio/record_${media.mediaId}.m4a';
      final bar = find.byType(AudioPlayerBar);
      Finder recordControl(IconData icon) => find.descendant(
          of: find.byKey(const ValueKey('kidsModeRecordControls')),
          matching: find.byIcon(icon));
      bool barEnabled() => tester
          .widgetList<IconButton>(
              find.descendant(of: bar, matching: find.byType(IconButton)))
          .every((b) => b.onPressed != null);

      await tap(tester, find.byKey(const ValueKey('kidsModeCard-card-1')));
      await tester.pumpAndSettle();
      expect(set.currentlyPlayingCard?.cardId, 'card-1');
      expect(recordIcon, findsOneWidget);

      await tap(tester, recordIcon);
      // Creating the recording's folder is real IO.
      await real(tester, () => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pumpAndSettle();
      expect(h.recorder.recording, isTrue);
      expect(bar, findsOneWidget, reason: 'the bar stays on screen');
      expect(barEnabled(), isFalse, reason: 'no playback over the recording');
      expect(find.byIcon(Icons.stop), findsOneWidget);

      await tap(tester, recordControl(Icons.pause));
      await tester.pumpAndSettle();
      expect(h.recorder.paused, isTrue);
      await tap(tester, recordControl(Icons.play_arrow));
      await tester.pumpAndSettle();
      expect(h.recorder.paused, isFalse);

      await tap(tester, find.byIcon(Icons.stop));
      await tester.pumpAndSettle();
      expect(h.recorder.recording, isFalse);
      expect(media.url, h.recorder.recordedPath);
      expect(barEnabled(), isTrue);
    });
  });

  group('Feature: a card is attached in Kids Mode', () {
    testWidgets("Scenario: its playlist plays at the set's volume",
        (tester) async {
      final (_, set) = await givenKidsMode(tester, volume: 0.3, attach: false);
      final playlist = set.cards.first.playlist;

      await attachCard(tester, 'card-1');

      expect(audio.playPlaylistCalls, 1);
      expect(audio.lastPlaylist, same(playlist));
      expect(audio.lastVolume, 0.3);
    });
  });

  group('Feature: recording a voice message', () {
    testWidgets(
        'Scenario: the record button is hidden unless the attached card has a Record slot',
        (tester) async {
      await givenKidsMode(tester);

      expect(find.byType(Visibility), findsWidgets);
      final visibility = tester.widget<Visibility>(find
          .ancestor(
              of: recordIcon,
              matching: find.byType(Visibility),
              matchRoot: false)
          .first);
      expect(visibility.visible, isFalse);
    });

    testWidgets(
        'Scenario: the record button is not offered when audio control is off',
        (tester) async {
      await givenKidsMode(tester,
          controls: KidsModeControls.none, withRecordSlot: true);

      expect(recordIcon, findsNothing);
    });

    testWidgets(
        'Scenario: with the Recorder switched off, a Record card shows no record button',
        (tester) async {
      Features.recorder = false;
      await givenKidsMode(tester, withRecordSlot: true);
      expect(recordIcon, findsNothing);
      // Only previous, play/pause and next; no empty slot is kept.
      expect(find.byType(IconButton), findsNWidgets(3));
    });

    testWidgets(
        'Scenario: start, pause, resume and stop store the recording on the card',
        (tester) async {
      final (_, set) = await givenKidsMode(tester, withRecordSlot: true);
      final media = set.cards.first.playlist.media.single;
      expect(media.url, isEmpty);
      h.recorder.recordedPath =
          '${docs.path}/audio/record_${media.mediaId}.m4a';

      // When the child starts recording
      await tap(tester, recordIcon);
      await tester.pumpAndSettle();
      expect(h.recorder.recording, isTrue);
      expect(h.recorder.startedPath,
          endsWith('audio/record_${media.mediaId}.m4a'));
      expect(audio.calls, contains('stop'), reason: 'playback silenced first');
      expect(find.byIcon(Icons.stop), findsOneWidget);
      // the main button now pauses the recording instead of the player
      expect(find.byIcon(Icons.pause), findsOneWidget);

      // pause
      await tap(tester, find.byIcon(Icons.pause));
      await tester.pumpAndSettle();
      expect(h.recorder.paused, isTrue);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(audio.calls, isNot(contains('playOrPause')));

      // resume
      await tap(tester, find.byIcon(Icons.play_arrow));
      await tester.pumpAndSettle();
      expect(h.recorder.paused, isFalse);
      expect(h.recorder.recording, isTrue);

      // stop
      await tap(tester, find.byIcon(Icons.stop));
      await tester.pumpAndSettle();
      expect(h.recorder.recording, isFalse);
      expect(media.url, h.recorder.recordedPath);
      expect(audio.loaded, same(media),
          reason: 'new file is queued in the player');
      expect(recordIcon, findsOneWidget);
    });

    testWidgets('Scenario: without microphone permission nothing is recorded',
        (tester) async {
      await givenKidsMode(tester, withRecordSlot: true);
      h.recorder.permissionGranted = false;

      await tap(tester, recordIcon);
      await tester.pump();

      expect(h.recorder.recording, isFalse);
      final l10n =
          AppLocalizations.of(tester.element(find.byType(KidsModeCard)))!;
      expect(find.text(l10n.snackbarMicPermissionDenied), findsOneWidget);
    });

    testWidgets(
        'Scenario: leaving Kids Mode while recording stops the recorder',
        (tester) async {
      await givenKidsMode(tester, withRecordSlot: true);
      await tap(tester, recordIcon);
      await tester.pumpAndSettle();
      expect(h.recorder.recording, isTrue);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      expect(h.recorder.recording, isFalse);
    });
  });
}
