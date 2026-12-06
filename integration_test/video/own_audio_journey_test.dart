// Journey "Your audio" (website: own-audio): a parent connects Navidrome's
// public demo server, then a new card gets an audio file from the phone, a
// podcast that plays a random episode and a song from the music server; the
// items are put in order, and the card is set to shuffle. Needs internet.
// Recorded by `scripts/record_journey.sh own_audio`; the Motion Canvas
// scene is video/src/journeys/own_audio/.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_rss_sheet.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/navidrome/navidrome_search_sheet.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';

import 'video_harness.dart';

const newCard = '04:3b:7e:51';

/// What the user types and picks, per language. The podcast is found with
/// the sheet's online search (Podcast Index: needs network and the API key in
/// lib/podcast_search/podcast_index_credentials.dart), picked by the title
/// it shows there; [serverSearch] and [serverSong] are on Navidrome's demo
/// server.
typedef JourneyTexts = ({
  String song,
  String feedSearch,
  String feedTitle,
  String serverSearch,
  String serverSong,
});

const journeyTexts = <String, JourneyTexts>{
  'en': (
    song: 'Good Morning Song',
    feedSearch: 'Circle Round',
    feedTitle: 'Circle Round',
    serverSearch: 'rain',
    serverSong: 'Caught in the Rain',
  ),
  'de': (
    song: 'Guten-Morgen-Lied',
    feedSearch: 'Maus',
    feedTitle: 'Die Maus zum Hören',
    serverSearch: 'rain',
    serverSong: 'Caught in the Rain',
  ),
  'es': (
    song: 'Canción de buenos días',
    feedSearch: 'Increíbles',
    feedTitle: 'Cuentos Increíbles',
    serverSearch: 'rain',
    serverSong: 'Caught in the Rain',
  ),
  'fr': (
    song: 'Chanson du matin',
    feedSearch: 'Oli',
    feedTitle: 'Une histoire et... Oli',
    serverSearch: 'rain',
    serverSong: 'Caught in the Rain',
  ),
};

void main() {
  initVideoBinding();

  testWidgets('own audio journey', (tester) async {
    final texts = journeyTexts[videoLanguage] ??
        (throw TestFailure('No journeyTexts for "$videoLanguage"'));
    final l10n = lookupAppLocalizations(const Locale(videoLanguage));
    final j = VideoJourney(tester);
    await j.boot(demoSets: true, cardsFrom: 'car-trips');
    j.pickFilesInOrder([
      await j.demoTone(texts.song, notes: [523.25, 587.33, 659.25, 783.99]),
    ]);
    final add = find.text(l10n.buttonAdd);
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
        nav: true, after: const Duration(seconds: 2));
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
    await j.openPage('open_cards', l10n.cards);
    j.mark('card_intro');
    await j.hold(const Duration(seconds: 2));

    // ---- A new card
    await j.attachCard('scan_card', newCard,
        after: const Duration(milliseconds: 2500));
    await j.tap('open_card', find.byType(LautiCardWidget).first, nav: true,
        after: const Duration(seconds: 3));
    j.mark('sources');
    await j.hold(const Duration(seconds: 1));
    await j.tap('add_menu', add, after: const Duration(seconds: 8));

    // ---- An audio file from the phone
    await j.tap('pick_local', find.text(l10n.textLocal),
        after: const Duration(seconds: 6));

    // ---- A podcast, random episode
    await j.tap('add_podcast', add, after: const Duration(milliseconds: 900));
    await j.tap('pick_podcast', find.text(l10n.textRssFeedShort),
        after: const Duration(milliseconds: 1000));
    final sheet = find.byType(LautiRssSheet);
    await j.type(
        'search_feed',
        find.descendant(of: sheet, matching: find.byType(TextField)).first,
        texts.feedSearch,
        after: const Duration(milliseconds: 1000));
    await j.tap(
        'pick_feed',
        find.descendant(
            of: find.byType(ListTile), matching: find.text(texts.feedTitle)).first,
        after: const Duration(seconds: 2));
    await j.tap('random', find.text(l10n.textRandomShort),
        after: const Duration(seconds: 5));
    await j.tap(
        'confirm_podcast',
        find.descendant(
            of: find.byType(LautiSheetActions),
            matching: find.text(l10n.buttonAdd)),
        after: const Duration(seconds: 6));

    // ---- A song from the music server
    await j.tap('add_server', add, after: const Duration(milliseconds: 900));
    await j.tap('pick_server', find.text(l10n.textMusicServer),
        after: const Duration(milliseconds: 1000));
    await j.type(
        'search_server',
        find.descendant(
            of: find.byType(NavidromeSearchSheet),
            matching: find.byType(TextField)),
        texts.serverSearch,
        after: const Duration(seconds: 3));
    await j.tap(
        'pick_song',
        find.descendant(
            of: find.byType(ListTile), matching: find.text(texts.serverSong)),
        after: const Duration(seconds: 6));

    // ---- Order: the podcast first
    await j.drag('reorder', find.byIcon(Icons.drag_handle).last,
        const Offset(0, -90),
        after: const Duration(seconds: 5));

    // ---- Shuffle
    await j.tap('open_playback',
        find.byKey(const ValueKey('playlistSettingsHeader')),
        after: const Duration(seconds: 2));
    await j.tap('shuffle', find.byKey(const ValueKey('playlistSort-shuffle')),
        after: const Duration(seconds: 6));
    await j.tap('close_playback',
        find.byKey(const ValueKey('playlistSettingsHeader')),
        after: const Duration(seconds: 1));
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
