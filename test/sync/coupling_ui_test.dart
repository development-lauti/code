import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/datamodel/lauti_set_overview.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/sync/coupling_service.dart';
import 'package:lauti/sync/set_applier.dart';
import 'package:lauti/sync/ui/coupling_ui.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';

import '../support/fake_sync.dart';
import '../support/harness.dart';
import 'coupling_service_test.dart' show seedSet;

void main() {
  useLautiHarness();
  late Directory tmp;
  late FakeSyncHub hub;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('lauti_sync_ui');
    BlobStore.overrideDirectoryForTest(Directory('${tmp.path}/blobs'));
    hub = FakeSyncHub();
  });

  tearDown(() async {
    CouplingService.install(null);
    BlobStore.overrideDirectoryForTest(null);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await tmp.delete(recursive: true);
  });

  Future<T> real<T>(WidgetTester tester, Future<T> Function() body) async {
    late T result;
    await tester.runAsync(() async {
      result = await body();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    return result;
  }

  /// A pull runs real IO from the fake-async zone: every awaited step
  /// needs a pump, so alternate pumps and real waits until [finder] shows.
  Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
    }
  }

  Future<(Lauti, CouplingService)> phone(String id, Set<String> sets) async {
    final lauti = Lauti();
    await lauti.initialize();
    final service = CouplingService(
      lauti: lauti,
      deviceId: id,
      links: [FakeSyncLink(hub)],
      ownsSet: sets.contains,
      publishDelay: const Duration(hours: 1),
      prefetchServerFiles: false,
      lanDiscoveryWait: Duration.zero,
    );
    await service.start();
    return (lauti, service);
  }

  Future<void> pumpPage(WidgetTester tester, LautiSet set) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: CoupledTitle(setId: set.setId, title: set.setId),
            actions: [
              IconButton(
                key: const ValueKey('menu'),
                icon: const Icon(Icons.more_vert),
                onPressed: () => showMenuSheet(context,
                    entries: couplingMenuEntries(context, set.setId)),
              ),
            ],
          ),
          body: LautiSetWidget(lautiSet: set),
        ),
      ),
    ));
    await real(tester, () async {});
    await tester.pump();
  }

  testWidgets('Scenario: an uncoupled set has no icon and offers coupling',
      (tester) async {
    final (lauti, service) = await real(tester, () async {
      await seedSet('A', '${tmp.path}/none.mp3');
      return phone('phone-a', {'A'});
    });
    CouplingService.install(service);
    await pumpPage(tester, lauti.getOrCreateSet('A'));

    expect(find.byIcon(Icons.link), findsNothing);
    await tester.tap(find.byKey(const ValueKey('menu')));
    await tester.pumpAndSettle();
    expect(find.text('Couple this Set'), findsOneWidget);
    expect(find.text('Uncouple'), findsNothing);
  });

  testWidgets(
      'Scenario: coupling shows the QR code, and closing it before another '
      'phone joined leaves the set uncoupled',
      (tester) async {
    final (lauti, service) = await real(tester, () async {
      await seedSet('A', '${tmp.path}/none.mp3');
      return phone('phone-a', {'A'});
    });
    CouplingService.install(service);
    await pumpPage(tester, lauti.getOrCreateSet('A'));

    await tester.tap(find.byKey(const ValueKey('menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Couple this Set'));
    await real(tester, () async {});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('couple-qr')), findsOneWidget);
    expect(find.byIcon(Icons.link), findsNothing);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.link), findsNothing);
    await tester.tap(find.byKey(const ValueKey('menu')));
    await tester.pumpAndSettle();
    expect(find.text('Couple this Set'), findsOneWidget);
    expect(find.text('Uncouple'), findsNothing);
  });

  testWidgets(
      'Scenario: a phone using the code must be allowed, and the code '
      'changes afterwards', (tester) async {
    final (lauti, service, joiner) = await real(tester, () async {
      await seedSet('A', '${tmp.path}/none.mp3');
      final (lautiA, a) = await phone('phone-a', {'A'});
      final (_, b) = await phone('phone-b', {'B'});
      return (lautiA, a, b);
    });
    CouplingService.install(service);
    await pumpPage(tester, lauti.getOrCreateSet('A'));

    await tester.tap(find.byKey(const ValueKey('menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Couple this Set'));
    await real(tester, () async {});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final first = service.openInvites.single;

    Object? outcome;
    await tester.runAsync(() async {
      unawaited(joiner.fetchForJoin(first).then<void>(
          (p) => outcome = p, onError: (Object e) => outcome = e));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await pumpUntil(tester, find.text('Allow this phone to join?'));
    expect(find.text('Allow this phone to join?'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1)); // sheet slides in
    await tester.tap(find.text('Deny'));
    for (var i = 0; i < 100 && outcome == null; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
    }
    expect(outcome, isA<SyncException>());
    expect((outcome as SyncException).isDenied, isTrue);
    // A fresh code is shown; the used one is gone.
    expect(service.openInvites.single.token, isNot(first.token));
    expect(find.byKey(const ValueKey('couple-qr')), findsOneWidget);
    expect(service.isCoupled('A'), isFalse);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await real(tester, () async {});
    expect(service.openInvites, isEmpty);
  });

  group('Joining', () {
    /// Phone A shows a code for set A; phone B (this UI) owns [joinerSets].
    Future<(Lauti, CouplingService, String)> twoPhones(
        WidgetTester tester, Set<String> joinerSets,
        {bool joinerHasCards = false}) {
      return real(tester, () async {
        await File('${tmp.path}/a.mp3').writeAsBytes([1, 2, 3]);
        await seedSet('A', '${tmp.path}/a.mp3');
        if (joinerHasCards) await seedSet('', '${tmp.path}/a.mp3');
        final (_, a) = await phone('phone-a', {'A'});
        final (lautiB, b) = await phone('phone-b', joinerSets);
        final code = await a.couple('A', approve: (_) async => true);
        return (lautiB, b, code.encode());
      });
    }

    Future<void> pumpJoinPage(
        WidgetTester tester, Lauti lauti, JoinTarget target) async {
      await tester.pumpWidget(MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            appBar: AppBar(actions: [
              IconButton(
                key: const ValueKey('join'),
                icon: const Icon(Icons.qr_code_scanner),
                onPressed: () => joinCoupledSet(context, lauti, target: target),
              ),
            ]),
            body: LautiSetOverviewWidget(lauti: lauti),
          ),
        ),
      ));
      await real(tester, () async {});
      await tester.pump();
    }

    Future<void> pasteCode(WidgetTester tester, String code) async {
      await tester.tap(find.byKey(const ValueKey('join')));
      await real(tester, () async {});
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('couple-code-field')), code);
      await tester.tap(find.text('Confirm'));
      await tester.pump();
    }

    testWidgets(
        'Scenario: joining from the set overview asks for a name and the new '
        'set shows in the list right away', (tester) async {
      final (lauti, service, code) =
          await twoPhones(tester, {'Grandma'});
      CouplingService.install(service);
      await pumpJoinPage(tester, lauti, JoinTarget.newSet);
      expect(find.text('Grandma'), findsNothing);

      await pasteCode(tester, code);
      await pumpUntil(tester, find.text('Name of the coupled set'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Replace your cards?'), findsNothing);
      await tester.enterText(find.byType(TextField).last, 'Grandma');
      await tester.pump();
      await tester.tap(find.text('Confirm'));
      await pumpUntil(tester, find.byType(SnackBar));
      await tester.pump(const Duration(seconds: 1));

      expect(service.isCoupled('Grandma'), isTrue);
      expect(service.isCoupled(''), isFalse);
      expect(find.text('Grandma'), findsWidgets);
      await real(tester, () => service.stop());
    });

    testWidgets(
        'Scenario: joining from the Cards page only asks to replace the cards',
        (tester) async {
      final (lauti, service, code) =
          await twoPhones(tester, {''}, joinerHasCards: true);
      CouplingService.install(service);
      await pumpJoinPage(tester, lauti, JoinTarget.cards);

      await pasteCode(tester, code);
      await pumpUntil(tester, find.text('Replace your cards?'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Name of the coupled set'), findsNothing);
      await tester.tap(find.text('Confirm'));
      await pumpUntil(tester, find.byType(SnackBar));

      expect(service.isCoupled(''), isTrue);
      await real(tester, () => service.stop());
    });
  });

  testWidgets(
      'Scenario: changes from another phone show an icon and pulling down '
      'reports what changed', (tester) async {
    final (lauti, service, other) = await real(tester, () async {
      await File('${tmp.path}/a.mp3').writeAsBytes([1, 2, 3]);
      await seedSet('A', '${tmp.path}/a.mp3');
      final (lautiA, a) = await phone('phone-a', {'A'});
      final (lautiB, b) = await phone('phone-b', {'B'});
      await b.completeJoin(await b.fetchForJoin(await a.couple('A', approve: (_) async => true)), 'B');
      lautiA.getOrCreateSet('A').cards.first.playlist.name = 'New name';
      await settleDb();
      await a.checkNow();
      return (lautiB, b, a);
    });
    CouplingService.install(service);
    await pumpPage(tester, lauti.getOrCreateSet('B'));
    expect(find.byKey(const ValueKey('coupling-changesAvailable')),
        findsOneWidget);

    // Same as pulling the list down.
    unawaited(tester
        .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
        .show());
    // The refresh animation runs on fake time, the pull on real IO.
    await pumpUntil(tester, find.textContaining('card'));
    expect(find.text('1 card modified'), findsOneWidget);
    expect(find.byKey(const ValueKey('coupling-upToDate')), findsOneWidget);
    expect(other.couplingFor('A')!.baseVersion,
        service.couplingFor('B')!.baseVersion);
    // Cancels the debounce timer the pull scheduled.
    await real(tester, () => service.stop());
  });

  testWidgets('Scenario: pulling an up-to-date set shows no message',
      (tester) async {
    final (lauti, service) = await real(tester, () async {
      await seedSet('A', '${tmp.path}/none.mp3');
      final p = await phone('phone-a', {'A'});
      final (_, b) = await phone('phone-b', {'B'});
      await b.completeJoin(await b.fetchForJoin(await p.$2.couple('A', approve: (_) async => true)), 'B');
      await b.stop();
      return p;
    });
    CouplingService.install(service);
    await pumpPage(tester, lauti.getOrCreateSet('A'));

    await tester.tap(find.byKey(const ValueKey('coupling-upToDate')));
    await pumpUntil(tester, find.byType(SnackBar));
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byKey(const ValueKey('coupling-upToDate')), findsOneWidget);
  });
}
