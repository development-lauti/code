// Journey "Settings tour": a returning parent (cards set up, Navidrome's
// demo server connected) walks through Menu → Settings
// (parent code, Kiosk Mode, dark mode, music server), then the Kids Mode
// settings above the cards and a card's Playback settings.
// Recorded by `scripts/record_journey.sh settings_tour`; the Motion Canvas
// scene is video/src/journeys/settings_tour/. Mark names must match its
// captions.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/l10n/app_localizations.dart';

import 'video_harness.dart';

/// Names of the demo content (lauti-pages' make_demo_sets.py), per language.
typedef JourneyTexts = ({String card});

const journeyTexts = <String, JourneyTexts>{
  'en': (card: 'Rocket Ride'),
  'de': (card: 'Raketenflug'),
};

void main() {
  initVideoBinding();

  testWidgets('settings tour journey', (tester) async {
    final texts = journeyTexts[videoLanguage] ?? journeyTexts['en']!;
    final l10n = lookupAppLocalizations(const Locale(videoLanguage));
    final j = VideoJourney(tester);
    await j.boot(demoSets: true, cardsFrom: 'car-trips', musicServer: true);

    await j.show();
    j.mark('start');
    await j.hold(const Duration(seconds: 1));

    // ---- Menu → Settings
    j.mark('intro');
    await j.hold(const Duration(seconds: 3));
    await j.openPage('open_settings', l10n.extras,
        after: const Duration(seconds: 2));
    j.mark('overview');
    await j.hold(const Duration(seconds: 5));

    // ---- Parent code: the four buttons in a new order
    await j.tap('open_password', find.text(l10n.titlePassword),
        after: const Duration(seconds: 5));
    await j.tap('edit_code', find.text(l10n.buttonTextEdit),
        after: const Duration(milliseconds: 1500));
    for (final (i, button) in [1, 3, 0, 2].indexed) {
      await j.tap('code_${i + 1}',
          find.byKey(ValueKey('password_button_$button')),
          after: const Duration(milliseconds: 900));
    }
    j.mark('code_saved');
    await j.hold(const Duration(seconds: 4));
    await j.back('back_password');

    // ---- Kiosk Mode and dark mode: switches
    Finder switchIn(String title) => find.descendant(
        of: find.ancestor(of: find.text(title), matching: find.byType(Row)),
        matching: find.byType(Switch));
    await j.tap('kiosk', switchIn(l10n.titleKioskMode),
        after: const Duration(seconds: 6));
    await j.tap('dark_on', switchIn(l10n.titleDarkMode),
        after: const Duration(seconds: 4));
    await j.tap('dark_off', switchIn(l10n.titleDarkMode),
        after: const Duration(seconds: 2));

    // ---- Music server: already connected to Navidrome's demo server
    await j.tap('open_music_server', find.text(l10n.textMusicServer),
        after: const Duration(seconds: 3));
    await j.tap('test_connection', find.text(l10n.textNavidromeTest),
        after: const Duration(seconds: 5));
    await j.back('back_music_server');
    j.mark('sets_intro');
    await j.hold(const Duration(seconds: 4));

    // ---- Kids Mode settings, above the cards
    await j.openPage('open_cards', l10n.cards);
    await j.tap('open_kids_panel',
        find.byKey(const ValueKey('kidsModeSettingsHeader')),
        after: const Duration(seconds: 7));
    await j.tap('close_kids_panel',
        find.byKey(const ValueKey('kidsModeSettingsHeader')),
        after: const Duration(seconds: 1));

    // ---- A card's playback settings
    await j.tap('open_card', find.text(texts.card),
        after: const Duration(seconds: 2));
    await j.tap('open_playback',
        find.byKey(const ValueKey('playlistSettingsHeader')),
        after: const Duration(seconds: 8));
    await j.tap('close_playback',
        find.byKey(const ValueKey('playlistSettingsHeader')),
        after: const Duration(seconds: 1));
    await j.back('back_card', after: const Duration(milliseconds: 800));
    j.mark('done');
    await j.hold(const Duration(seconds: 5));
    j.mark('end');
    await j.hold(const Duration(milliseconds: 1500));
    j.finish();

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
