// Journey "Kids Mode controls" (website: little-kids and older-kids): on the
// Cards page (the Bedtime demo cards), a parent picks the audio buttons and
// the maximum volume, the child plays a card and uses the big buttons. The
// parent unlocks, switches to "Card list", and the child picks cards on the
// screen. The video ends in Kids Mode.
// Recorded by `scripts/record_journey.sh kids_controls`; the Motion Canvas
// scene is video/src/journeys/kids_controls/.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/kids_mode.dart';
import 'package:lauti/l10n/app_localizations.dart';

import 'video_harness.dart';

/// Names of the demo content (lauti-pages' make_demo_sets.py), per language.
/// They must match `cards` in the scene's `text.<lang>.json`: [card] is
/// scanned, [first] and [second] are tapped in the card list.
typedef JourneyTexts = ({String card, String first, String second});

const journeyTexts = <String, JourneyTexts>{
  'en': (
    card: 'Moon Bear Lullabies',
    first: 'The Sleepy Sea',
    second: 'Owl Says Goodnight',
  ),
  'de': (
    card: 'Mondbär-Schlaflieder',
    first: 'Das müde Meer',
    second: 'Die Eule sagt Gute Nacht',
  ),
};

void main() {
  initVideoBinding();

  testWidgets('kids controls journey', (tester) async {
    final texts = journeyTexts[videoLanguage] ?? journeyTexts['en']!;
    final l10n = lookupAppLocalizations(const Locale(videoLanguage));
    final j = VideoJourney(tester);
    await j.boot(demoSets: true, cardsFrom: 'bedtime');
    Finder kids(Finder f) =>
        find.descendant(of: find.byType(KidsModeCard), matching: f);
    final panel = find.byKey(const ValueKey('kidsModeSettingsHeader'));

    await j.show();
    j.mark('start');
    await j.hold(const Duration(seconds: 1));

    // ---- The Kids Mode settings above the cards
    j.mark('intro');
    await j.hold(const Duration(seconds: 3));
    await j.tap('open_panel', panel, after: const Duration(seconds: 3));
    await j.tap('pick_buttons',
        find.byKey(const ValueKey('kidsModeControls-buttons')),
        after: const Duration(seconds: 5));
    await j.tap('set_volume', find.byType(Slider),
        at: const Alignment(-0.55, 0), after: const Duration(seconds: 4));
    await j.tap('close_panel', panel, after: const Duration(seconds: 2));

    // ---- Kids Mode with audio buttons
    j.mark('step_start');
    await j.hold(const Duration(seconds: 3));
    await j.tap('start_kids_mode', find.text(l10n.startKidsMode), nav: true,
        after: const Duration(seconds: 3));
    j.mark('kids_buttons');
    await j.hold(const Duration(seconds: 3));
    await j.attachCard('tap_card', j.demoCard(texts.card),
        after: const Duration(seconds: 8));
    await j.tap('pause', kids(find.byIcon(Icons.pause)),
        after: const Duration(seconds: 3));
    await j.tap('play', kids(find.byIcon(Icons.play_arrow)),
        after: const Duration(seconds: 2));
    await j.tap('next', kids(find.byIcon(Icons.fast_forward)),
        after: const Duration(seconds: 5));

    // ---- Same card again, then a quick double tap
    await j.attachCard('again', j.demoCard(texts.card),
        after: const Duration(seconds: 8));

    // ---- Leave with the code
    j.mark('unlock');
    await j.hold(const Duration(seconds: 4));
    await j.enterParentCode('code');
    await j.waitFor(find.text(l10n.startKidsMode));
    await j.lauti.audio.stop();
    await j.hold(const Duration(seconds: 1));

    // ---- Switch to the card list
    j.mark('list_intro');
    await j.hold(const Duration(seconds: 3));
    await j.tap('open_panel_list', panel, after: const Duration(seconds: 2));
    await j.tap('pick_list', find.byKey(const ValueKey('kidsModeControls-list')),
        after: const Duration(seconds: 3));
    await j.tap('close_panel_list', panel, after: const Duration(seconds: 1));
    await j.tap('start_kids_mode_list', find.text(l10n.startKidsMode),
        nav: true, after: const Duration(seconds: 2));

    // ---- The child's view
    j.mark('kids_list');
    await j.hold(const Duration(seconds: 3));
    await j.tap('pick_first', kids(find.text(texts.first)),
        after: const Duration(seconds: 7));
    await j.tap('pause_list', kids(find.byIcon(Icons.pause)),
        after: const Duration(seconds: 2));
    await j.tap('play_list', kids(find.byIcon(Icons.play_arrow)),
        after: const Duration(seconds: 3));
    await j.tap('pick_second', kids(find.text(texts.second)),
        after: const Duration(seconds: 7));
    j.mark('done');
    await j.hold(const Duration(seconds: 6));
    j.mark('end');
    await j.hold(const Duration(milliseconds: 1500));
    j.finish();

    await j.lauti.audio.stop();
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
