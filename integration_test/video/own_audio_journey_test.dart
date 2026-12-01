// Journey "Your audio" (website: own-audio): a new card gets an audio file
// from the phone and a podcast that plays a random episode, the two are put
// in order, and the card is set to shuffle.
// Recorded by `scripts/record_journey.sh own_audio`; the Motion Canvas
// scene is video/src/journeys/own_audio/.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_rss_sheet.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';

import 'video_harness.dart';

const newCard = '04:3b:7e:51';

/// What the user types and picks, per language. The podcast is a built-in
/// feed of that language (lib/storage/default_feeds.dart).
typedef JourneyTexts = ({
  String song,
  String feedSearch,
  String feedTitle,
});

const journeyTexts = <String, JourneyTexts>{
  'en': (
    song: 'Good Morning Song',
    feedSearch: 'Circle',
    feedTitle: 'Circle Round',
  ),
  'de': (
    song: 'Guten-Morgen-Lied',
    feedSearch: 'Maus',
    feedTitle: 'Die Maus zum Hören',
  ),
};

void main() {
  initVideoBinding();

  testWidgets('own audio journey', (tester) async {
    final texts = journeyTexts[videoLanguage] ??
        (throw TestFailure('No journeyTexts for "$videoLanguage"'));
    final l10n = lookupAppLocalizations(const Locale(videoLanguage));
    final j = VideoJourney(tester);
    // The music server is preset, so Add lists all four kinds of audio.
    await j.boot(demoSets: true, cardsFrom: 'car-trips', musicServer: true);
    j.pickFilesInOrder([
      await j.demoTone(texts.song, notes: [523.25, 587.33, 659.25, 783.99]),
    ]);
    final add = find.text(l10n.buttonAdd);

    await j.show();
    j.mark('start');
    await j.hold(const Duration(seconds: 1));
    j.mark('intro');
    await j.hold(const Duration(seconds: 4));

    // ---- A new card
    await j.attachCard('scan_card', newCard,
        after: const Duration(milliseconds: 2500));
    await j.tap('open_card', find.byType(LautiCardWidget).first,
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
            of: find.byType(ListTile), matching: find.text(texts.feedTitle)),
        after: const Duration(seconds: 2));
    await j.tap('random', find.text(l10n.textRandomShort),
        after: const Duration(seconds: 5));
    await j.tap(
        'confirm_podcast',
        find.descendant(
            of: find.byType(LautiSheetActions),
            matching: find.text(l10n.buttonAdd)),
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
