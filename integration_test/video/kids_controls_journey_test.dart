// Journey "Kids Mode controls" (website: little-kids): on the Cards page
// (the Bedtime demo cards), a parent picks the controls and maximum volume, the child plays a card and uses
// the big audio buttons, the parent leaves with the code and looks at the
// history. Recorded by `scripts/record_journey.sh kids_controls`; the Motion
// Canvas scene is video/src/journeys/kids_controls/.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/kids_mode.dart';
import 'package:lauti/l10n/app_localizations.dart';

import 'video_harness.dart';

/// Names of the demo content (lauti-pages' make_demo_sets.py), per language.
/// [card] must match `cards.a` in the scene's `text.<lang>.json`.
typedef JourneyTexts = ({String card});

const journeyTexts = <String, JourneyTexts>{
  'en': (card: 'Moon Bear Lullabies'),
  'de': (card: 'Mondbär-Schlaflieder'),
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

    await j.show();
    j.mark('start');
    await j.hold(const Duration(seconds: 1));

    // ---- The Kids Mode settings above the cards
    j.mark('intro');
    await j.hold(const Duration(seconds: 5));
    await j.tap('open_panel',
        find.byKey(const ValueKey('kidsModeSettingsHeader')),
        after: const Duration(seconds: 3));
    await j.tap('pick_buttons',
        find.byKey(const ValueKey('kidsModeControls-buttons')),
        after: const Duration(seconds: 5));
    await j.tap('set_volume', find.byType(Slider),
        at: const Alignment(-0.55, 0), after: const Duration(seconds: 6));
    await j.tap('close_panel',
        find.byKey(const ValueKey('kidsModeSettingsHeader')),
        after: const Duration(seconds: 2));

    // ---- Kids Mode with audio buttons
    j.mark('step_start');
    await j.hold(const Duration(seconds: 3));
    await j.tap('start_kids_mode', find.text(l10n.startKidsMode),
        after: const Duration(seconds: 3));
    j.mark('kids_buttons');
    await j.hold(const Duration(seconds: 7));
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
    await j.hold(const Duration(seconds: 6));
    await j.enterParentCode('code');
    await j.waitFor(find.text(l10n.startKidsMode));
    await j.hold(const Duration(seconds: 1));

    // ---- What was played
    await j.openPage('open_history', l10n.history,
        after: const Duration(seconds: 2));
    j.mark('history');
    await j.hold(const Duration(seconds: 8));
    j.mark('end');
    await j.hold(const Duration(milliseconds: 1500));
    j.finish();

    await j.lauti.audio.stop();
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
