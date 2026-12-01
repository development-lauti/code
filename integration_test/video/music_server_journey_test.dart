// Journey "Music server" (website: own-audio): a parent connects Lauti to
// Navidrome's public demo server, keeps songs on the device, and puts a song
// from the server on a new card.
// Recorded by `scripts/record_journey.sh music_server`; the Motion Canvas
// scene is video/src/journeys/music_server/. Needs internet.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/navidrome/navidrome_search_sheet.dart';

import 'video_harness.dart';

const newCard = '04:c2:19:8d';

/// What the user types and picks, per language: a song on the demo server.
typedef JourneyTexts = ({String search, String song});

const journeyTexts = <String, JourneyTexts>{
  'en': (search: 'rain', song: 'Caught in the Rain'),
  'de': (search: 'rain', song: 'Caught in the Rain'),
};

void main() {
  initVideoBinding();

  testWidgets('music server journey', (tester) async {
    final texts = journeyTexts[videoLanguage] ??
        (throw TestFailure('No journeyTexts for "$videoLanguage"'));
    final l10n = lookupAppLocalizations(const Locale(videoLanguage));
    final j = VideoJourney(tester);
    await j.boot(demoSets: true, cardsFrom: 'car-trips');
    Finder field(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label);

    await j.show();
    j.mark('start');
    await j.hold(const Duration(seconds: 1));
    j.mark('intro');
    await j.hold(const Duration(seconds: 3));

    // ---- Settings → Music server
    await j.openPage('open_settings', l10n.extras);
    await j.tap('open_music_server', find.text(l10n.textMusicServer),
        after: const Duration(seconds: 4));
    await j.type('url', field(l10n.textNavidromeServer), navidromeDemo.url,
        perChar: const Duration(milliseconds: 70));
    await j.type('user', field(l10n.textNavidromeUsername),
        navidromeDemo.user);
    await j.type('password', field(l10n.textNavidromePassword),
        navidromeDemo.password);
    await j.unfocus();
    await j.tap('test', find.text(l10n.textNavidromeTest),
        after: const Duration(seconds: 6));
    await j.tap('keep_songs', find.byType(Switch),
        after: const Duration(seconds: 6));
    await j.tap('save', find.byKey(const ValueKey('music_server_save')),
        after: const Duration(seconds: 3));
    await j.back('back_settings');

    // ---- A new card with a song from the server
    await j.openPage('open_cards', l10n.cards);
    await j.attachCard('scan_card', newCard,
        after: const Duration(milliseconds: 2500));
    await j.tap('open_card', find.byType(LautiCardWidget).first,
        after: const Duration(seconds: 2));
    await j.tap('add', find.text(l10n.buttonAdd),
        after: const Duration(milliseconds: 900));
    await j.tap('pick_server', find.text(l10n.textMusicServer),
        after: const Duration(milliseconds: 1000));
    await j.type(
        'search',
        find.descendant(
            of: find.byType(NavidromeSearchSheet),
            matching: find.byType(TextField)),
        texts.search,
        after: const Duration(seconds: 3));
    await j.tap(
        'pick_song',
        find.descendant(
            of: find.byType(ListTile), matching: find.text(texts.song)),
        after: const Duration(seconds: 6));
    await j.back('back_card', after: const Duration(seconds: 1));
    j.mark('done');
    await j.hold(const Duration(seconds: 6));
    j.mark('end');
    await j.hold(const Duration(milliseconds: 1500));
    j.finish();

    await j.lauti.audio.stop();
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
