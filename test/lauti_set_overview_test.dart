import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/storage/lauti_repository.dart';

import 'support/builders.dart';
import 'support/harness.dart';

void main() {
  final h = useLautiHarness();

  group('Feature: managing sets', () {
    test('Scenario: the default set is not listed as a user set', () {
      final lauti = Lauti();
      expect(lauti.setOverview.sets, isEmpty);
    });

    test('Scenario: a parent adds a set and it is persisted', () async {
      final lauti = Lauti();

      lauti.setOverview.addSet('Bedtime');
      await settleDb();

      expect(lauti.setOverview.sets.map((s) => s.setId), ['Bedtime']);
      final stored = await LautiRepository.instance.loadAllSets();
      expect(stored.map((s) => s.setId), contains('Bedtime'));
    });

    test('Scenario: adding the same name twice keeps a single set', () {
      final lauti = Lauti();
      lauti.setOverview.addSet('Bedtime');
      lauti.setOverview.addSet('Bedtime');
      expect(lauti.setOverview.sets, hasLength(1));
    });

    test('Scenario: sets survive an app restart', () async {
      final lauti = Lauti();
      lauti.setOverview.addSet('Bedtime');
      lauti.getOrCreateSet('Bedtime')
        ..setMaxVolume(0.3)
        ..kidsModeControls = KidsModeControls.list;
      await settleDb();

      final restarted = Lauti();
      await restarted.initialize();

      final set = restarted.setOverview.sets.single;
      expect(set.setId, 'Bedtime');
      expect(set.maxVolume, 0.3);
      expect(set.kidsModeControls, KidsModeControls.list);
    });

    test('Scenario: deleting a set removes it and its cards', () async {
      final lauti = Lauti();
      lauti.setOverview.addSet('Bedtime');
      lauti.chooseSet('Bedtime');
      h.nfc.attachCard('card-1');
      // SQLite runs on its own isolate: give the save and the delete real time.
      await Future<void>.delayed(const Duration(milliseconds: 100));

      lauti.setOverview.removeSet('Bedtime');
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(lauti.setOverview.sets, isEmpty);
      expect(await LautiRepository.instance.loadCards('Bedtime'), isEmpty);
      expect((await LautiRepository.instance.loadAllSets()).map((s) => s.setId),
          isNot(contains('Bedtime')));
    });

    test('Scenario: deleting the chosen set falls back to the default set',
        () {
      final lauti = Lauti();
      lauti.setOverview.addSet('Bedtime');
      lauti.chooseSet('Bedtime');

      lauti.setOverview.removeSet('Bedtime');

      expect(lauti.currentSet.setId, '');
    });
  });

  group('Feature: copying sets', () {
    test('Scenario: cloning copies cards, playlists and settings', () async {
      final lauti = Lauti();
      lauti.setOverview.addSet('Bedtime');
      final source = lauti.getOrCreateSet('Bedtime')..setMaxVolume(0.5);
      lauti.chooseSet('Bedtime');
      h.nfc.attachCard('card-1');
      await settleDb();
      final playlist = source.cards.single.playlist..name = 'Stories';
      aLocalMedia(playlist, url: '/music/a.mp3');
      await settleDb();

      await lauti.setOverview.cloneSetAs('Bedtime', 'Copy');

      final copy = lauti.getOrCreateSet('Copy');
      await copy.load();
      expect(copy.maxVolume, 0.5);
      expect(copy.cards.single.cardId, 'card-1');
      expect(copy.cards.single.playlist.name, 'Stories');
      expect(copy.cards.single.playlist.media.single.url, '/music/a.mp3');
      expect(copy.cards.single.playlist.playlistId,
          isNot(source.cards.single.playlist.playlistId));
      expect(source.cards, hasLength(1), reason: 'source is untouched');
    });

    test('Scenario: moveToCards replaces the default set with the source',
        () async {
      final lauti = Lauti();
      lauti.setOverview.addSet('Bedtime');
      lauti.chooseSet('');
      h.nfc.attachCard('old');
      lauti.chooseSet('Bedtime');
      h.nfc.attachCard('new');
      await settleDb();

      await lauti.setOverview.moveToCards('Bedtime');

      expect(lauti.getOrCreateSet('').cards.map((c) => c.cardId), ['new']);
    });
  });

  group('Feature: switching modes', () {
    test('Scenario: starts in parent mode', () {
      expect(Lauti().mode, LautiMode.parent);
    });

    test('Scenario: listeners are told about every mode change', () {
      final lauti = Lauti();
      final seen = <LautiMode>[];
      lauti.registerOnModeChanged(seen.add);

      lauti.setMode(LautiMode.kid);
      lauti.setMode(LautiMode.parent);
      lauti.deregisterOnModeChanged(seen.add);
      lauti.setMode(LautiMode.kid);

      expect(seen, [LautiMode.kid, LautiMode.parent]);
    });
  });
}
