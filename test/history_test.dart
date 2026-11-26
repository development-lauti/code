import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_audio.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'support/fakes.dart';
import 'support/harness.dart' show settleDb;

void main() {
  late LautiPlaylist playlist;

  setUp(() async {
    await LautiDb.initForTest();
    NfcFactory.setInstance(FakeNfc());
    LautiAudioFactory.register(() => FakeLautiAudio());
    final lauti = Lauti();
    final set = LautiSet(lauti: lauti, setId: '');
    final card = LautiCard(set: set, cardId: 'card-1');
    playlist = LautiPlaylist(card: card, playlistId: 42);
    playlist.name = 'Bedtime';
    playlist.createMedia().localUrl = '/music/a.mp3';
  });

  tearDown(() {
    NfcFactory.setInstance(null);
    LautiAudioFactory.register(null);
  });

  test('HistoryEntry.fromPlaylist captures the current content signature', () {
    final entry = HistoryEntry.fromPlaylist(playlist);
    expect(entry.contentSignature, equals(playlist.contentSignature()));
    expect(entry.contentSignature, startsWith('v1'));
  });

  test('HistoryEntry.fromRecord carries the stored signature', () {
    final entry = HistoryEntry.fromRecord(HistoryRecord(
      playlistId: 42,
      playlistName: 'Bedtime',
      cardId: 'card-1',
      setId: '',
      playedAt: DateTime.now(),
      contentSignature: 'v1\nname=Bedtime',
    ));
    expect(entry.contentSignature, equals('v1\nname=Bedtime'));
  });

  test('addPlaylist persists the signature and loadFromDb restores it',
      () async {
    final history = History();
    history.addPlaylist(playlist);
    await settleDb();

    final reloaded = History();
    await reloaded.loadFromDb();

    expect(reloaded.entries, isNotEmpty);
    expect(reloaded.entries.first.contentSignature,
        equals(playlist.contentSignature()));
  });

  test('a row written without a signature loads as empty string', () async {
    await LautiRepository.instance.addHistory(HistoryRecord(
      playlistId: 7,
      playlistName: 'Legacy',
      cardId: 'card-legacy',
      setId: '',
      playedAt: DateTime.now(),
    ));

    final records = await LautiRepository.instance.loadHistory(50);
    final legacy = records.firstWhere((r) => r.playlistId == 7);
    expect(legacy.contentSignature, equals(''));
  });

  group('Feature: recently played', () {
    test('Scenario: newest play is listed first', () {
      final history = History();
      final other = LautiPlaylist(card: playlist.card, playlistId: 43)
        ..name = 'Morning';

      history.addPlaylist(playlist);
      history.addPlaylist(other);

      expect(history.entries.map((e) => e.displayName), ['Morning', 'Bedtime']);
    });

    test('Scenario: listeners are notified on add and clear', () {
      final history = History();
      var calls = 0;
      void cb() => calls++;
      history.onModify(cb);

      history.addPlaylist(playlist);
      history.clear();
      history.offModify(cb);
      history.addPlaylist(playlist);

      expect(calls, 2);
    });

    test('Scenario: the list is capped at 200 entries, in memory and in the DB',
        () async {
      final history = History();
      for (var i = 0; i < 205; i++) {
        history.addPlaylist(playlist);
      }
      await pumpEventQueue(times: 2000);

      expect(history.entries, hasLength(200));
      expect(await LautiRepository.instance.loadHistory(1000), hasLength(200));
    });

    test('Scenario: an entry shows the playlist\'s current name once renamed',
        () {
      final history = History();
      history.addPlaylist(playlist);
      playlist.name = 'Renamed';
      expect(history.entries.first.displayName, 'Renamed');
      expect(history.entries.first.playlistName, 'Bedtime');
    });

    test('Scenario: entries reloaded after restart show the stored name', () async {
      History().addPlaylist(playlist);
      await settleDb();

      final reloaded = History();
      await reloaded.loadFromDb();

      expect(reloaded.entries.first.displayName, 'Bedtime');
      expect(reloaded.entries.first.playlist, isNull);
    });
  });
}
