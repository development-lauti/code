// Journey "Several phones", phone B: starts empty, joins phone A's Cards
// page with the couple code, later fetches A's change, and last imports
// the set A shares as a file. Runs alongside
// several_phones_journey_test.dart (see there); record_journey.sh records it
// as clip_b.mp4 / marks_b.json.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';

import 'video_harness.dart';

void main() {
  initVideoBinding();

  testWidgets('several phones journey (B)', (tester) async {
    final l10n = lookupAppLocalizations(const Locale(videoLanguage));
    final j = VideoJourney(tester);
    await j.boot();
    await j.signal('booted_b');
    await j.awaitSignal('booted_a');

    await j.show();
    j.mark('start');
    final code = await j.awaitSignal('code');
    await j.hold(const Duration(seconds: 2));

    // ---- Join with the code
    await j.tap('menu', find.byIcon(Icons.more_vert),
        after: const Duration(milliseconds: 1200));
    await j.tap('join', find.text(l10n.textJoinCoupledSet), nav: true,
        after: const Duration(seconds: 2));
    final field = find.byKey(const ValueKey('couple-code-field'));
    await j.waitFor(field);
    j.mark('paste', at: field);
    await tester.enterText(field, code);
    await j.hold(const Duration(seconds: 3));
    await j.signal('b_joining');
    await j.tap(
        'confirm',
        find.descendant(
            of: find.byType(LautiSheetActions),
            matching: find.text(l10n.buttonConfirm)),
        after: const Duration(milliseconds: 500));
    await j.waitFor(find.text(l10n.msgSetReceived),
        timeout: const Duration(seconds: 90));
    j.mark('received');
    await j.signal('b_received');
    await j.hold(const Duration(seconds: 2));

    // ---- A's change arrives: fetch it
    await j.awaitSignal('changed');
    final pull = find.byIcon(Icons.cloud_download_outlined);
    await j.waitFor(pull, timeout: const Duration(seconds: 60));
    await j.hold(const Duration(seconds: 3));
    await j.signal('b_pull');
    final before = find.byType(LautiCardWidget).evaluate().length;
    await j.tap('pull', pull, after: const Duration(milliseconds: 100));
    final end = DateTime.now().add(const Duration(seconds: 60));
    while (find.byType(LautiCardWidget).evaluate().length <= before) {
      if (DateTime.now().isAfter(end)) throw TestFailure('Pull never arrived');
      await j.hold(const Duration(milliseconds: 100));
    }
    j.mark('synced');
    await j.signal('b_synced');

    // ---- A shares the set as a file: import it on the Sets page
    final file = await j.awaitSignal('shared');
    j.pickFilesInOrder([file]);
    await j.hold(const Duration(seconds: 1));
    await j.signal('b_import');
    await j.openPage('open_sets', l10n.sets);
    final setsBefore = j.lauti.setOverview.sets.length;
    await j.tap('add_set', find.byIcon(Icons.add),
        after: const Duration(milliseconds: 1200));
    await j.tap('import', find.text(l10n.textImportSet),
        after: const Duration(seconds: 2));
    await j.tap(
        'confirm_import',
        find.descendant(
            of: find.byType(LautiSheetActions),
            matching: find.text(l10n.buttonConfirm)),
        after: const Duration(milliseconds: 100));
    final until = DateTime.now().add(const Duration(seconds: 30));
    while (j.lauti.setOverview.sets.length <= setsBefore) {
      if (DateTime.now().isAfter(until)) throw TestFailure('Import never arrived');
      await j.hold(const Duration(milliseconds: 100));
    }
    j.mark('imported');
    await j.signal('b_imported');
    await j.awaitSignal('end');
    j.mark('end');
    await j.hold(const Duration(milliseconds: 1500));
    j.finish();

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
