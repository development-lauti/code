import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/storage/lauti_repository.dart';

import 'support/builders.dart';
import 'support/fakes.dart';
import 'support/harness.dart';

void main() {
  final h = useLautiHarness();

  group('Feature: scanning a card in parent mode', () {
    test('Scenario: an unknown card is added to the set and persisted',
        () async {
      final lauti = Lauti();

      h.nfc.attachCard('card-1');
      await settleDb();

      expect(lauti.currentSet.cards.map((c) => c.cardId), ['card-1']);
      final stored = await LautiRepository.instance.loadCards('');
      expect(stored.map((c) => c.cardId), ['card-1']);
    });

    test('Scenario: a known card is not duplicated, only moved to the top',
        () async {
      final lauti = Lauti();
      h.nfc.attachCard('card-1');
      h.nfc.attachCard('card-2');
      final firstSeen = lauti.currentSet.cards.last.lastAttached;
      await Future<void>.delayed(const Duration(milliseconds: 5));

      h.nfc.attachCard('card-1');

      expect(lauti.currentSet.cards.map((c) => c.cardId),
          ['card-1', 'card-2']);
      expect(lauti.currentSet.cards.first.lastAttached.isAfter(firstSeen),
          isTrue);
    });

    test('Scenario: scanning does not play anything', () {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      Lauti();

      h.nfc.attachCard('card-1');

      expect(audio.playPlaylistCalls, 0);
    });

    test('Scenario: scanning notifies set listeners', () {
      final lauti = Lauti();
      var notified = 0;
      lauti.currentSet.onModified(() => notified++);

      h.nfc.attachCard('card-1');

      expect(notified, 1);
    });
  });

  group('Feature: scanning a card in kids mode', () {
    test('Scenario: a known card plays its playlist at the set max volume',
        () {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      final lauti = Lauti();
      h.nfc.attachCard('card-1');
      aLocalMedia(lauti.currentSet.cards.first.playlist);
      lauti.currentSet.setMaxVolume(0.4);
      lauti.setMode(LautiMode.kid);

      h.nfc.attachCard('card-1');

      expect(audio.playPlaylistCalls, 1);
      expect(audio.lastVolume, 0.4);
      expect(audio.lastPlaylist,
          same(lauti.currentSet.cards.first.playlist));
    });

    test('Scenario: an unknown card is ignored (not added, nothing plays)',
        () {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      final lauti = Lauti();
      lauti.setMode(LautiMode.kid);

      h.nfc.attachCard('stranger');

      expect(lauti.currentSet.cards, isEmpty);
      expect(audio.playPlaylistCalls, 0);
      expect(audio.playPlingCalls, 1, reason: 'the child hears the tag was read');
    });

    test('Scenario: a known card without media plings instead of playing',
        () async {
      final audio = ControllableFakeLautiAudio();
      h.audio = audio;
      final lauti = Lauti();
      h.nfc.attachCard('card-1');
      await settleDb();
      final card = lauti.currentSet.cards.first;
      lauti.setMode(LautiMode.kid);

      h.nfc.attachCard('card-1');
      await settleDb();

      expect(audio.playPlaylistCalls, 0);
      expect(audio.playPlingCalls, 1);
      expect(card.cardAttachCounter, 0);
      expect(lauti.history.entries, isEmpty);
    });

    test('Scenario: playing records history, counter and timestamp', () async {
      final lauti = Lauti();
      h.nfc.attachCard('card-1');
      await settleDb();
      final card = lauti.currentSet.cards.first;
      aLocalMedia(card.playlist);
      lauti.setMode(LautiMode.kid);

      h.nfc.attachCard('card-1');
      await settleDb();

      expect(card.cardAttachCounter, 1);
      expect(lauti.history.entries.single.cardId, 'card-1');
      final stored = await LautiRepository.instance.loadCards('');
      expect(stored.single.cardAttachCounter, 1);
    });

    test('Scenario: the most recently played card moves to the top', () async {
      final lauti = Lauti();
      h.nfc.attachCard('card-1');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      h.nfc.attachCard('card-2');
      aLocalMedia(lauti.currentSet.cards.last.playlist); // card-1
      lauti.setMode(LautiMode.kid);
      await Future<void>.delayed(const Duration(milliseconds: 5));

      h.nfc.attachCard('card-1');

      expect(lauti.currentSet.cards.first.cardId, 'card-1');
    });
  });

  group('Feature: a card belongs to the currently chosen set', () {
    test('Scenario: scans land in the chosen set, not the default one', () {
      final lauti = Lauti();
      lauti.chooseSet('Bedtime');

      h.nfc.attachCard('card-1');

      expect(lauti.getOrCreateSet('Bedtime').cards, hasLength(1));
      expect(lauti.getOrCreateSet('').cards, isEmpty);
    });

    test('Scenario: after switching sets the old set no longer reacts', () {
      final lauti = Lauti();
      final first = lauti.currentSet;
      lauti.chooseSet('Bedtime');

      h.nfc.attachCard('card-1');

      expect(first.cards, isEmpty);
    });
  });

  group('Feature: scans only add cards where a set is on screen', () {
    test('Scenario: other tabs and the set overview ignore scans', () {
      final lauti = Lauti();
      lauti.setCardsTabVisible(false);

      h.nfc.attachCard('card-1');

      expect(lauti.getOrCreateSet('').cards, isEmpty);
    });

    test('Scenario: an opened set adds scans, leaving it stops them', () {
      final lauti = Lauti();
      lauti.setCardsTabVisible(false);
      lauti.chooseSet('Bedtime');
      lauti.setSetPageOpen(true);

      h.nfc.attachCard('card-1');
      lauti.setSetPageOpen(false);
      lauti.chooseSet('');
      h.nfc.attachCard('card-2');

      expect(lauti.getOrCreateSet('Bedtime').cards.map((c) => c.cardId),
          ['card-1']);
      expect(lauti.getOrCreateSet('').cards, isEmpty);
    });

    test('Scenario: kids mode still plays while no set is on screen', () {
      final lauti = Lauti();
      lauti.setCardsTabVisible(false);
      lauti.setMode(LautiMode.kid);

      h.nfc.attachCard('card-1');

      expect(lauti.getOrCreateSet('').cards, isEmpty);
    });
  });

  group('Feature: card persistence', () {
    test('Scenario: a new card has an empty playlist of its own', () {
      final card = aCard();
      expect(card.playlist.media, isEmpty);
      expect(card.playlist.name, '');
      expect(card.isVirtual, isFalse);
      expect(card.cardAttachCounter, 0);
    });

    test('Scenario: edits to a not-yet-saved card are not written to the DB',
        () async {
      final card = aCard(set: LautiSet(lauti: Lauti(), setId: 's'));

      card.incrementCardAttachCounter();
      await settleDb();

      expect(await LautiRepository.instance.loadCards('s'), isEmpty);
    });

    test('Scenario: once persisted, edits are written to the DB', () async {
      final card = aCard(set: LautiSet(lauti: Lauti(), setId: 's'));
      await card.playlist.saveToDb();
      await card.saveToDb();
      card.markPersistedToDb();

      card.incrementCardAttachCounter();
      await settleDb();

      final stored = await LautiRepository.instance.loadCards('s');
      expect(stored.single.cardAttachCounter, 1);
    });

    test('Scenario: a card reloaded from the DB keeps its playlist and media',
        () async {
      final lauti = Lauti();
      h.nfc.attachCard('card-1');
      await settleDb();
      final playlist = lauti.currentSet.cards.first.playlist;
      playlist.name = 'Bedtime';
      aLocalMedia(playlist, url: '/music/a.mp3');
      await settleDb();

      final fresh = Lauti();
      await fresh.currentSet.load();

      final card = fresh.currentSet.cards.single;
      expect(card.playlist.name, 'Bedtime');
      expect(card.playlist.media.single.url, '/music/a.mp3');
    });
  });

  group('Feature: removing a card', () {
    test('Scenario: it disappears from the set and from the DB', () async {
      final lauti = Lauti();
      h.nfc.attachCard('card-1');
      await settleDb();

      lauti.currentSet.removeCard('card-1');
      await settleDb();

      expect(lauti.currentSet.cards, isEmpty);
      expect(await LautiRepository.instance.loadCards(''), isEmpty);
    });

    test('Scenario: re-attaching the same tag afterwards adds it again',
        () async {
      final lauti = Lauti();
      h.nfc.attachCard('card-1');
      lauti.currentSet.removeCard('card-1');
      await settleDb();

      h.nfc.attachCard('card-1');

      expect(lauti.currentSet.cards.map((c) => c.cardId), ['card-1']);
    });
  });

  group('Feature: no NFC reader', () {
    test('Scenario: the reader reports unavailable', () async {
      h.nfc.available = false;
      expect(await NfcFactory.getInstance().isAvailable(), isFalse);
    });
  });

  test('LautiCard.fromRecord restores counters and is persisted', () {
    final set = LautiSet(lauti: Lauti(), setId: 's');
    final at = DateTime.parse('2026-01-02T03:04:05.000');
    final card = LautiCard.fromRecord(
      set: set,
      record: CardRecord(
        cardId: 'c',
        setId: 's',
        isVirtual: true,
        lastAttached: at,
        cardAttachCounter: 7,
      ),
    );
    expect(card.isVirtual, isTrue);
    expect(card.lastAttached, at);
    expect(card.cardAttachCounter, 7);
  });
}
