import 'dart:io';

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/navidrome/subsonic_cache.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/sync/coupling.dart';
import 'package:lauti/sync/coupling_service.dart';
import 'package:lauti/sync/invite_code.dart';
import 'package:lauti/sync/set_applier.dart';
import 'package:lauti/sync/device_ecdh.dart';
import 'package:lauti/sync/device_identity.dart';
import 'package:lauti/sync/set_snapshot.dart';
import 'package:lauti/sync/sync_crypto.dart';

import '../support/fake_sync.dart';
import '../support/harness.dart';

/// One simulated phone. All phones of a test share the in-memory database,
/// so each one owns different set ids.
class Phone {
  final Lauti lauti;
  final CouplingService service;
  Phone(this.lauti, this.service);

  LautiSet set(String id) => lauti.getOrCreateSet(id);
}

Future<bool> allow(String _) async => true;

/// A device id with its private key, for phones that hand over keys.
({String id, String key}) aKeyPair() {
  final keys = DeviceIdentity.generate();
  return (id: keys.publicKey, key: keys.privateKey);
}

Future<Phone> aPhone(String id, FakeSyncHub hub, Set<String> sets,
    {String? privateKey}) async {
  final lauti = Lauti();
  await lauti.initialize();
  final service = CouplingService(
    lauti: lauti,
    deviceId: id,
    privateKey: privateKey,
    links: [FakeSyncLink(hub)],
    ownsSet: sets.contains,
    // Tests publish explicitly with checkNow().
    publishDelay: const Duration(hours: 1),
    prefetchServerFiles: false,
    lanDiscoveryWait: Duration.zero,
  );
  await service.start();
  return Phone(lauti, service);
}

Future<void> seedSet(String setId, String audioPath) async {
  final repo = LautiRepository.instance;
  await repo.saveSet(
      SetRecord(setId: setId, kidsModeControls: KidsModeControls.buttons, maxVolume: 0.5));
  for (var i = 0; i < 2; i++) {
    await repo.savePlaylist(PlaylistRecord(
        playlistId: 100 + i,
        cardId: 'card-$i',
        setId: setId,
        name: 'Playlist $i'));
    await repo.saveCard(CardRecord(
        cardId: 'card-$i',
        setId: setId,
        lastAttached: DateTime(2026, 1, 1 + i),
        playlistId: 100 + i));
  }
  await repo.saveMedia(MediaRecord(
      mediaId: 1,
      playlistId: 100,
      position: 0,
      type: LautiMediaType.local,
      url: audioPath,
      name: 'lullaby'));
  await repo.saveMedia(MediaRecord(
      mediaId: 1,
      playlistId: 101,
      position: 0,
      type: LautiMediaType.rss,
      url: 'https://example.com/feed.xml',
      rssOption: LautiRssOption.latest));
  // A music server song that is not downloaded yet.
  await repo.saveMedia(MediaRecord(
      mediaId: 2,
      playlistId: 101,
      position: 1,
      type: LautiMediaType.subsonic,
      url: 'song-1',
      name: 'Song'));
}

/// What happens on a phone when the music server download of [songId]
/// finishes.
Future<void> songDownloaded(String dir, String songId) async {
  final file = File('$dir/download-$songId.mp3');
  await file.writeAsBytes(List.generate(70000, (i) => (i * 7) % 256));
  await SubsonicCache.instance.storeFile(songId, file);
}

/// Lets background work (automatic pulls) finish.
Future<void> settleSync() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

Future<ConflictChoice?> noConflictExpected() async =>
    fail('no conflict expected');

void main() {
  useLautiHarness();
  late Directory tmp;
  late String audioPath;
  late FakeSyncHub hub;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('lauti_sync');
    BlobStore.overrideDirectoryForTest(Directory('${tmp.path}/blobs'));
    audioPath = '${tmp.path}/lullaby.mp3';
    await File(audioPath).writeAsBytes(List.generate(150000, (i) => i % 251));
    hub = FakeSyncHub();
    await seedSet('A', audioPath);
  });

  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    BlobStore.overrideDirectoryForTest(null);
    BlobStore.visibleLocalFileForTest = null;
    await tmp.delete(recursive: true);
  });

  Future<(Phone, Phone)> coupledPair() async {
    final a = await aPhone('phone-a', hub, {'A'});
    final b = await aPhone('phone-b', hub, {'B'});
    final code = await a.service.couple('A', approve: (_) async => true);
    final preview = await b.service.fetchForJoin(code);
    await b.service.completeJoin(preview, 'B');
    await settleDb();
    return (a, b);
  }

  group('InviteCode', () {
    test('round-trips through its text form', () {
      const code = InviteCode(
          token: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
          hostDeviceId: 'dev',
          setName: 'Oma | Opa');
      final parsed = InviteCode.tryParse('  ${code.encode()}\n')!;
      expect(parsed.token, code.token);
      expect(parsed.inviteTag, code.inviteTag);
      expect(code.encode(), isNot(contains(code.inviteTag)));
      expect(parsed.hostDeviceId, 'dev');
      expect(parsed.setName, 'Oma | Opa');
    });

    test('rejects other text', () {
      expect(InviteCode.tryParse('hello'), isNull);
      expect(InviteCode.tryParse('LAUTI-COUPLE|3|a|b|c|'), isNull);
      expect(InviteCode.tryParse('LAUTI-COUPLE|3|short|dev|'), isNull);
      // Version 1 codes carried the group key itself.
      expect(
          InviteCode.tryParse('LAUTI-COUPLE|1|abc|'
              'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=|dev|'),
          isNull);
    });
  });

  test('Scenario: a phone joins a coupled set and receives cards and audio',
      () async {
    // B is another phone: it can't see A's recording.
    BlobStore.visibleLocalFileForTest = (path) => path != audioPath;
    final (a, b) = await coupledPair();
    final joined = b.set('B');
    expect(joined.cards.map((c) => c.cardId), unorderedEquals(['card-0', 'card-1']));
    expect(joined.maxVolume, 0.5);
    final local = joined.cards
        .firstWhere((c) => c.cardId == 'card-0')
        .playlist
        .media
        .single;
    expect(local.url, isNot(audioPath));
    expect(await File(local.url).readAsBytes(),
        await File(audioPath).readAsBytes());
    final ca = a.service.couplingFor('A')!;
    final cb = b.service.couplingFor('B')!;
    expect(cb.coupleId, ca.coupleId);
    expect(cb.baseVersion, ca.baseVersion);
    expect(cb.state, CouplingState.upToDate);
    expect(await BlobStore.missingFiles(
            await SetSnapshot.fromSet(b.set('B'))), isEmpty);
  });

  test('Scenario: the inviting phone hears that someone joined', () async {
    final a = await aPhone('phone-a', hub, {'A'});
    final b = await aPhone('phone-b', hub, {'B'});
    final joined = a.service.joined.first;
    final code = await a.service.couple('A', approve: (_) async => true);
    await b.service.completeJoin(await b.service.fetchForJoin(code), 'B');
    expect(await joined, 'A');
  });

  test('Scenario: an edit is announced and pulled with a diff', () async {
    final (a, b) = await coupledPair();
    final setA = a.set('A');
    setA.cards.firstWhere((c) => c.cardId == 'card-1').playlist.name =
        'Renamed';
    setA.removeCard('card-0');
    await settleDb();
    await a.service.checkNow();

    final cb = b.service.couplingFor('B')!;
    expect(cb.state, CouplingState.changesAvailable);

    final result =
        await b.service.pull('B', onConflict: noConflictExpected);
    expect(result.status, PullStatus.updated);
    expect(result.diff.modified, 1);
    expect(result.diff.deleted, 1);
    expect(result.diff.added, 0);
    expect(b.set('B').cards.single.playlist.name, 'Renamed');
    expect(cb.state, CouplingState.upToDate);
    expect(cb.baseVersion, a.service.couplingFor('A')!.baseVersion);
  });

  test(
      'Scenario: pulling an edit does not transfer audio this phone '
      'already has', () async {
    final (a, b) = await coupledPair();
    // On a real phone A's own recording isn't in the received-files
    // folder; only B's copy is.
    await Directory('${tmp.path}/blobs').delete(recursive: true);
    b.set('B').cards.first.playlist.name = 'Edited on B';
    await settleDb();
    await b.service.checkNow();

    final result = await a.service.pull('A', onConflict: noConflictExpected);
    expect(result.status, PullStatus.updated);
    expect(result.diff.modified, 1);
    expect(result.diff.files, 0);
    final lullaby = a
        .set('A')
        .cards
        .expand((c) => c.playlist.media)
        .firstWhere((m) => m.type == LautiMediaType.local);
    expect(lullaby.url, audioPath);
  });

  group('music server songs', () {
    test('Scenario: songs are never sent; the joining phone gets none',
        () async {
      // A has the song cached; B can't see A's files.
      await songDownloaded(tmp.path, 'song-1');
      BlobStore.visibleLocalFileForTest = (path) => path != audioPath;
      final snapshot = await SetSnapshot.fromSet(
          (await aPhone('phone-a', hub, {'A'})).set('A'));
      final song = snapshot.cards
          .expand((c) => c.media)
          .firstWhere((m) => m.type == LautiMediaType.subsonic);
      expect(song.file, isNull);
      expect(snapshot.files.length, 1); // just the local lullaby
    });

    test('Scenario: a song finishing its download is no new version',
        () async {
      final (a, b) = await coupledPair();
      final before = a.service.couplingFor('A')!.baseVersion;
      await songDownloaded(tmp.path, 'song-1');
      await a.service.checkNow();
      await settleSync();
      expect(a.service.couplingFor('A')!.baseVersion, before);
      expect(a.service.couplingFor('A')!.state, CouplingState.upToDate);
      expect(b.service.couplingFor('B')!.state, CouplingState.upToDate);
    });
  });

  test('Scenario: playing a card is not an edit', () async {
    final (a, _) = await coupledPair();
    final before = a.service.couplingFor('A')!.baseVersion;
    final card = a.set('A').cards.first;
    card.incrementCardAttachCounter();
    card.lastAttached = DateTime.now();
    await settleDb();
    await a.service.checkNow();
    expect(a.service.couplingFor('A')!.baseVersion, before);
  });

  test('Scenario: pulling when nothing changed says up to date', () async {
    final (_, b) = await coupledPair();
    final result = await b.service.pull('B', onConflict: noConflictExpected);
    expect(result.status, PullStatus.upToDate);
  });

  group('conflicting edits', () {
    Future<(Phone, Phone)> conflicted() async {
      final (a, b) = await coupledPair();
      a.set('A').cards.first.playlist.name = 'From A';
      b.set('B').cards.first.playlist.name = 'From B';
      await settleDb();
      await a.service.checkNow();
      await b.service.checkNow();
      return (a, b);
    }

    test('Scenario: the second phone does not overwrite the first', () async {
      final (a, b) = await conflicted();
      expect(b.service.couplingFor('B')!.state, CouplingState.conflict);
      expect(a.service.couplingFor('A')!.state, CouplingState.upToDate);
    });

    test('Scenario: the puller overwrites their own change', () async {
      final (_, b) = await conflicted();
      var asked = 0;
      final result = await b.service.pull('B', onConflict: () async {
        asked++;
        return ConflictChoice.overwriteMine;
      });
      expect(asked, 1);
      expect(result.status, PullStatus.updated);
      expect(b.set('B').cards.map((c) => c.playlist.name), contains('From A'));
      expect(b.service.couplingFor('B')!.state, CouplingState.upToDate);
    });

    test('Scenario: the puller uncouples and keeps their change', () async {
      final (_, b) = await conflicted();
      final result = await b.service
          .pull('B', onConflict: () async => ConflictChoice.uncouple);
      expect(result.status, PullStatus.uncoupled);
      expect(b.service.isCoupled('B'), isFalse);
      expect(b.set('B').cards.map((c) => c.playlist.name), contains('From B'));
      expect(await LautiRepository.instance.loadCouplings(),
          everyElement(isA<CouplingRecord>().having((r) => r.setId, 'set', 'A')));
    });

    test('Scenario: cancelling the conflict question changes nothing',
        () async {
      final (_, b) = await conflicted();
      final result = await b.service.pull('B', onConflict: () async => null);
      expect(result.status, PullStatus.cancelled);
      expect(b.service.couplingFor('B')!.state, CouplingState.conflict);
    });
  });

  test('Scenario: a third phone joins via the second and pulls from it',
      () async {
    final (a, b) = await coupledPair();
    final c = await aPhone('phone-c', hub, {'C'});
    final code = await b.service.couple('B', approve: (_) async => true);
    expect(code.hostDeviceId, 'phone-b');
    await c.service.completeJoin(await c.service.fetchForJoin(code), 'C');
    expect(c.service.couplingFor('C')!.coupleId,
        a.service.couplingFor('A')!.coupleId);

    a.set('A').cards.first.playlist.name = 'Third';
    await settleDb();
    await a.service.checkNow();
    expect((await b.service.pull('B', onConflict: noConflictExpected)).status,
        PullStatus.updated);

    // Phone A goes away; C still gets the version from B.
    await a.service.stop();
    final result = await c.service.pull('C', onConflict: noConflictExpected);
    expect(result.status, PullStatus.updated);
    expect(c.set('C').cards.map((x) => x.playlist.name), contains('Third'));
  });

  test('Scenario: a phone back on the Wi-Fi learns about a version made '
      'while it was away', () async {
    final (a, b) = await coupledPair();
    final linkB = hub.linkOf('phone-b')!..away = true;
    a.set('A').cards.first.playlist.name = 'While away';
    await settleDb();
    await a.service.checkNow();
    expect(b.service.couplingFor('B')!.state, CouplingState.upToDate);

    linkB.away = false;
    await settleSync();
    expect(b.service.couplingFor('B')!.state, CouplingState.changesAvailable);
    final result = await b.service.pull('B', onConflict: noConflictExpected);
    expect(result.status, PullStatus.updated);
    expect(b.set('B').cards.map((x) => x.playlist.name),
        contains('While away'));
  });

  test('Scenario: same-Wi-Fi phones learn about versions directly', () async {
    final (a, b) = await coupledPair();
    a.set('A').cards.first.playlist.name = 'Direct';
    await settleDb();
    await a.service.checkNow();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(b.service.couplingFor('B')!.state, CouplingState.changesAvailable);
  });

  test('Scenario: pulling while the other phones are offline', () async {
    final (a, b) = await coupledPair();
    a.set('A').cards.first.playlist.name = 'Offline';
    await settleDb();
    await a.service.checkNow();
    hub.online = false;
    final result = await b.service.pull('B', onConflict: noConflictExpected);
    expect(result.status, PullStatus.unreachable);
  });

  test('Scenario: a couple code nobody used leaves the set uncoupled',
      () async {
    final a = await aPhone('phone-a', hub, {'A'});
    await a.service.couple('A', approve: (_) async => true);
    expect(a.service.isCoupled('A'), isFalse);
    expect(await LautiRepository.instance.loadCouplings(), isEmpty);
  });

  test('Scenario: the first phone that joins makes the set coupled',
      () async {
    final (a, _) = await coupledPair();
    expect(a.service.isCoupled('A'), isTrue);
    expect((await LautiRepository.instance.loadCouplings()).map((r) => r.setId),
        containsAll(['A', 'B']));
  });

  test('Scenario: joining fails when the inviting phone is unreachable',
      () async {
    final a = await aPhone('phone-a', hub, {'A'});
    final b = await aPhone('phone-b', hub, {'B'});
    final code = await a.service.couple('A', approve: (_) async => true);
    hub.online = false;
    expect(() => b.service.fetchForJoin(code), throwsA(isA<SyncException>()));
  });

  test('Scenario: a made-up couple code is refused', () async {
    final a = await aPhone('phone-a', hub, {'A'});
    final b = await aPhone('phone-b', hub, {'B'});
    final code = await a.service.couple('A', approve: allow);
    final forged = InviteCode(
        token: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=',
        hostDeviceId: code.hostDeviceId,
        setName: '');
    expect(() => b.service.fetchForJoin(forged), throwsA(isA<SyncException>()));
  });

  group('One-time codes', () {
    test('Scenario: a used code lets no second phone in', () async {
      final a = await aPhone('phone-a', hub, {'A'});
      final b = await aPhone('phone-b', hub, {'B'});
      final c = await aPhone('phone-c', hub, {'C'});
      final code = await a.service.couple('A', approve: allow);
      await b.service.completeJoin(await b.service.fetchForJoin(code), 'B');
      await expectLater(
          c.service.fetchForJoin(code), throwsA(isA<SyncException>()));
      expect(c.service.isCoupled('C'), isFalse);
    });

    test('Scenario: the code no longer works once the sheet is closed',
        () async {
      final a = await aPhone('phone-a', hub, {'A'});
      final b = await aPhone('phone-b', hub, {'B'});
      final code = await a.service.couple('A', approve: allow);
      await a.service.closeInvite(code);
      expect(a.service.acceptsTag(code.inviteTag), isFalse);
      await expectLater(
          b.service.fetchForJoin(code), throwsA(isA<SyncException>()));
      expect(a.service.isCoupled('A'), isFalse);
      expect(a.service.coupleTags, isEmpty);
    });

    test('Scenario: the inviting phone denies, and nothing is coupled',
        () async {
      final a = await aPhone('phone-a', hub, {'A'});
      final b = await aPhone('phone-b', hub, {'B'});
      final asked = <String>[];
      final code = await a.service.couple('A', approve: (device) async {
        asked.add(device);
        return false;
      });
      await expectLater(
          b.service.fetchForJoin(code),
          throwsA(isA<SyncException>()
              .having((e) => e.isDenied, 'isDenied', isTrue)));
      expect(asked, ['phone-b']);
      expect(a.service.openInvites, isEmpty);
      await a.service.closeInvite(code);
      expect(a.service.isCoupled('A'), isFalse);
      expect(b.service.isCoupled('B'), isFalse);
      expect(await LautiRepository.instance.loadCouplings(), isEmpty);
    });

    test('Scenario: a second phone using the code while the first waits is '
        'refused', () async {
      final a = await aPhone('phone-a', hub, {'A'});
      final b = await aPhone('phone-b', hub, {'B'});
      final c = await aPhone('phone-c', hub, {'C'});
      final answer = Completer<bool>();
      final code = await a.service.couple('A', approve: (_) => answer.future);
      final first = b.service.fetchForJoin(code);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await expectLater(
          c.service.fetchForJoin(code), throwsA(isA<SyncException>()));
      answer.complete(true);
      await b.service.completeJoin(await first, 'B');
      expect(b.service.couplingFor('B')!.coupleId,
          a.service.couplingFor('A')!.coupleId);
    });

    test('Scenario: the inviting phone remembers who joined', () async {
      final (a, b) = await coupledPair();
      expect(a.service.couplingFor('A')!.members, ['phone-b']);
      expect(b.service.couplingFor('B')!.members, ['phone-a']);
      final stored = {
        for (final r in await LautiRepository.instance.loadCouplings())
          r.setId: r.members
      };
      expect(stored['A'], ['phone-b']);
      expect(stored['B'], ['phone-a']);
    });
  });

  group('New key when a phone uncouples', () {
    late ({String id, String key}) ka, kb, kc;
    late Phone a, b, c;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      ka = aKeyPair();
      kb = aKeyPair();
      kc = aKeyPair();
      a = await aPhone(ka.id, hub, {'A'}, privateKey: ka.key);
      b = await aPhone(kb.id, hub, {'B'}, privateKey: kb.key);
      c = await aPhone(kc.id, hub, {'C'}, privateKey: kc.key);
      await b.service.completeJoin(
          await b.service.fetchForJoin(
              await a.service.couple('A', approve: allow)),
          'B');
      await c.service.completeJoin(
          await c.service.fetchForJoin(
              await a.service.couple('A', approve: allow)),
          'C');
      await settleSync();
    });

    test('Scenario: the remaining phones move to a new key and keep syncing',
        () async {
      final oldTag = a.service.couplingFor('A')!.coupleTag;
      final oldId = a.service.couplingFor('A')!.coupleId;
      expect(b.service.couplingFor('B')!.members, contains(kc.id));

      await c.service.uncouple('C');
      await settleSync();

      final ca = a.service.couplingFor('A')!;
      final cb = b.service.couplingFor('B')!;
      expect(ca.coupleId, isNot(oldId));
      expect(cb.coupleId, ca.coupleId);
      expect(cb.groupKey, ca.groupKey);
      expect(ca.members, isNot(contains(kc.id)));
      expect(a.service.acceptsTag(oldTag), isFalse);
      expect(b.service.acceptsTag(oldTag), isFalse);
      expect(c.service.pendingLeaveDevices, isEmpty);
      final stored = {
        for (final r in await LautiRepository.instance.loadCouplings())
          r.setId: r.coupleId
      };
      expect(stored['A'], ca.coupleId);
      expect(stored['B'], ca.coupleId);

      a.set('A').cards.first.playlist.name = 'After rekey';
      await settleDb();
      await a.service.checkNow();
      final result = await b.service.pull('B', onConflict: noConflictExpected);
      expect(result.status, PullStatus.updated);
      expect(b.set('B').cards.map((x) => x.playlist.name),
          contains('After rekey'));
    });

    test('Scenario: a phone that was away gets the new key when it is back',
        () async {
      final oldId = a.service.couplingFor('A')!.coupleId;
      final linkB = hub.linkOf(kb.id)!..away = true;
      await c.service.uncouple('C');
      await settleSync();
      expect(a.service.couplingFor('A')!.coupleId, isNot(oldId));
      expect(b.service.couplingFor('B')!.coupleId, oldId);
      expect(c.service.pendingLeaveDevices, {kb.id});

      linkB.away = false;
      await settleSync();
      final ca = a.service.couplingFor('A')!;
      final cb = b.service.couplingFor('B')!;
      expect(cb.coupleId, ca.coupleId);
      expect(cb.groupKey, ca.groupKey);
      expect(c.service.pendingLeaveDevices, isEmpty);

      a.set('A').cards.first.playlist.name = 'After late rekey';
      await settleDb();
      await a.service.checkNow();
      final result = await b.service.pull('B', onConflict: noConflictExpected);
      expect(result.status, PullStatus.updated);
    });

    test('Scenario: the new key waits for a phone across an app restart',
        () async {
      final linkB = hub.linkOf(kb.id)!..away = true;
      await c.service.uncouple('C');
      await settleSync();
      await c.service.stop();

      // C starts again; the notice comes back from its preferences.
      final c2 = await aPhone(kc.id, hub, {'C'}, privateKey: kc.key);
      expect(c2.service.pendingLeaveDevices, {kb.id});
      linkB.away = false;
      await settleSync();
      expect(b.service.couplingFor('B')!.coupleId,
          a.service.couplingFor('A')!.coupleId);
      expect(c2.service.pendingLeaveDevices, isEmpty);
    });

    test('Scenario: a new key from a phone that was never a member is ignored',
        () async {
      final coupling = a.service.couplingFor('A')!;
      final stranger = aKeyPair();
      final pair = SyncCrypto(Uint8List.fromList(crypto.sha256.convert([
        ...utf8.encode('lauti-rekey:'),
        ...sharedSecret(stranger.key, ka.id),
      ]).bytes));
      final forged = coupling.crypto.sealJson({
        'device': stranger.id,
        'left': true,
        'rekey': {
          ka.id: pair.sealJson({
            'coupleId': 'evil',
            'groupKey': base64Url.encode(SyncCrypto.randomBytes(32)),
          }),
        },
      });
      a.service.onAnnouncement(coupling.coupleTag, forged, stranger.id);
      await settleSync();
      expect(a.service.couplingFor('A')!.coupleId, isNot('evil'));
      expect(a.service.couplingFor('A')!.coupleId,
          b.service.couplingFor('B')!.coupleId);
    });
  });

  test(
      'Scenario: a phone the leaving phone never met gets the new key from '
      'another member', () async {
    SharedPreferences.setMockInitialValues({});
    final ka = aKeyPair(), kb = aKeyPair(), kc = aKeyPair();
    final a = await aPhone(ka.id, hub, {'A'}, privateKey: ka.key);
    final b = await aPhone(kb.id, hub, {'B'}, privateKey: kb.key);
    await b.service.completeJoin(
        await b.service.fetchForJoin(
            await a.service.couple('A', approve: allow)),
        'B');
    await settleSync();
    final linkB = hub.linkOf(kb.id)!..away = true;
    // C joins and leaves while B is away, so C never learns about B.
    final c = await aPhone(kc.id, hub, {'C'}, privateKey: kc.key);
    await c.service.completeJoin(
        await c.service.fetchForJoin(
            await a.service.couple('A', approve: allow)),
        'C');
    await settleSync();
    expect(c.service.couplingFor('C')!.members, isNot(contains(kb.id)));
    await c.service.uncouple('C');
    await settleSync();
    expect(a.service.pendingLeaveDevices, {kb.id});

    linkB.away = false;
    await settleSync();
    final ca = a.service.couplingFor('A')!;
    final cb = b.service.couplingFor('B')!;
    expect(cb.coupleId, ca.coupleId);
    expect(cb.groupKey, ca.groupKey);
    expect(cb.members, isNot(contains(kc.id)));
    expect(a.service.pendingLeaveDevices, isEmpty);
  });

  test('Scenario: uncoupling forgets the group and deleting a set too',
      () async {
    final (a, b) = await coupledPair();
    await a.service.uncouple('A');
    expect(a.service.isCoupled('A'), isFalse);
    await LautiRepository.instance.deleteSet('B');
    final left = await LautiRepository.instance.loadCouplings();
    expect(left, isEmpty);
    expect(b.service.isCoupled('B'), isTrue); // in memory until restart
  });
}
