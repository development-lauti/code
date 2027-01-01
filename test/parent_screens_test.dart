import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/card_id_settings.dart';
import 'package:lauti/features.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/pages/lauti_card_page.dart';

import 'support/builders.dart';
import 'support/fab_visibility.dart';
import 'support/fakes.dart';
import 'support/harness.dart';
import 'support/pump_app.dart';

void main() {
  final h = useLautiHarness(password: true);
  // Recorder is switched off in the app; these tests cover it switched on.
  setUp(() => Features.recorder = true);
  tearDown(() => Features.recorder = false);

  /// Domain code talks to SQLite on real isolates, which never completes under
  /// the fake clock of `testWidgets` — run anything that saves via `runAsync`.
  Future<void> real(WidgetTester tester, FutureOr<void> Function() body) async {
    await tester.runAsync(() async {
      await body();
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
  }

  Future<Lauti> givenLauti(WidgetTester tester,
      {List<String> cards = const []}) async {
    late Lauti lauti;
    await real(tester, () async {
      lauti = Lauti();
      // Load before scanning, as the app does at startup: load() replaces the
      // card list with the DB's, which would drop a scan not yet saved.
      await lauti.currentSet.load();
      for (final id in cards) {
        h.nfc.attachCard(id);
        // Playlist ids are millisecond timestamps; space scans apart.
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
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

    /// One card named Bedtime with two tracks, at set volume 0.4.
    Future<Lauti> givenCardWithMedia(WidgetTester tester) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await real(tester, () {
        final p = lauti.currentSet.cards.first.playlist;
        aLocalMedia(p, url: '/music/a.mp3');
        aLocalMedia(p, url: '/music/b.mp3');
        p.name = 'Bedtime';
        lauti.currentSet.setMaxVolume(0.4);
      });
      await pumpLauti(tester, LautiCardPage(lauti: lauti));
      return lauti;
    }

    testWidgets('Scenario: a card with media shows its name and track count',
        (tester) async {
      await givenCardWithMedia(tester);

      expect(find.text('Bedtime'), findsOneWidget);
      // FakeLautiAudio reports 1 s per file.
      expect(find.text('00:02 · 2 tracks'), findsOneWidget);
      expect(find.byType(VerticalDivider), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    });

    testWidgets('Scenario: a playing card shows the play indicator',
        (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      await givenCardWithMedia(tester);
      expect(find.byType(PlayingIndicator), findsNothing);

      await tester.tap(find.text('Bedtime'));
      await tester.pumpAndSettle();
      expect(find.byType(PlayingIndicator), findsOneWidget);

      // Stopped, paused or finished.
      audio.nowPlaying.value = null;
      await tester.pumpAndSettle();
      expect(find.byType(PlayingIndicator), findsNothing);
    });

    testWidgets('Scenario: the card ID is hidden by default', (tester) async {
      await givenCardWithMedia(tester);

      expect(find.byIcon(Icons.cookie_outlined), findsNothing);
      expect(find.byKey(const ValueKey('card-id-card-1')), findsNothing);
      expect(find.textContaining(shortCardId('card-1')), findsNothing);
    });

    testWidgets(
        'Scenario: with "Show card ID" on, the row shows the ID before its details',
        (tester) async {
      addTearDown(() => CardIdSettings.visible.value = false);
      await givenCardWithMedia(tester);

      await real(tester, () => CardIdSettings.setVisible(true));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.cookie_outlined), findsOneWidget);
      expect(find.text(' ${shortCardId('card-1')} · 00:02 · 2 tracks'),
          findsOneWidget);

      await real(tester, () => CardIdSettings.setVisible(false));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.cookie_outlined), findsNothing);
      expect(find.text('00:02 · 2 tracks'), findsOneWidget);
    });

    testWidgets('Scenario: an empty card shows the ID too', (tester) async {
      addTearDown(() => CardIdSettings.visible.value = false);
      CardIdSettings.visible.value = true;
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      expect(find.byKey(const ValueKey('card-id-card-1')), findsOneWidget);
      expect(find.text(' ${shortCardId('card-1')}'), findsOneWidget);
      expect(find.textContaining('00:00'), findsNothing);
    });

    testWidgets(
        'Scenario: tapping a card with media plays it at the set volume',
        (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      await givenCardWithMedia(tester);

      await tester.tap(find.text('Bedtime'));
      await tester.pumpAndSettle();

      expect(audio.playPlaylistCalls, 1);
      expect(audio.lastVolume, 0.4);
      expect(find.byType(PlaylistWidget), findsNothing);
    });

    testWidgets(
        'Scenario: tapping the playing card plings; a quick second tap '
        'restarts it', (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      await givenCardWithMedia(tester);

      await tester.tap(find.text('Bedtime'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bedtime'));
      await tester.pumpAndSettle();
      expect(audio.playPlaylistCalls, 1);
      expect(audio.playPlingCalls, 1);

      await tester.tap(find.text('Bedtime'));
      await tester.pumpAndSettle();
      expect(audio.playPlaylistCalls, 2);
      expect(audio.lastFromStart, isTrue);
    });

    testWidgets('Scenario: the chevron area opens the playlist without playing',
        (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      await givenCardWithMedia(tester);

      await tester.tap(find.byKey(const ValueKey('card-open-card-1')));
      await tester.pumpAndSettle();

      expect(find.byType(PlaylistWidget), findsOneWidget);
      expect(audio.playPlaylistCalls, 0);
    });

    testWidgets('Scenario: swiping a card right does not play it',
        (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      await givenCardWithMedia(tester);

      await tester.drag(find.byType(LautiCardWidget), const Offset(200, 0));
      await tester.pumpAndSettle();

      expect(audio.playPlaylistCalls, 0);
    });

    testWidgets('Scenario: a card with a single track shows only its length',
        (tester) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await real(tester, () {
        final p = lauti.currentSet.cards.first.playlist;
        aLocalMedia(p, url: '/music/a.mp3');
        p.name = 'Bedtime';
      });
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      expect(find.text('Bedtime'), findsOneWidget);
      expect(find.text('00:01'), findsOneWidget);
      expect(find.textContaining('track'), findsNothing);
    });

    testWidgets('Scenario: an empty card shows no length', (tester) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      expect(find.textContaining('00:00'), findsNothing);
    });

    testWidgets('Scenario: a card with a single podcast shows "Podcast"',
        (tester) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await real(tester, () {
        final p = lauti.currentSet.cards.first.playlist;
        p.createMedia().setRssForTest('');
        p.name = 'News';
      });
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      expect(find.text('Podcast'), findsOneWidget);
      expect(find.text('00:00'), findsNothing);
    });

    testWidgets('Scenario: a card with a single podcast shows its play option',
        (tester) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await real(tester, () {
        final p = lauti.currentSet.cards.first.playlist;
        p.createMedia()
          ..setRssForTest('')
          ..rssOption = LautiRssOption.random;
        p.name = 'News';
      });
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      expect(find.byIcon(Icons.casino), findsOneWidget);
    });

    testWidgets(
        'Scenario: a podcast mixed with other media shows no option icon',
        (tester) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await real(tester, () {
        final p = lauti.currentSet.cards.first.playlist;
        p.createMedia()
          ..setRssForTest('')
          ..rssOption = LautiRssOption.random;
        aLocalMedia(p, url: '/music/a.mp3');
        p.name = 'Mixed';
      });
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      expect(find.byIcon(Icons.casino), findsNothing);
    });

    testWidgets(
        'Scenario: a playlist with a podcast shows only the track count',
        (tester) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await real(tester, () {
        final p = lauti.currentSet.cards.first.playlist;
        p.createMedia().setRssForTest('');
        aLocalMedia(p, url: '/music/a.mp3');
        p.name = 'Mixed';
      });
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      expect(find.text('2 tracks'), findsOneWidget);
    });

    testWidgets('Scenario: tapping an empty card opens its playlist',
        (tester) async {
      final lauti = await givenLauti(tester, cards: ['card-1']);
      await pumpLauti(tester, LautiCardPage(lauti: lauti));
      expect(find.byType(VerticalDivider), findsNothing);

      await tester.tap(find.text('Tap to assign media.'));
      await tester.pumpAndSettle();

      expect(find.byType(PlaylistWidget), findsOneWidget);
    });

    testWidgets('Scenario: no NFC reader → a notice is shown', (tester) async {
      h.nfc.available = false;
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      expect(
          find.textContaining("NFC isn't available on this device"),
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

    testWidgets(
        'Scenario: the divider lines up with the open trash box and the '
        'chevron sits centred between them and the edge', (tester) async {
      await givenCardWithMedia(tester);
      final row = tester.getRect(find.byType(LautiCardWidget));
      final line = tester.getRect(find.byType(VerticalDivider));
      final chevron = tester.getRect(find.byType(RowChevron));

      await swipeLeft(tester, find.byType(LautiCardWidget));
      final trash = tester.getRect(find
          .ancestor(
              of: find.byIcon(Icons.delete), matching: find.byType(Container))
          .first);

      expect(line.left, moreOrLessEquals(trash.left));
      expect(chevron.center.dx,
          moreOrLessEquals((line.center.dx + row.right) / 2, epsilon: 0.5));
    });

    Finder rowOf(String cardId) => find.ancestor(
        of: find.byKey(ValueKey('card-open-$cardId')),
        matching: find.byType(LautiCardWidget));

    double chevronOpacity(WidgetTester tester, String cardId) => tester
        .widget<AnimatedOpacity>(find.ancestor(
            of: find.byKey(ValueKey('card-open-$cardId')),
            matching: find.byType(AnimatedOpacity)))
        .opacity;

    testWidgets(
        'Scenario: a revealed trash box fades its row\'s line and chevron and '
        'blocks taps on all cards until a tap elsewhere closes it',
        (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      final lauti = await givenLauti(tester, cards: ['card-1', 'card-2']);
      await real(tester, () {
        final p = lauti.currentSet.cards
            .firstWhere((c) => c.cardId == 'card-1')
            .playlist;
        aLocalMedia(p, url: '/music/a.mp3');
        p.name = 'Bedtime';
      });
      await pumpLauti(tester, LautiCardPage(lauti: lauti));
      expect(chevronOpacity(tester, 'card-2'), 1);

      await swipeLeft(tester, rowOf('card-2'));
      expect(chevronOpacity(tester, 'card-2'), 0);
      expect(chevronOpacity(tester, 'card-1'), 1);

      // The open row's own chevron doesn't navigate; the tap closes the box.
      await tester.tap(find.byKey(const ValueKey('card-open-card-2')),
          warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(PlaylistWidget), findsNothing);
      expect(chevronOpacity(tester, 'card-2'), 1);

      // Another card doesn't play while a box is open; the tap closes it.
      await swipeLeft(tester, rowOf('card-2'));
      await tester.tap(find.text('Bedtime'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(audio.playPlaylistCalls, 0);
      expect(chevronOpacity(tester, 'card-2'), 1);

      // Closed again: taps work as usual.
      await tester.tap(find.text('Bedtime'));
      await tester.pumpAndSettle();
      expect(audio.playPlaylistCalls, 1);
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

    testWidgets(
        'Scenario: podcast rows show whether they play latest or random',
        (tester) async {
      await givenEditor(tester, seed: (p) {
        p.createMedia()
          ..setRssForTest('')
          ..rssOption = LautiRssOption.latest;
        p.createMedia()
          ..setRssForTest('')
          ..rssOption = LautiRssOption.random;
      });

      expect(find.byIcon(Icons.new_releases), findsOneWidget);
      expect(find.byIcon(Icons.casino), findsOneWidget);
      expect(find.text('latest'), findsNothing);
    });

    testWidgets('Scenario: a renamed title is kept without pressing Enter',
        (tester) async {
      final playlist = await givenEditor(tester);

      await tester.enterText(find.byType(TextField), 'Bedtime');
      await tester.pump();
      // Leaving the page saves the title without Enter or focus change.
      await tester.pumpWidget(const SizedBox());

      expect(playlist.name, 'Bedtime');
    });

    testWidgets('Scenario: a renamed title is saved when the field loses focus',
        (tester) async {
      final playlist = await givenEditor(tester);

      await tester.enterText(find.byType(TextField), 'Morning');
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();

      expect(playlist.name, 'Morning');
    });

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

    testWidgets('Scenario: with the Recorder switched off, it is not offered',
        (tester) async {
      Features.recorder = false;
      await givenEditor(tester);
      await openSpeedDial(tester);

      expect(find.text('Local audio file'), findsOneWidget);
      expect(find.text('Recorder'), findsNothing);
      expect(find.byIcon(Icons.mic), findsNothing);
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

    testWidgets('Scenario: item rows show type and length as plain text',
        (tester) async {
      await givenEditor(tester, seed: (p) {
        aLocalMedia(p, url: '/music/a.mp3', name: 'Local');
        aSubsonicMedia(p);
        anRssMedia(p, coverArtId: '');
      });
      await real(tester, () {});
      await tester.pumpAndSettle();

      // FakeLautiAudio reports 1 s per local file.
      expect(find.text('00:01 · mp3'), findsOneWidget);
      expect(find.text('00:00 · Subsonic'), findsOneWidget);
      expect(find.text('Podcast'), findsOneWidget);
      // The Subsonic download indicator follows its own separator.
      expect(find.text(' · '), findsOneWidget);
      expect(find.byIcon(Icons.cloud_outlined), findsOneWidget);
      expect(find.byIcon(Icons.audiotrack), findsNothing);
      expect(find.byIcon(Icons.access_time), findsNothing);
    });

    testWidgets('Scenario: an empty Record slot says it is not yet recorded',
        (tester) async {
      await givenEditor(tester, seed: (p) => aRecordPlaceholder(p));

      expect(find.text('Not recorded yet · rec'), findsOneWidget);
      expect(find.byIcon(Icons.mic), findsNothing);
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

    Future<LautiPlaylist> givenTwoItems(WidgetTester tester) =>
        givenEditor(tester, seed: (p) {
          aLocalMedia(p, url: '/music/a.mp3', name: 'Alpha');
          aLocalMedia(p, url: '/music/b.mp3', name: 'Beta');
        });

    testWidgets('Scenario: tapping an item plays the playlist from it',
        (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      final playlist = await givenTwoItems(tester);

      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();

      expect(audio.playPlaylistCalls, 1);
      expect(audio.lastPlaylist, same(playlist));
      expect(audio.lastStartMedia, same(playlist.media[1]));
      expect(audio.lastVolume, playlist.card.set.maxVolume);
    });

    testWidgets('Scenario: only the playing item shows the play indicator',
        (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      final playlist = await givenTwoItems(tester);
      expect(find.byType(PlayingIndicator), findsNothing);

      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      Finder indicatorIn(String name) => find.descendant(
          of: find.ancestor(
              of: find.text(name), matching: find.byType(LautiMediaWidget)),
          matching: find.byType(PlayingIndicator));
      expect(indicatorIn('Beta'), findsOneWidget);
      expect(indicatorIn('Alpha'), findsNothing);

      // The next track starts.
      audio.nowPlaying.value =
          (playlistId: playlist.playlistId, mediaId: playlist.media[0].mediaId);
      await tester.pumpAndSettle();
      expect(indicatorIn('Alpha'), findsOneWidget);
      expect(indicatorIn('Beta'), findsNothing);

      audio.nowPlaying.value = null;
      await tester.pumpAndSettle();
      expect(find.byType(PlayingIndicator), findsNothing);
    });

    testWidgets('Scenario: swiping an item right does not play it',
        (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      await givenTwoItems(tester);

      await tester.drag(
          find.byType(LautiMediaWidget).first, const Offset(200, 0));
      await tester.pumpAndSettle();

      expect(audio.playPlaylistCalls, 0);
      expect(find.byIcon(Icons.play_arrow), findsNothing);
    });

    testWidgets('Scenario: long press and drag moves an item', (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      final playlist = await givenTwoItems(tester);

      final gesture =
          await tester.startGesture(tester.getCenter(find.text('Alpha')));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, 15));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      // Let the position writes reach the database.
      await real(tester, () {});

      expect(playlist.media.map((m) => m.name), ['Beta', 'Alpha']);
      expect(audio.playPlaylistCalls, 0);
    });

    testWidgets('Scenario: a tap while the trash box is open only closes it',
        (tester) async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      final playlist = await givenTwoItems(tester);

      await swipeLeft(tester, find.byType(LautiMediaWidget).first);
      expect(find.byIcon(Icons.delete), findsWidgets);
      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(audio.playPlaylistCalls, 0);
      expect(playlist.media, hasLength(2));

      await tester.tap(find.text('Beta'));
      await tester.pumpAndSettle();
      expect(audio.playPlaylistCalls, 1);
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

    testWidgets('Scenario: the playlist page has no overflow menu',
        (tester) async {
      await givenEditor(tester, seed: (p) => aLocalMedia(p));
      expect(find.byIcon(Icons.more_vert), findsNothing);
      expect(
          find.byKey(const ValueKey('playlistSettingsHeader')), findsOneWidget);
    });

    testWidgets('Scenario: the open settings panel hides the floating button',
        (tester) async {
      await givenEditor(tester, seed: (p) => aLocalMedia(p));
      final fab = find.byIcon(Icons.add);
      expectFabVisible(tester, fab, true);

      final header = find.byKey(const ValueKey('playlistSettingsHeader'));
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
              find.byKey(const ValueKey('playlistSettingsBarrier'))) +
          const Offset(10, -10));
      await tester.pumpAndSettle();
      expectFabVisible(tester, fab, true);
    });

    testWidgets('Scenario: the open panel survives the last item going away',
        (tester) async {
      final playlist = await givenEditor(tester, seed: (p) => aLocalMedia(p));
      await tester.tap(find.byKey(const ValueKey('playlistSettingsHeader')));
      await tester.pumpAndSettle();
      expectFabVisible(tester, find.byIcon(Icons.add), false);

      // E.g. a sync removes the last item.
      await real(tester, () => playlist.deleteMedia(playlist.media.first));
      await tester.pumpAndSettle();
      // The panel stays for the card type, without the playback settings.
      expect(find.byKey(const ValueKey('playlistSummarySort')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('playlistSettingsHeader')));
      await tester.pumpAndSettle();
      expectFabVisible(tester, find.byIcon(Icons.add), true);
    });

    testWidgets('Scenario: an empty playlist hides the playback settings',
        (tester) async {
      await givenEditor(tester);
      expect(find.byKey(const ValueKey('playlistSummaryType')), findsOneWidget);
      expect(find.byKey(const ValueKey('playlistSummarySort')), findsNothing);
    });

    testWidgets('Scenario: a Record slot hides the playback settings',
        (tester) async {
      await givenEditor(tester, seed: (p) => aRecordPlaceholder(p));
      expect(find.byKey(const ValueKey('playlistSummaryType')), findsOneWidget);
      expect(find.byKey(const ValueKey('playlistSummarySort')), findsNothing);
    });

    testWidgets('Scenario: the playback panel sets order, repeat and resume',
        (tester) async {
      final playlist = await givenEditor(tester, seed: (p) => aLocalMedia(p));
      // Collapsed: a heading over icon and short text for each value.
      Finder summaryIcon(String key, IconData icon) => find.descendant(
          of: find.byKey(ValueKey(key)), matching: find.byIcon(icon));
      Finder summaryText(String key, String text) => find.descendant(
          of: find.byKey(ValueKey(key)), matching: find.text(text));
      expect(summaryIcon('playlistSummarySort', Icons.format_list_numbered),
          findsOneWidget);
      expect(summaryText('playlistSummarySort', 'Order'), findsOneWidget);
      expect(summaryText('playlistSummarySort', 'In order'), findsOneWidget);
      expect(summaryIcon('playlistSummaryRepeat', Icons.trending_flat),
          findsOneWidget);
      expect(summaryText('playlistSummaryRepeat', 'Repeat'), findsOneWidget);
      expect(summaryText('playlistSummaryRepeat', 'Off'), findsOneWidget);
      expect(summaryText('playlistSummaryResume', 'Resume'), findsOneWidget);
      expect(summaryText('playlistSummaryResume', 'Off'), findsOneWidget);
      expect(summaryIcon('playlistSummaryResume', Icons.bookmark_border),
          findsOneWidget);
      Rect iconRect(String key, IconData icon) =>
          tester.getRect(summaryIcon(key, icon));
      final repeatIconOff =
          iconRect('playlistSummaryRepeat', Icons.trending_flat);
      final resumeIconOff =
          iconRect('playlistSummaryResume', Icons.bookmark_border);

      await tester.tap(find.byKey(const ValueKey('playlistSettingsHeader')));
      await tester.pumpAndSettle();
      // The open panel's groups have the same headings as the header.
      Finder inPanel(String text) => find.descendant(
          of: find.byKey(const ValueKey('playlistSettingsPanel')),
          matching: find.text(text));
      expect(inPanel('Order'), findsOneWidget);
      expect(inPanel('Repeat'), findsWidgets); // heading and the option
      expect(inPanel('Resume'), findsOneWidget);
      // The panel scrolls when it doesn't fit the screen.
      final shuffle = find.byKey(const ValueKey('playlistSort-shuffle'));
      await tester.ensureVisible(shuffle);
      await tester.pumpAndSettle();
      await real(tester, () => tester.tap(shuffle));
      final repeatTile = find.byKey(const ValueKey('playlistRepeat-repeat'));
      await tester.ensureVisible(repeatTile);
      await tester.pumpAndSettle();
      await real(tester, () => tester.tap(repeatTile));
      final resume = find.byKey(const ValueKey('playlistResumeSwitch'));
      await tester.ensureVisible(resume);
      await tester.pumpAndSettle();
      await real(tester, () => tester.tap(resume));
      await tester.pumpAndSettle();

      expect(playlist.sort.name, 'shuffle');
      expect(playlist.repeat.name, 'repeat');
      expect(playlist.resumeEnabled, isTrue);

      // Tapping the list behind the panel closes it; the header shows the
      // new values.
      final barrier =
          tester.getRect(find.byKey(const ValueKey('playlistSettingsBarrier')));
      await tester.tapAt(barrier.bottomCenter - const Offset(0, 10));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('playlistSettingsPanel')), findsNothing);
      expect(summaryIcon('playlistSummarySort', Icons.shuffle), findsOneWidget);
      expect(summaryText('playlistSummarySort', 'Shuffle'), findsOneWidget);
      expect(
          summaryIcon('playlistSummaryRepeat', Icons.repeat), findsOneWidget);
      expect(summaryText('playlistSummaryRepeat', 'On'), findsOneWidget);
      expect(summaryText('playlistSummaryResume', 'On'), findsOneWidget);
      expect(summaryIcon('playlistSummaryResume', Icons.bookmark_added),
          findsOneWidget);
      // The icons stay in place when the values change.
      expect(iconRect('playlistSummaryRepeat', Icons.repeat), repeatIconOff);
      expect(iconRect('playlistSummaryResume', Icons.bookmark_added),
          resumeIconOff);
    });
  });
}
