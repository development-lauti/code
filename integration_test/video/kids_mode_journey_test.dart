// Journey "Kids Mode": a new user scans two cards, gives one two local audio
// files and the other a podcast, sets a parent code and Kiosk Mode in
// Settings, starts Kids Mode and taps each card.
// Recorded by `scripts/record_journey.sh kids_mode` (LAUTI_VIDEO_LANG for
// other languages); the Motion Canvas scene is video/src/journeys/kids_mode/.
// Mark names must match that scene.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_rss_sheet.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';

import 'video_harness.dart';

const cardA = '04:6c:1a:22';
const cardB = '04:93:5e:b7';

/// What the user types and picks, per language. UI labels come from the
/// app's own translations. The podcast is found with the sheet's online
/// search (Podcast Index: needs network and the API key in
/// lib/podcast_search/podcast_index_credentials.dart); it is typed as
/// [feedSearch] and picked by [feedTitle], the title Podcast Index shows. `songs[0]` (card A shows its
/// name) and [feedTitle] must match `cards` in
/// `video/src/journeys/kids_mode/text.<lang>.json`.
typedef JourneyTexts = ({
  List<String> songs,
  String feedSearch,
  String feedTitle,
});

const journeyTexts = <String, JourneyTexts>{
  'en': (
    songs: ['Sunny Morning', 'Little Lullaby'],
    feedSearch: 'Circle Round',
    feedTitle: 'Circle Round',
  ),
  'de': (
    songs: ['Sonniger Morgen', 'Kleines Schlaflied'],
    feedSearch: 'Maus',
    feedTitle: 'Die Maus zum Hören',
  ),
  'es': (
    songs: ['Mañana soleada', 'Pequeña nana'],
    feedSearch: 'Increíbles',
    feedTitle: 'Cuentos Increíbles',
  ),
  'fr': (
    songs: ['Matin ensoleillé', 'Petite berceuse'],
    feedSearch: 'Oli',
    feedTitle: 'Une histoire et... Oli',
  ),
};

void main() {
  initVideoBinding();

  testWidgets('kids mode journey', (tester) async {
    final texts = journeyTexts[videoLanguage] ??
        (throw TestFailure('No journeyTexts for "$videoLanguage"'));
    final l10n = lookupAppLocalizations(const Locale(videoLanguage));
    final j = VideoJourney(tester);
    await j.boot(newUser: true);
    j.pickFilesInOrder([
      await j.demoTone(texts.songs[0], notes: [523.25, 659.25, 783.99, 659.25]),
      await j.demoTone(texts.songs[1], notes: [392.0, 329.63, 349.23, 293.66]),
    ]);

    final newestCard = find.byType(LautiCardWidget).first;
    final add = find.text(l10n.buttonAdd);

    await j.show();
    j.mark('start');
    await j.hold(const Duration(seconds: 1));
    j.mark('empty');
    await j.hold(const Duration(seconds: 4));

    // ---- Card A: two local audio files, then a name
    await j.attachCard('scan_card_a', cardA,
        after: const Duration(milliseconds: 2500));
    await j.tap('open_card_a', newestCard, nav: true,
        after: const Duration(milliseconds: 5600));
    await j.tap('add_a1', add, after: const Duration(milliseconds: 900));
    await j.tap('pick_local_a1', find.text(l10n.textLocal));
    await j.tap('add_a2', add, after: const Duration(milliseconds: 900));
    await j.tap('pick_local_a2', find.text(l10n.textLocal));
    // No title: the card shows its first song's name.
    await j.hold(const Duration(seconds: 4));
    await j.back('back_a');

    // ---- Card B: a podcast, found by typing into the podcast sheet
    await j.attachCard('scan_card_b', cardB,
        after: const Duration(milliseconds: 2500));
    await j.tap('open_card_b', newestCard, nav: true);
    await j.tap('add_b', add, after: const Duration(milliseconds: 900));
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
        after: const Duration(milliseconds: 1200));
    await j.tap(
        'confirm_podcast',
        find.descendant(
            of: find.byType(LautiSheetActions), matching: find.text(l10n.buttonAdd)),
        after: const Duration(milliseconds: 4700));
    await j.back('back_b', after: const Duration(milliseconds: 1500));
    j.mark('cards_ready');
    await j.hold(const Duration(seconds: 2));

    // ---- Before handing over: parent code and Kiosk Mode in Settings
    j.mark('safety');
    await j.hold(const Duration(seconds: 2));
    await j.openPage('open_settings', l10n.extras,
        after: const Duration(seconds: 2));
    await j.tap('open_password', find.text(l10n.titlePassword), nav: true,
        after: const Duration(seconds: 5));
    await j.tap('edit_code', find.text(l10n.buttonTextEdit),
        after: const Duration(milliseconds: 1500));
    // The harness's parent code, so enterParentCode works later.
    for (final (i, button) in parentCode.indexed) {
      await j.tap('set_code_${i + 1}',
          find.byKey(ValueKey('password_button_$button')),
          before: Duration.zero,
          after: const Duration(milliseconds: 900));
    }
    j.mark('code_saved');
    await j.hold(const Duration(milliseconds: 2500));
    await j.back('back_password');
    final kioskSwitch = find.descendant(
        of: find.ancestor(
            of: find.text(l10n.titleKioskMode), matching: find.byType(Row)),
        matching: find.byType(Switch));
    await j.tap('kiosk', kioskSwitch, after: const Duration(seconds: 6));
    await j.openPage('open_cards', l10n.cards,
        after: const Duration(seconds: 1));

    // ---- Kids Mode. The caption comes before the tap and stays a while
    // after it, so it can be read (see docs/VIDEOS.md, "Reading time").
    j.mark('step_3');
    await j.hold(const Duration(milliseconds: 3600));
    await j.tap('start_kids_mode', find.text(l10n.startKidsMode), nav: true,
        after: const Duration(seconds: 3));
    j.mark('kids_black');
    await j.hold(const Duration(seconds: 7));

    await j.attachCard('tap_card_a', cardA,
        after: const Duration(milliseconds: 9800));
    await j.attachCard('tap_card_b', cardB,
        after: const Duration(seconds: 5));

    // ---- Back to the parent area with the 4-button code
    j.mark('unlock');
    await j.hold(const Duration(seconds: 5));
    await j.enterParentCode('code');
    await j.waitFor(find.text(l10n.startKidsMode));
    j.mark('parent_again');
    await j.hold(const Duration(seconds: 4));
    j.mark('end');
    // Clean frames for the phone's fade-out after `end`; record_journey.sh
    // cuts the clip 1 s after it, before "Test finished." shows.
    await j.hold(const Duration(milliseconds: 1500));
    j.finish();

    // Silence before the app is torn down.
    await j.lauti.audio.stop();
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
