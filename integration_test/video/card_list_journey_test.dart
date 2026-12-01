// Journey "Card list" (website: older-kids): the Cards page (Big kids demo
// cards) switched from the default "NFC cards" to "Card list"; in
// Kids Mode the child picks cards on the screen and uses the player.
// Recorded by `scripts/record_journey.sh card_list`; the Motion Canvas scene
// is video/src/journeys/card_list/.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/kids_mode.dart';
import 'package:lauti/l10n/app_localizations.dart';

import 'video_harness.dart';

/// Names of the demo content (lauti-pages' make_demo_sets.py), per language.
typedef JourneyTexts = ({String first, String second});

const journeyTexts = <String, JourneyTexts>{
  'en': (first: 'Space Explorers', second: 'Mystery Island'),
  'de': (
    first: 'Weltraumforscher',
    second: 'Die geheimnisvolle Insel',
  ),
};

void main() {
  initVideoBinding();

  testWidgets('card list journey', (tester) async {
    final texts = journeyTexts[videoLanguage] ?? journeyTexts['en']!;
    final l10n = lookupAppLocalizations(const Locale(videoLanguage));
    final j = VideoJourney(tester);
    await j.boot(demoSets: true, cardsFrom: 'big-kids');
    // The demo set comes as "Card list"; start from the default.
    j.lauti.currentSet.kidsModeControls = KidsModeControls.none;
    Finder kids(Finder f) =>
        find.descendant(of: find.byType(KidsModeCard), matching: f);

    await j.show();
    j.mark('start');
    await j.hold(const Duration(seconds: 1));
    j.mark('intro');
    await j.hold(const Duration(seconds: 7));

    // ---- The Kids Mode setting above the cards
    await j.tap('open_panel',
        find.byKey(const ValueKey('kidsModeSettingsHeader')),
        after: const Duration(seconds: 7));
    await j.tap('pick_list', find.byKey(const ValueKey('kidsModeControls-list')),
        after: const Duration(seconds: 6));
    await j.tap('close_panel',
        find.byKey(const ValueKey('kidsModeSettingsHeader')),
        after: const Duration(seconds: 1));
    await j.tap('start_kids_mode', find.text(l10n.startKidsMode),
        after: const Duration(seconds: 2));

    // ---- The child's view
    j.mark('kids_list');
    await j.hold(const Duration(seconds: 7));
    await j.tap('pick_first', kids(find.text(texts.first)),
        after: const Duration(seconds: 7));
    await j.tap('pause', kids(find.byIcon(Icons.pause)),
        after: const Duration(seconds: 2));
    await j.tap('play', kids(find.byIcon(Icons.play_arrow)),
        after: const Duration(seconds: 3));
    await j.tap('pick_second', kids(find.text(texts.second)),
        after: const Duration(seconds: 7));

    j.mark('unlock');
    await j.hold(const Duration(seconds: 5));
    await j.enterParentCode('code');
    await j.waitFor(find.text(l10n.startKidsMode));
    j.mark('done');
    await j.hold(const Duration(seconds: 8));
    j.mark('end');
    await j.hold(const Duration(milliseconds: 1500));
    j.finish();

    await j.lauti.audio.stop();
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
