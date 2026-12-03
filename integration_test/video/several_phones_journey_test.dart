// Journey "Several phones" (website: several-phones), phone A: shows the
// couple code for its Cards page, allows phone B to join, then renames a
// card; B fetches the change. Last, A shares the set as a file and B
// imports it. Phone B is several_phones_b_journey_test.dart;
// record_journey.sh runs both at once (two Xvfb screens) and they talk
// through LAUTI_VIDEO_SYNC and over the local network, like real phones.
// The Motion Canvas scene is video/src/journeys/several_phones/; captions
// hang off A's marks, which mirror what happens on B.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/export_import/lauti_exporter.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';

import 'video_harness.dart';

const newCard = '04:7a:e3:12';

/// The audio file A adds to its new card, per language.
const songTitles = <String, String>{
  'en': 'Sea Shanty',
  'de': 'Seemannslied',
};

void main() {
  initVideoBinding();

  testWidgets('several phones journey (A)', (tester) async {
    final song = songTitles[videoLanguage] ?? songTitles['en']!;
    final l10n = lookupAppLocalizations(const Locale(videoLanguage));
    final j = VideoJourney(tester);
    await j.boot(demoSets: true, cardsFrom: 'bedtime');
    j.pickFilesInOrder(
        [await j.demoTone(song, notes: [392.0, 440.0, 493.88, 587.33])]);
    await j.signal('booted_a');
    await j.awaitSignal('booted_b');

    await j.show();
    j.mark('start');
    await j.hold(const Duration(seconds: 1));
    j.mark('intro');
    await j.hold(const Duration(seconds: 5));

    // ---- Show the couple code
    await j.tap('menu', find.byIcon(Icons.more_vert),
        after: const Duration(milliseconds: 1200));
    await j.tap('couple', find.text(l10n.textCoupleSet), nav: true,
        after: const Duration(seconds: 5));
    await j.tap('copy_code', find.text(l10n.buttonCopyCode),
        after: const Duration(milliseconds: 600));
    final code = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (code.isEmpty) throw TestFailure('No couple code on the clipboard');
    await j.signal('code', code);

    // ---- B joins: allow it
    await j.awaitSignal('b_joining');
    j.mark('b_joining');
    await j.waitFor(find.text(l10n.buttonAllow),
        timeout: const Duration(seconds: 60));
    j.mark('allow_dialog');
    await j.hold(const Duration(seconds: 6));
    await j.tap('allow', find.text(l10n.buttonAllow),
        after: const Duration(seconds: 1));
    await j.awaitSignal('b_received');
    j.mark('coupled');
    await j.hold(const Duration(seconds: 8));

    // ---- A change on A: a new card with an audio file
    j.mark('change');
    await j.hold(const Duration(seconds: 2));
    await j.attachCard('scan_card', newCard,
        after: const Duration(milliseconds: 2500));
    await j.tap('open_card', find.byType(LautiCardWidget).first, nav: true,
        after: const Duration(seconds: 2));
    await j.tap('add', find.text(l10n.buttonAdd),
        after: const Duration(milliseconds: 900));
    await j.tap('pick_local', find.text(l10n.textLocal),
        after: const Duration(seconds: 2));
    await j.back('back_card', after: const Duration(seconds: 2));
    await j.signal('changed');

    // ---- B fetches it
    await j.awaitSignal('b_pull');
    j.mark('b_pull');
    await j.awaitSignal('b_synced');
    j.mark('synced');
    await j.hold(const Duration(seconds: 8));

    // ---- Or share a one-off copy as a file: A shares, B imports it
    j.mark('share_file');
    await j.hold(const Duration(seconds: 3));
    final shared = Completer<String>();
    LautiExporter.shareFile = (path, name) async => shared.complete(path);
    await j.tap('menu_share', find.byIcon(Icons.more_vert),
        after: const Duration(milliseconds: 1500));
    await j.tap('share', find.text(l10n.textShareSet),
        after: const Duration(seconds: 1));
    await j.signal('shared', await shared.future);
    await j.awaitSignal('b_import');
    j.mark('b_import');
    await j.awaitSignal('b_imported');
    j.mark('imported');
    await j.hold(const Duration(seconds: 6));
    j.mark('end');
    await j.signal('end');
    await j.hold(const Duration(milliseconds: 1500));
    j.finish();

    expect(find.byType(LautiSheetActions), findsNothing);
  });
}
