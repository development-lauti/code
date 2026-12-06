import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_audio.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/stats/stats_service.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/builders.dart';
import 'support/fakes.dart';

void main() {
  final fakeNfc = FakeNfc();

  setUp(() async {
    await LautiDb.initForTest();
    NfcFactory.setInstance(fakeNfc);
    LautiAudioFactory.register(() => FakeLautiAudio());
    SharedPreferences.setMockInitialValues({});
    StatsService.instance.resetForTest();
    await StatsService.instance.initialize();
  });

  tearDown(() {
    NfcFactory.setInstance(null);
    LautiAudioFactory.register(null);
  });

  test('attach cards and verify sort order', () async {
    final lauti = Lauti();

    fakeNfc.attachCard('card-1');
    fakeNfc.attachCard('card-2');
    fakeNfc.attachCard('card-3');
    fakeNfc.attachCard('card-2');

    final LautiPlaylist playlist = lauti.currentSet.cards[0].playlist;
    expect(playlist.isWebview(), equals(false));
    expect(lauti.currentSet.cards.length, equals(3));
    expect(lauti.currentSet.cards[0].cardId, equals('card-2'));
    expect(lauti.currentSet.cards[1].cardId, equals('card-3'));
    expect(lauti.currentSet.cards[2].cardId, equals('card-1'));
  });

  test(
      're-attaching a playing card always plings first; only a quick re-attach '
      'right after a pling restarts', () async {
    final fakeAudio = ControllableFakeLautiAudio();
    LautiAudioFactory.register(() => fakeAudio);
    final lauti = Lauti();

    fakeNfc.attachCard('card-1');
    aLocalMedia(lauti.currentSet.cards.first.playlist);
    lauti.setMode(LautiMode.kid);

    // First attach in kid mode: starts playback (where it stopped, if the
    // playlist continues).
    fakeNfc.attachCard('card-1');
    expect(fakeAudio.playPlaylistCalls, equals(1));
    expect(fakeAudio.playPlingCalls, equals(0));
    expect(fakeAudio.lastFromStart, isFalse);

    // Re-attached immediately, right after the song started (no pling has
    // happened yet) -> just a pling, does NOT restart.
    fakeNfc.attachCard('card-1');
    expect(fakeAudio.playPlaylistCalls, equals(1));
    expect(fakeAudio.playPlingCalls, equals(1));

    // Quick follow-up re-attach right after that pling (within 3s) -> the
    // deliberate double-tap gesture, restarts playback.
    fakeNfc.attachCard('card-1');
    expect(fakeAudio.playPlaylistCalls, equals(2));
    expect(fakeAudio.playPlingCalls, equals(1));
    // A restart starts from the top, even for a playlist that continues.
    expect(fakeAudio.lastFromStart, isTrue);

    // Wait well past the restart window, then re-attach while still
    // playing -> plings again (first tap after a restart always plings).
    await Future.delayed(const Duration(seconds: 4));
    fakeNfc.attachCard('card-1');
    expect(fakeAudio.playPlaylistCalls, equals(2));
    expect(fakeAudio.playPlingCalls, equals(2));

    // Immediate re-attach right after that pling (within 3s) -> restarts.
    fakeNfc.attachCard('card-1');
    expect(fakeAudio.playPlaylistCalls, equals(3));
    expect(fakeAudio.playPlingCalls, equals(2));
  });

  test(
      'previewCard (parent tap) plings on a playing card and restarts on a '
      'quick second tap, without counting plays', () async {
    final fakeAudio = ControllableFakeLautiAudio();
    LautiAudioFactory.register(() => fakeAudio);
    final lauti = Lauti();
    fakeNfc.attachCard('card-1');
    aLocalMedia(lauti.currentSet.cards.first.playlist);

    lauti.currentSet.previewCard('card-1');
    expect(fakeAudio.playPlaylistCalls, 1);
    expect(fakeAudio.lastFromStart, isFalse);

    // Tapped again while playing -> just a pling.
    lauti.currentSet.previewCard('card-1');
    expect(fakeAudio.playPlaylistCalls, 1);
    expect(fakeAudio.playPlingCalls, 1);

    // Quick second tap -> restarts from the top.
    lauti.currentSet.previewCard('card-1');
    expect(fakeAudio.playPlaylistCalls, 2);
    expect(fakeAudio.lastFromStart, isTrue);

    // A paused card just plays again, no pling.
    fakeAudio.playing = false;
    lauti.currentSet.previewCard('card-1');
    expect(fakeAudio.playPlaylistCalls, 3);
    expect(fakeAudio.playPlingCalls, 1);
    expect(fakeAudio.lastFromStart, isFalse);

    expect(StatsService.instance.totalCardsPlayed, 0);
    expect(lauti.history.entries, isEmpty);
  });

  test('a card started from the parent list plings when tapped in Kids Mode',
      () async {
    final fakeAudio = ControllableFakeLautiAudio();
    LautiAudioFactory.register(() => fakeAudio);
    final lauti = Lauti();
    fakeNfc.attachCard('card-1');
    aLocalMedia(lauti.currentSet.cards.first.playlist);

    lauti.currentSet.previewCard('card-1');
    lauti.setMode(LautiMode.kid);
    lauti.currentSet.playCard('card-1');

    expect(fakeAudio.playPlaylistCalls, 1);
    expect(fakeAudio.playPlingCalls, 1);
  });

  test(
      'StatsService.totalCardsPlayed counts genuine plays but not pling/'
      'restart re-attaches', () async {
    final fakeAudio = ControllableFakeLautiAudio();
    LautiAudioFactory.register(() => fakeAudio);
    final lauti = Lauti();

    fakeNfc.attachCard('card-1');
    aLocalMedia(lauti.currentSet.cards.first.playlist);
    lauti.setMode(LautiMode.kid);

    // First attach in kid mode: a genuine new play.
    fakeNfc.attachCard('card-1');
    expect(StatsService.instance.totalCardsPlayed, equals(1));

    // Quick re-attach right after the song started -> just plings, does not
    // count as another play.
    fakeNfc.attachCard('card-1');
    expect(StatsService.instance.totalCardsPlayed, equals(1));

    // Follow-up re-attach right after that pling -> deliberate double-tap
    // restart. Still the same card being played again, so it counts.
    fakeNfc.attachCard('card-1');
    expect(StatsService.instance.totalCardsPlayed, equals(2));

    // A different (previously unregistered) card: parent mode just digests
    // it, no play yet.
    lauti.setMode(LautiMode.parent);
    fakeNfc.attachCard('card-2');
    aLocalMedia(lauti.currentSet.cards.first.playlist);
    expect(StatsService.instance.totalCardsPlayed, equals(2));

    // Back in kid mode, attaching it is a genuine play.
    lauti.setMode(LautiMode.kid);
    fakeNfc.attachCard('card-2');
    expect(StatsService.instance.totalCardsPlayed, equals(3));
  });

  test('currentlyPlayingCard tracks the card played in kid mode', () async {
    LautiAudioFactory.register(() => ControllableFakeLautiAudio());
    final lauti = Lauti();

    expect(lauti.currentSet.currentlyPlayingCard, isNull);

    fakeNfc.attachCard('card-1');
    aLocalMedia(lauti.currentSet.cards.first.playlist);
    expect(lauti.currentSet.currentlyPlayingCard, isNull,
        reason: 'parent mode just registers the card, it does not play it');

    lauti.setMode(LautiMode.kid);
    fakeNfc.attachCard('card-1');

    expect(lauti.currentSet.currentlyPlayingCard?.cardId, equals('card-1'));
  });

  test('lastPlayedAt is set by starting Kids Mode, not by card plays',
      () async {
    LautiAudioFactory.register(() => ControllableFakeLautiAudio());
    final lauti = Lauti();

    expect(lauti.currentSet.lastPlayedAt, isNull);

    // Neither a parent-mode scan nor a kid-mode play touches it.
    fakeNfc.attachCard('card-1');
    aLocalMedia(lauti.currentSet.cards.first.playlist);
    lauti.setMode(LautiMode.kid);
    fakeNfc.attachCard('card-1');
    expect(lauti.currentSet.lastPlayedAt, isNull);

    lauti.currentSet.markKidsModeStarted();
    final lastPlayedAt = lauti.currentSet.lastPlayedAt;
    expect(lastPlayedAt, isNotNull);
    expect(DateTime.now().difference(lastPlayedAt!).inSeconds, lessThan(5));

    // Give the unawaited _save() a chance to flush, then read it back.
    await Future<void>.delayed(Duration.zero);
    final records = await LautiRepository.instance.loadAllSets();
    final record = records.firstWhere((r) => r.setId == lauti.currentSet.setId);
    expect(record.lastPlayedAt?.toIso8601String(),
        equals(lastPlayedAt.toIso8601String()));
  });

  test('SetRecord.lastPlayedAt round-trips through the repository', () async {
    final played = DateTime.parse('2026-01-02T03:04:05.000');
    await LautiRepository.instance.saveSet(SetRecord(
      setId: 'round-trip',
      kidsModeControls: KidsModeControls.buttons,
      maxVolume: 0.5,
      lastPlayedAt: played,
    ));

    final records = await LautiRepository.instance.loadAllSets();
    final record = records.firstWhere((r) => r.setId == 'round-trip');
    expect(record.lastPlayedAt, equals(played));

    // A set saved without a timestamp reads back null.
    await LautiRepository.instance.saveSet(const SetRecord(
      setId: 'no-timestamp',
      kidsModeControls: KidsModeControls.none,
      maxVolume: 1.0,
    ));
    final again = await LautiRepository.instance.loadAllSets();
    expect(again.firstWhere((r) => r.setId == 'no-timestamp').lastPlayedAt,
        isNull);
  });
}
