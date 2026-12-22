import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/kids_mode.dart';
import 'package:lauti/onboarding/onboarding_service.dart';
import 'package:lauti/pages/lauti_page.dart';

import 'support/builders.dart';
import 'support/fab_visibility.dart';
import 'support/harness.dart';
import 'support/pump_app.dart';

void main() {
  final h = useLautiHarness(password: true);

  Future<void> real(WidgetTester tester, FutureOr<void> Function() body) async {
    await tester.runAsync(() async {
      await body();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
  }

  Future<Lauti> givenHome(WidgetTester tester,
      {List<String> cards = const [], bool withMedia = false}) async {
    late Lauti lauti;
    await real(tester, () async {
      lauti = Lauti();
      // Load first: load() would drop a scan not yet saved to the DB.
      await lauti.currentSet.load();
      for (final id in cards) {
        h.nfc.attachCard(id);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      if (withMedia) {
        for (final c in lauti.currentSet.cards) {
          aLocalMedia(c.playlist, url: '/music/${c.cardId}.mp3');
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await pumpLauti(tester, LautiHome(lauti: lauti));
    return lauti;
  }

  Future<void> openDrawer(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
  }

  Future<void> goTo(WidgetTester tester, String page) async {
    await openDrawer(tester);
    await tester.tap(find.descendant(
        of: find.byType(NavigationDrawer), matching: find.text(page)));
    await tester.pumpAndSettle();
  }

  Finder appBarTitle(String title) =>
      find.descendant(of: find.byType(AppBar), matching: find.text(title));

  group('Feature: navigating the app', () {
    testWidgets('Scenario: starts on the Cards page', (tester) async {
      await givenHome(tester);

      expect(appBarTitle('Cards'), findsOneWidget);
      expect(find.text('Start Kids Mode'), findsOneWidget);
    });

    testWidgets('Scenario: the drawer reaches every page', (tester) async {
      await givenHome(tester);

      await goTo(tester, 'Sets');
      expect(appBarTitle('Sets'), findsOneWidget);
      await goTo(tester, 'History');
      expect(appBarTitle('History'), findsOneWidget);
      await goTo(tester, 'Settings');
      expect(appBarTitle('Settings'), findsOneWidget);
      await goTo(tester, 'Cards');
      expect(appBarTitle('Cards'), findsOneWidget);
    });

    testWidgets('Scenario: floating button and menu depend on the page',
        (tester) async {
      await givenHome(tester);
      expect(find.text('Start Kids Mode'), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);

      await goTo(tester, 'Sets');
      expect(find.text('Add'), findsOneWidget);
      expect(find.text('Start Kids Mode'), findsNothing);
      expect(find.byIcon(Icons.more_vert), findsNothing);

      await goTo(tester, 'History');
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byIcon(Icons.more_vert), findsNothing);
    });

    testWidgets('Scenario: selecting the current page again does nothing',
        (tester) async {
      await givenHome(tester);

      await goTo(tester, 'Cards');

      expect(appBarTitle('Cards'), findsOneWidget);
    });

    testWidgets('Scenario: the Sets Add speed dial offers create and import',
        (tester) async {
      await givenHome(tester);
      await goTo(tester, 'Sets');

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(find.text('Import Set'), findsOneWidget);
      expect(find.text('Create Set'), findsOneWidget);
    });

    testWidgets('Scenario: "move to cards" sends the user back to Cards',
        (tester) async {
      final lauti = await givenHome(tester);
      await goTo(tester, 'Sets');

      lauti.setOverview.requestSwitchToCards();
      await tester.pumpAndSettle();

      expect(appBarTitle('Cards'), findsOneWidget);
    });
  });

  group('Feature: inline product tour', () {
    testWidgets('Scenario: no cards yet → asks to hold an NFC card',
        (tester) async {
      await givenHome(tester);

      expect(find.textContaining('Hold an NFC tag'), findsOneWidget);
      expect(find.byKey(const ValueKey('tour-step-area')), findsOneWidget);
    });

    testWidgets('Scenario: a card without media → asks to add audio',
        (tester) async {
      await givenHome(tester, cards: ['card-1']);

      expect(find.textContaining('Card detected'), findsOneWidget);
      expect(find.byKey(const ValueKey('tour-step-area')), findsOneWidget);
    });

    testWidgets('Scenario: a card with media → suggests Kids Mode',
        (tester) async {
      await givenHome(tester, cards: ['card-1'], withMedia: true);

      expect(find.textContaining('All set'), findsOneWidget);
    });

    testWidgets('Scenario: empty playlist → asks to add audio', (tester) async {
      final lauti = await givenHome(tester, cards: ['card-1']);
      await pumpLauti(tester,
          PlaylistWidget(playlist: lauti.currentSet.cards.first.playlist));

      expect(find.textContaining('no audio yet'), findsOneWidget);
      expect(find.byKey(const ValueKey('tour-step-area')), findsOneWidget);
    });

    testWidgets('Scenario: playlist with media → go back, start Kids Mode',
        (tester) async {
      final lauti = await givenHome(tester, cards: ['card-1'], withMedia: true);
      await pumpLauti(tester,
          PlaylistWidget(playlist: lauti.currentSet.cards.first.playlist));

      expect(
          find.textContaining('go back and start Kids Mode'), findsOneWidget);
    });

    testWidgets('Scenario: starting Kids Mode completes the tour for good',
        (tester) async {
      final lauti = await givenHome(tester, cards: ['card-1'], withMedia: true);

      await tester.runAsync(() async {
        await tester.tap(find.text('Start Kids Mode'));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump();
      expect(OnboardingService.instance.kidsModeStarted, isTrue);

      lauti.setMode(LautiMode.parent);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tour-step-area')), findsNothing);
      expect(find.textContaining('All set'), findsNothing);
    });

    testWidgets('Scenario: after completion an empty screen shows the default',
        (tester) async {
      await tester.runAsync(OnboardingService.instance.markKidsModeStarted);
      await givenHome(tester);

      expect(find.textContaining('Hold an NFC tag'), findsOneWidget);
      expect(find.byKey(const ValueKey('tour-step-area')), findsNothing);
    });
  });

  group('Feature: saving cards as a set', () {
    Future<void> openSaveDialog(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save this set as…'));
      await tester.pumpAndSettle();
    }

    testWidgets(
        'Scenario: Kids Mode settings sit above the cards, not in the menu',
        (tester) async {
      final lauti = await givenHome(tester, cards: ['card-1']);
      final header = find.byKey(const ValueKey('kidsModeSettingsHeader'));
      final panel = find.byKey(const ValueKey('kidsModeSettingsPanel'));

      // Collapsed: a summary of what the child sees and the volume.
      expect(find.text('Controls'), findsOneWidget);
      expect(find.text('NFC cards'), findsOneWidget);
      expect(find.text('Volume'), findsOneWidget);
      expect(find.text('100 %'), findsOneWidget);
      final volumeLabel = find.byKey(const ValueKey('kidsModeVolumeLabel'));
      final volumeWidth = tester.getSize(volumeLabel).width;
      expect(panel, findsNothing);
      final cardTop = tester.getTopLeft(find.byType(LautiCardWidget)).dy;

      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(panel, findsOneWidget);
      expect(find.text('Kids pick cards from a list and get the audio buttons'),
          findsOneWidget);
      expect(tester.getTopLeft(find.byType(LautiCardWidget)).dy, cardTop,
          reason: 'the panel floats over the cards');

      for (final choice in [
        KidsModeControls.list,
        KidsModeControls.buttons,
        KidsModeControls.none,
      ]) {
        await real(tester, () async {
          await tester
              .tap(find.byKey(ValueKey('kidsModeControls-${choice.name}')));
        });
        await tester.pumpAndSettle();
        expect(lauti.currentSet.kidsModeControls, choice);
      }
      await real(tester, () async {
        await tester.tap(find.byKey(const ValueKey('kidsModeControls-list')));
      });
      await tester.pumpAndSettle();

      await real(tester, () async {
        await tester.tap(find.byType(Slider)); // centre ≈ 55 %
      });
      await tester.pumpAndSettle();
      expect(lauti.currentSet.maxVolume, closeTo(0.5, 0.11));

      // Tapping beside the panel closes it; the summary follows the changes.
      await tester.tapAt(tester.getBottomLeft(
              find.byKey(const ValueKey('kidsModeSettingsBarrier'))) +
          const Offset(10, -10));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(find.text('Screen'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^(50|60) %$')), findsOneWidget);
      expect(tester.getSize(volumeLabel).width, volumeWidth,
          reason: "the volume part keeps its width, so the row doesn't shift");

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(find.text('Save this set as…'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
    });

    testWidgets('Scenario: the open settings panel hides the floating button',
        (tester) async {
      await givenHome(tester, cards: ['card-1']);
      final fab = find.text('Start Kids Mode');
      expectFabVisible(tester, fab, true);

      final header = find.byKey(const ValueKey('kidsModeSettingsHeader'));
      await tester.tap(header);
      await tester.pumpAndSettle();
      expectFabVisible(tester, fab, false);

      await tester.tap(header);
      await tester.pumpAndSettle();
      expectFabVisible(tester, fab, true);

      // Tapping beside the panel closes it too.
      await tester.tap(header);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getBottomLeft(
              find.byKey(const ValueKey('kidsModeSettingsBarrier'))) +
          const Offset(10, -10));
      await tester.pumpAndSettle();
      expectFabVisible(tester, fab, true);
    });

    testWidgets('Scenario: the button is back after leaving with an open panel',
        (tester) async {
      await givenHome(tester, cards: ['card-1']);
      await tester.tap(find.byKey(const ValueKey('kidsModeSettingsHeader')));
      await tester.pumpAndSettle();

      await goTo(tester, 'Settings');
      await goTo(tester, 'Cards');
      expect(find.byKey(const ValueKey('kidsModeSettingsPanel')), findsNothing);
      expectFabVisible(tester, find.text('Start Kids Mode'), true);
    });

    testWidgets('Scenario: an empty set hides the Kids Mode settings',
        (tester) async {
      await givenHome(tester);

      expect(find.byType(KidsModeSettingsPanel), findsNothing);
    });

    testWidgets('Scenario: a new name copies the cards into a new set',
        (tester) async {
      final lauti = await givenHome(tester, cards: ['card-1']);

      // The dialog result continues in the zone of the tap that opened the menu.
      await real(tester, () async {
        await tester.tap(find.byIcon(Icons.more_vert));
      });
      await tester.pumpAndSettle();
      await real(tester, () async {
        await tester.tap(find.text('Save this set as…'));
      });
      await tester.pumpAndSettle();
      await real(tester, () {});
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Weekend');
      await tester.pumpAndSettle();
      await real(tester, () async {
        await tester.tap(find.text('Confirm'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pumpAndSettle();

      final copy = lauti.getOrCreateSet('Weekend');
      await real(tester, () async {
        await copy.load();
      });
      expect(copy.cards.map((c) => c.cardId), ['card-1']);
    });

    testWidgets('Scenario: Confirm is disabled for an empty name',
        (tester) async {
      await givenHome(tester);
      await openSaveDialog(tester);

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();

      final confirm =
          tester.widget<TextButton>(find.widgetWithText(TextButton, 'Confirm'));
      expect(confirm.onPressed, isNull);
    });

    testWidgets('Scenario: a name already in use is refused', (tester) async {
      late Lauti lauti;
      await real(tester, () {
        lauti = Lauti();
        lauti.setOverview.addSet('Bedtime');
      });
      await pumpLauti(tester, LautiHome(lauti: lauti));
      await openSaveDialog(tester);

      await tester.enterText(find.byType(TextField), 'Bedtime');
      await tester.pumpAndSettle();

      expect(find.textContaining('already exists'), findsOneWidget);
    });

    testWidgets('Scenario: cancel copies nothing', (tester) async {
      final lauti = await givenHome(tester, cards: ['card-1']);
      await openSaveDialog(tester);

      await tester.enterText(find.byType(TextField), 'Weekend');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(lauti.setOverview.sets, isEmpty);
    });
  });

  group('Feature: starting Kids Mode from the home page', () {
    testWidgets('Scenario: without cards a hint is shown instead',
        (tester) async {
      final lauti = await givenHome(tester);

      await tester.tap(find.text('Start Kids Mode'));
      await tester.pumpAndSettle();

      expect(find.textContaining("You don't have any cards"), findsWidgets);
      expect(lauti.mode, LautiMode.parent);
    });

    testWidgets('Scenario: cards without audio show a hint', (tester) async {
      final lauti = await givenHome(tester, cards: ['card-1']);

      await tester.tap(find.text('Start Kids Mode'));
      await tester.pumpAndSettle();

      expect(find.textContaining('None of your cards have audio yet'),
          findsOneWidget);
      expect(lauti.mode, LautiMode.parent);
    });

    testWidgets('Scenario: a playable set switches to the Kids Mode overlay',
        (tester) async {
      final lauti = await givenHome(tester, cards: ['card-1'], withMedia: true);

      await tester.runAsync(() async {
        await tester.tap(find.text('Start Kids Mode'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump();

      expect(lauti.mode, LautiMode.kid);
      expect(find.byType(KidsModeCard), findsOneWidget);

      await tester.runAsync(() async {
        lauti.setMode(LautiMode.parent);
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump();
      expect(find.byType(KidsModeCard), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });
}
