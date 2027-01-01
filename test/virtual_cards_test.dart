import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/card_id_settings.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/pages/lauti_card_page.dart';
import 'package:lauti/pages/lauti_page.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/sync/set_snapshot.dart';
import 'package:lauti/widgets/nfc_link.dart';

import 'support/builders.dart';
import 'support/fakes.dart';
import 'support/harness.dart';
import 'support/pump_app.dart';

void main() {
  final h = useLautiHarness(password: true);

  Future<Lauti> aLauti() async {
    final lauti = Lauti();
    await lauti.currentSet.load();
    return lauti;
  }

  group('Feature: virtual cards in a set', () {
    test('Scenario: an added virtual card is on top and survives a restart',
        () async {
      final lauti = await aLauti();
      h.nfc.attachCard('tag-1');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      lauti.currentSet.addVirtualCard();
      await settleDb();

      final card = lauti.currentSet.cards.first;
      expect(card.isVirtual, isTrue);

      final reloaded = await aLauti();
      expect(reloaded.currentSet.cards, hasLength(2));
      expect(reloaded.currentSet.cards.first.cardId, card.cardId);
      expect(reloaded.currentSet.cards.first.isVirtual, isTrue);
    });

    test('Scenario: linking a tag keeps the playlist, counter and history',
        () async {
      final lauti = await aLauti();
      final set = lauti.currentSet..addVirtualCard();
      await settleDb();
      final card = set.cards.single;
      final oldId = card.cardId;
      card.playlist.name = 'Bedtime';
      aLocalMedia(card.playlist);
      set.playCard(oldId);
      await settleDb();

      LautiCard? usedBy = card;
      set.startLinking(oldId, (c) => usedBy = c);
      h.nfc.attachCard('tag-1');
      await settleDb();

      expect(usedBy, isNull);
      expect(set.isLinking, isFalse);
      expect(set.cards.single, same(card));
      expect(set.currentlyPlayingCard, same(card));
      expect(lauti.history.entries.single.cardId, 'tag-1');

      final reloaded = await aLauti();
      await reloaded.initialize();
      final stored = reloaded.currentSet.cards.single;
      expect(stored.cardId, 'tag-1');
      expect(stored.isVirtual, isFalse);
      expect(stored.cardAttachCounter, 1);
      expect(stored.playlist.name, 'Bedtime');
      expect(stored.playlist.media, hasLength(1));
      expect(reloaded.history.entries.single.cardId, 'tag-1');
      final playlist = await LautiRepository.instance
          .loadPlaylist(stored.playlist.playlistId);
      expect(playlist!.cardId, 'tag-1');
      expect(playlist.isVirtual, isFalse);

      // From now on it is an ordinary card. (The NFC fake reports to the
      // Lauti created last.)
      lauti.setMode(LautiMode.kid);
      lauti.testCardAttached('tag-1');
      expect(card.cardAttachCounter, 2);
    });

    test('Scenario: linking right after adding leaves a single stored card',
        () async {
      final lauti = await aLauti();
      final set = lauti.currentSet..addVirtualCard();
      set.startLinking(set.cards.single.cardId, (_) {});
      h.nfc.attachCard('tag-1');
      await settleDb();

      final stored = await LautiRepository.instance.loadCards('');
      expect(stored.single.cardId, 'tag-1');
      expect(stored.single.isVirtual, isFalse);
    });

    test('Scenario: a tag of another card is refused and linking goes on',
        () async {
      final lauti = await aLauti();
      final set = lauti.currentSet;
      h.nfc.attachCard('tag-1');
      set.addVirtualCard();
      final virtual = set.cards.firstWhere((c) => c.isVirtual);
      LautiCard? usedBy;
      set.startLinking(virtual.cardId, (c) => usedBy = c);
      h.nfc.attachCard('tag-1');
      expect(usedBy?.cardId, 'tag-1');
      expect(virtual.isVirtual, isTrue);
      expect(set.isLinking, isTrue);

      h.nfc.attachCard('tag-2');
      expect(virtual.cardId, 'tag-2');
      expect(set.cards, hasLength(2));
    });

    test('Scenario: after linking was cancelled, a tag adds a card', () async {
      final lauti = await aLauti();
      final set = lauti.currentSet..addVirtualCard();
      final virtual = set.cards.single;
      set.startLinking(virtual.cardId, (_) {});
      set.stopLinking();
      h.nfc.attachCard('tag-1');

      expect(virtual.isVirtual, isTrue);
      expect(set.cards, hasLength(2));
    });

    test('Scenario: removing the tag makes the card virtual and frees the tag',
        () async {
      final lauti = await aLauti();
      final set = lauti.currentSet;
      h.nfc.attachCard('tag-1');
      await settleDb();
      final card = set.cards.single;
      card.playlist.name = 'Bedtime';
      aLocalMedia(card.playlist);
      set.playCard('tag-1');
      await settleDb();

      set.unlinkCard('tag-1');
      await settleDb();
      expect(card.isVirtual, isTrue);
      expect(card.cardId, startsWith('virtual-'));
      expect(set.currentlyPlayingCard, same(card));
      expect(lauti.history.entries.single.cardId, card.cardId);

      h.nfc.attachCard('tag-1');
      await settleDb();
      expect(set.cards, hasLength(2));
      expect(set.cards.first, isNot(same(card)));

      final reloaded = await aLauti();
      final stored = reloaded.currentSet.cards.firstWhere((c) => c.isVirtual);
      expect(stored.cardId, card.cardId);
      expect(stored.cardAttachCounter, 1);
      expect(stored.playlist.name, 'Bedtime');
      expect(stored.playlist.media, hasLength(1));
      expect(reloaded.currentSet.cards, hasLength(2));
    });

    test('Scenario: a card of a set that is not open gets its tag too',
        () async {
      final lauti = await aLauti();
      final other = lauti.getOrCreateSet('Other');
      await other.load();
      other.addVirtualCard();
      lauti.setCardsTabVisible(false); // opened from the history

      other.startLinking(other.cards.single.cardId, (_) {});
      h.nfc.attachCard('tag-1');
      await settleDb();

      expect(other.cards.single.cardId, 'tag-1');
      expect(lauti.currentSet.cards, isEmpty);
    });

    test('Scenario: coupled phones receive the virtual flag', () async {
      final lauti = await aLauti();
      lauti.currentSet.addVirtualCard();
      final snapshot = SetSnapshot.fromJson(
          (await SetSnapshot.fromSet(lauti.currentSet)).toJson());
      expect(snapshot.cards.single.isVirtual, isTrue);
    });
  });

  group('Feature: virtual cards on screen', () {
    Future<void> real(
        WidgetTester tester, FutureOr<void> Function() body) async {
      await tester.runAsync(() async {
        await body();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
    }

    Future<Lauti> givenLauti(WidgetTester tester,
        {List<String> tags = const [], int virtual = 1}) async {
      late Lauti lauti;
      await real(tester, () async {
        lauti = await aLauti();
        for (final tag in tags) {
          h.nfc.attachCard(tag);
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        for (var i = 0; i < virtual; i++) {
          lauti.currentSet.addVirtualCard();
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      });
      return lauti;
    }

    final nfcChoice = find.byKey(const ValueKey('cardType-nfc'));
    final virtualChoice = find.byKey(const ValueKey('cardType-virtual'));

    Finder inSummary(String text) => find.descendant(
        of: find.byKey(const ValueKey('playlistSummaryType')),
        matching: find.text(text));

    Future<void> openPanel(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('playlistSettingsHeader')));
      await tester.pumpAndSettle();
    }

    /// Opens the panel and picks "NFC card". The waves never settle, so this
    /// pumps a fixed time.
    Future<void> openLinkSheet(WidgetTester tester) async {
      await openPanel(tester);
      await tester.tap(nfcChoice);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('Scenario: plus adds a marked virtual card', (tester) async {
      final lauti = await givenLauti(tester, tags: ['tag-1'], virtual: 0);
      await pumpLauti(tester, LautiHome(lauti: lauti));
      expect(find.text(' Virtual'), findsNothing);
      expect(tester.getCenter(find.byIcon(Icons.add)).dx,
          lessThan(tester.getCenter(find.byIcon(Icons.more_vert)).dx));

      await real(tester, () => tester.tap(find.byIcon(Icons.add)));
      await tester.pumpAndSettle();

      expect(lauti.currentSet.cards, hasLength(2));
      expect(find.text(' Virtual'), findsOneWidget);
    });

    testWidgets('Scenario: the mark goes along with the card ID',
        (tester) async {
      final lauti = await givenLauti(tester);
      CardIdSettings.visible.value = true;
      addTearDown(() => CardIdSettings.visible.value = false);
      await pumpLauti(tester, LautiCardPage(lauti: lauti));

      final id = lauti.currentSet.cards.single.cardId;
      expect(find.text(' Virtual'), findsOneWidget);
      expect(find.text(' ${shortCardId(id)}'), findsOneWidget);
    });

    testWidgets('Scenario: pick NFC card, hold a tag → the card is linked',
        (tester) async {
      final lauti = await givenLauti(tester);
      final card = lauti.currentSet.cards.single;
      await pumpLauti(tester, PlaylistWidget(playlist: card.playlist));
      expect(inSummary('Virtual'), findsOneWidget);

      await openLinkSheet(tester);
      expect(lauti.currentSet.isLinking, isTrue);
      expect(find.byType(NfcWaves), findsOneWidget);
      expect(find.text('Hold an NFC tag to the phone'), findsOneWidget);

      await real(tester, () => h.nfc.attachCard('tag-1'));
      await tester.pumpAndSettle();
      expect(card.cardId, 'tag-1');
      expect(card.isVirtual, isFalse);
      expect(find.byType(NfcWaves), findsNothing);
      expect(find.text('Card linked with the NFC tag'), findsOneWidget);
      expect(inSummary('NFC'), findsOneWidget);
    });

    testWidgets('Scenario: on Linux the T key stands in for a tag',
        (tester) async {
      final lauti = await givenLauti(tester);
      final card = lauti.currentSet.cards.single;
      NfcLinuxImpl().registerListener(lauti.testCardAttached);
      addTearDown(NfcLinuxImpl().unregisterListener);
      await pumpLauti(tester, PlaylistWidget(playlist: card.playlist));
      await openLinkSheet(tester);

      await real(tester, () => tester.sendKeyEvent(LogicalKeyboardKey.keyT));
      await tester.pumpAndSettle();
      expect(card.isVirtual, isFalse);
      expect(lauti.currentSet.cards, hasLength(1));
    });

    testWidgets('Scenario: a used tag names its card and keeps waiting',
        (tester) async {
      final lauti = await givenLauti(tester, tags: ['tag-1']);
      final physical = lauti.currentSet.cards.firstWhere((c) => !c.isVirtual);
      final card = lauti.currentSet.cards.firstWhere((c) => c.isVirtual);
      await real(tester, () => physical.playlist.name = 'Bedtime');
      await pumpLauti(tester, PlaylistWidget(playlist: card.playlist));

      await openLinkSheet(tester);
      await real(tester, () => h.nfc.attachCard('tag-1'));
      await tester.pump();

      expect(
          find.textContaining('already belongs to “Bedtime”'), findsOneWidget);
      expect(lauti.currentSet.isLinking, isTrue);
    });

    testWidgets('Scenario: Cancel stops waiting', (tester) async {
      final lauti = await givenLauti(tester);
      final card = lauti.currentSet.cards.single;
      await pumpLauti(tester, PlaylistWidget(playlist: card.playlist));
      await openLinkSheet(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(lauti.currentSet.isLinking, isFalse);
      expect(card.isVirtual, isTrue);
      expect(inSummary('Virtual'), findsOneWidget);
    });

    testWidgets('Scenario: without NFC a message says what is missing',
        (tester) async {
      h.nfc.available = false;
      final lauti = await givenLauti(tester);
      await pumpLauti(tester,
          PlaylistWidget(playlist: lauti.currentSet.cards.single.playlist));
      await openPanel(tester);
      await tester.tap(nfcChoice);
      await tester.pumpAndSettle();

      expect(find.textContaining('Linking needs NFC'), findsOneWidget);
      expect(find.byType(NfcWaves), findsNothing);
      expect(lauti.currentSet.isLinking, isFalse);
    });

    testWidgets('Scenario: removing the tag asks first', (tester) async {
      final lauti = await givenLauti(tester, tags: ['tag-1'], virtual: 0);
      final card = lauti.currentSet.cards.single;
      await pumpLauti(tester, PlaylistWidget(playlist: card.playlist));
      expect(inSummary('NFC'), findsOneWidget);
      await openPanel(tester);

      await tester.tap(virtualChoice);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(card.cardId, 'tag-1');

      await tester.tap(virtualChoice);
      await tester.pumpAndSettle();
      await real(tester, () => tester.tap(find.text('Remove')));
      await tester.pumpAndSettle();
      expect(card.isVirtual, isTrue);
      expect(find.textContaining('the card is now virtual'), findsOneWidget);
      expect(inSummary('Virtual'), findsOneWidget);
    });
  });

  group('Feature: Kids Mode with virtual cards', () {
    Future<Lauti> givenHome(WidgetTester tester,
        {bool physical = false}) async {
      h.audio = ControllableFakeLautiAudio();
      late Lauti lauti;
      await tester.runAsync(() async {
        lauti = await aLauti();
        lauti.currentSet.addVirtualCard();
        if (physical) h.nfc.attachCard('tag-1');
        for (final c in lauti.currentSet.cards) {
          aLocalMedia(c.playlist, name: 'Song ${c.cardId}');
        }
        await settleDb();
      });
      await pumpLauti(tester, LautiHome(lauti: lauti));
      return lauti;
    }

    Future<void> tap(WidgetTester tester, String text) async {
      await tester.runAsync(() async {
        await tester.tap(find.text(text));
        await settleDb();
      });
      await tester.pumpAndSettle();
    }

    testWidgets('Scenario: only virtual cards → offers the card list',
        (tester) async {
      final lauti = await givenHome(tester);
      final set = lauti.currentSet;

      await tap(tester, 'Start Kids Mode');
      expect(find.text('Switch controls to “Screen”?'), findsOneWidget);
      await tap(tester, 'Cancel');
      expect(lauti.mode, LautiMode.parent);
      expect(set.kidsModeControls, KidsModeControls.none);

      await tap(tester, 'Start Kids Mode');
      await tap(tester, 'Switch and start');
      expect(lauti.mode, LautiMode.kid);
      expect(set.kidsModeControls, KidsModeControls.list);

      final card = set.cards.single;
      await tester.runAsync(() async {
        await tester.tap(find.byKey(ValueKey('kidsModeCard-${card.cardId}')));
        await settleDb();
      });
      expect(
          (h.audio as ControllableFakeLautiAudio).lastPlaylist, card.playlist);
    });

    testWidgets('Scenario: a physical card with audio → starts right away',
        (tester) async {
      final lauti = await givenHome(tester, physical: true);
      await tap(tester, 'Start Kids Mode');
      expect(lauti.mode, LautiMode.kid);
      expect(lauti.currentSet.kidsModeControls, KidsModeControls.none);
    });
  });
}
