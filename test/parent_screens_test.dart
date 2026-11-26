import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/pages/lauti_card_page.dart';

import 'support/builders.dart';
import 'support/fakes.dart';
import 'support/harness.dart';
import 'support/pump_app.dart';

void main() {
  final h = useLautiHarness(password: true);

  /// Domain code talks to SQLite on real isolates, which never completes under
  /// the fake clock of `testWidgets` — run anything that saves via `runAsync`.
  Future<void> real(WidgetTester tester, FutureOr<void> Function() body) async {
    await tester.runAsync(() async {
      await body();
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
  }

  Future<Lauti> givenLauti(WidgetTester tester, {List<String> cards = const []}) async {
    late Lauti lauti;
    await real(tester, () async {
      lauti = Lauti();
      for (final id in cards) {
        h.nfc.attachCard(id);
        // Playlist ids are millisecond timestamps; space scans apart.
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await lauti.currentSet.load();
    });
    return lauti;
  }

  Future<void> swipeLeft(WidgetTester tester, Finder row) async {
    await tester.drag(row, const Offset(-200, 0));
    await tester.pumpAndSettle();
  }

  group('Feature: Cards page', () {
    testWidgets('Scenario: a set without cards explains how to scan one',
        (tester) async {
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      expect(find.textContaining("You don't have any cards in this set"),
          findsOneWidget);
      expect(find.byType(LautiCardWidget), findsNothing);
    });

    testWidgets('Scenario: a scanned card shows up and invites assigning media',
        (tester) async {
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      await real(tester, () => h.nfc.attachCard('card-1'));
      await tester.pumpAndSettle();

      expect(find.byType(LautiCardWidget), findsOneWidget);
      expect(find.text('Tap to assign media.'), findsOneWidget);
    });

    testWidgets('Scenario: a card with media shows its playlist name and count',
        (tester) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await real(tester, () {
        final p = lauti.currentSet.cards.first.playlist;
        aLocalMedia(p, url: '/music/a.mp3');
        aLocalMedia(p, url: '/music/b.mp3');
        p.name = 'Bedtime';
      });
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      expect(find.text('Bedtime'), findsOneWidget);
      expect(find.text(' 2'), findsOneWidget);
    });

    testWidgets('Scenario: no NFC reader → a notice is shown', (tester) async {
      h.nfc.available = false;
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      expect(find.text("This device has no NFC reader, so cards can't be scanned."),
          findsOneWidget);
    });

    testWidgets('Scenario: NFC available → no notice', (tester) async {
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiCardPage(lauti: lauti));
      expect(find.byType(LautiStatusBanner), findsNothing);
    });

    testWidgets('Scenario: swipe to delete, then Undo keeps the card',
        (tester) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      await swipeLeft(tester, find.byType(LautiCardWidget));
      await tester.tap(find.byIcon(Icons.delete));
      await tester.pumpAndSettle();
      expect(find.text('Card deleted'), findsOneWidget);
      expect(find.byType(LautiCardWidget), findsNothing);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.byType(LautiCardWidget), findsOneWidget);
      expect(lauti.currentSet.cards, hasLength(1));
    });

    testWidgets('Scenario: swipe to delete without Undo removes the card',
        (tester) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      await swipeLeft(tester, find.byType(LautiCardWidget));
      await tester.tap(find.byIcon(Icons.delete));
      await tester.pumpAndSettle(); // snackbar slides in
      await tester.pump(const Duration(seconds: 3)); // ...and times out
      await tester.pumpAndSettle();

      expect(lauti.currentSet.cards, isEmpty);
      expect(find.byType(LautiCardWidget), findsNothing);
    });

    testWidgets('Scenario: swiping right plays the card at the set volume',
        (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await real(tester, () => lauti.currentSet.setMaxVolume(0.4));
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      await tester.drag(find.byType(LautiCardWidget), const Offset(200, 0));
      await tester.pumpAndSettle();

      expect(audio.playPlaylistCalls, 1);
      expect(audio.lastVolume, 0.4);
    });
  });

  group('Feature: playlist editor', () {
    Future<LautiPlaylist> givenEditor(WidgetTester tester,
        {void Function(LautiPlaylist)? seed}) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      final playlist = lauti.currentSet.cards.first.playlist;
      if (seed != null) await real(tester, () => seed(playlist));
      await pumpLauti(tester, PlaylistWidget(playlist: playlist));
      return playlist;
    }

    Future<void> openSpeedDial(WidgetTester tester) async {
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
    }

    testWidgets('Scenario: the speed dial offers local, podcast and record',
        (tester) async {
      await givenEditor(tester);
      await openSpeedDial(tester);

      expect(find.text('Local audio file'), findsOneWidget);
      expect(find.text('Recorder'), findsOneWidget);
      expect(find.byIcon(Icons.rss_feed), findsOneWidget);
      // Music server is only offered once a connection has worked.
      expect(find.byIcon(Icons.queue_music), findsNothing);
    });

    testWidgets('Scenario: adding a Record slot to an empty playlist',
        (tester) async {
      final playlist = await givenEditor(tester);
      await openSpeedDial(tester);
      await tester.tap(find.text('Recorder'));
      await real(tester, () {});
      await tester.pumpAndSettle();

      expect(playlist.media, hasLength(1));
      expect(find.byType(LautiMediaWidget), findsOneWidget);
    });

    testWidgets('Scenario: Record needs microphone permission', (tester) async {
      h.recorder.permissionGranted = false;
      final playlist = await givenEditor(tester);
      await openSpeedDial(tester);
      await tester.tap(find.text('Recorder'));
      await real(tester, () {});
      await tester.pumpAndSettle();

      expect(playlist.media, isEmpty);
      expect(find.text('Microphone permission is required to record'),
          findsOneWidget);
    });

    testWidgets('Scenario: Record is refused when the playlist has items',
        (tester) async {
      final playlist = await givenEditor(tester, seed: (p) => aLocalMedia(p));
      await openSpeedDial(tester);
      await tester.tap(find.text('Recorder'));
      await tester.pumpAndSettle();

      expect(playlist.media, hasLength(1));
      expect(
          find.text(
              'The recorder can only be used when there are no other items in the playlist.'),
          findsOneWidget);
    });

    testWidgets('Scenario: other items are refused when a Record slot exists',
        (tester) async {
      final playlist =
          await givenEditor(tester, seed: (p) => aRecordPlaceholder(p));
      await openSpeedDial(tester);
      await tester.tap(find.text('Local audio file'));
      await tester.pumpAndSettle();

      expect(playlist.media, hasLength(1));
      expect(
          find.text(
              "A recorder card can't hold other items. Remove the recording first."),
          findsOneWidget);
    });

    testWidgets('Scenario: removing an item with swipe, Undo restores it',
        (tester) async {
      final playlist = await givenEditor(tester, seed: (p) {
        aLocalMedia(p, url: '/music/a.mp3', name: 'Alpha');
        aLocalMedia(p, url: '/music/b.mp3', name: 'Beta');
      });
      expect(find.byType(LautiMediaWidget), findsNWidgets(2));

      await swipeLeft(tester, find.byType(LautiMediaWidget).first);
      await tester.tap(find.byIcon(Icons.delete).first);
      await tester.pumpAndSettle();
      expect(find.byType(LautiMediaWidget), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.byType(LautiMediaWidget), findsNWidgets(2));
      expect(playlist.media, hasLength(2));
    });

    testWidgets('Scenario: the overflow menu toggles shuffle', (tester) async {
      final playlist = await givenEditor(tester);
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await real(tester, () => tester.tap(find.byType(Checkbox)));
      await tester.pumpAndSettle();

      expect(playlist.sort.name, 'shuffle');
    });
  });
}
