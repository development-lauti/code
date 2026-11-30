import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:lauti/storage/lauti_repository.dart';

import 'support/builders.dart';
import 'support/harness.dart';

Future<int> _count(String table, {String? where, List<Object?>? args}) async {
  final db = await LautiDb.instance.database;
  final rows = await db.query(table, where: where, whereArgs: args);
  return rows.length;
}

/// Waits (real time) until [table] holds [expected] rows; the app's saves and
/// deletes are fire-and-forget, so a scenario has to wait for them to land.
Future<void> _untilRows(String table, int expected) async {
  for (var i = 0; i < 100; i++) {
    if (await _count(table) == expected) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('$table never reached $expected rows');
}

/// Writes a set with one card (playlist + [mediaCount] media rows) directly
/// through the repository.
Future<int> _seedCard(String setId, String cardId, int playlistId,
    {int mediaCount = 2}) async {
  final repo = LautiRepository.instance;
  await repo.saveSet(SetRecord(setId: setId, kidsModeControls: KidsModeControls.none, maxVolume: 1));
  await repo.savePlaylist(PlaylistRecord(
      playlistId: playlistId, cardId: cardId, setId: setId, name: 'List'));
  await repo.saveCard(CardRecord(
      cardId: cardId,
      setId: setId,
      lastAttached: DateTime(2026),
      playlistId: playlistId));
  for (var i = 0; i < mediaCount; i++) {
    await repo.saveMedia(MediaRecord(
        mediaId: i,
        playlistId: playlistId,
        position: i,
        type: LautiMediaType.local,
        url: '/m/$i.mp3'));
  }
  return playlistId;
}

void main() {
  final h = useLautiHarness();

  group('Feature: everything created in the app survives a restart', () {
    test('Scenario: sets, cards, playlists and media are all reloaded',
        () async {
      final lauti = Lauti();
      lauti.setOverview.addSet('Bedtime');
      lauti.chooseSet('Bedtime');
      h.nfc.attachCard('card-1');
      await settleDb();
      final playlist = lauti.currentSet.cards.single.playlist;
      playlist.name = 'Lullabies';
      aLocalMedia(playlist, url: '/music/a.mp3');
      aLocalMedia(playlist, url: '/music/b.mp3');
      await settleDb();

      final restarted = Lauti();
      await restarted.initialize();
      final set = restarted.getOrCreateSet('Bedtime');
      await set.load();

      expect(restarted.setOverview.sets.map((s) => s.setId), ['Bedtime']);
      final card = set.cards.single;
      expect(card.cardId, 'card-1');
      expect(card.playlist.name, 'Lullabies');
      expect(card.playlist.media.map((m) => m.url),
          ['/music/a.mp3', '/music/b.mp3']);
    });

    test('Scenario: a card removed before restart stays removed', () async {
      final lauti = Lauti();
      h.nfc.attachCard('card-1');
      // Playlist ids are millisecond timestamps; scan like a human would.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      h.nfc.attachCard('card-2');
      await _untilRows('lauti_cards', 2);
      await _untilRows('lauti_playlists', 2);

      lauti.currentSet.removeCard('card-1');
      await _untilRows('lauti_cards', 1);
      await _untilRows('lauti_playlists', 1);

      final restarted = Lauti();
      await restarted.currentSet.load();

      expect(restarted.currentSet.cards.map((c) => c.cardId), ['card-2']);
    });

    test('Scenario: a media row whose playlist is gone does not break loading',
        () async {
      await LautiRepository.instance
          .saveSet(SetRecord(setId: 's', kidsModeControls: KidsModeControls.none, maxVolume: 1));
      await LautiRepository.instance.saveCard(CardRecord(
          cardId: 'orphan',
          setId: 's',
          lastAttached: DateTime(2026),
          playlistId: 999));

      final set = Lauti().getOrCreateSet('s');
      await set.load();

      expect(set.cards.single.cardId, 'orphan');
      expect(set.cards.single.playlist.media, isEmpty);
    });
  });

  group('Feature: deleting cascades', () {
    test('Scenario: deleting a card removes its playlist and media only',
        () async {
      final repo = LautiRepository.instance;
      await _seedCard('s', 'a', 1);
      await _seedCard('s', 'b', 2);

      await repo.deleteCard('a', 's');

      expect(await _count('lauti_cards'), 1);
      expect(await _count('lauti_playlists'), 1);
      expect(await _count('lauti_media', where: 'playlist_id = 1'), 0);
      expect(await _count('lauti_media', where: 'playlist_id = 2'), 2);
    });

    test('Scenario: deleting a set removes cards, playlists and media',
        () async {
      final repo = LautiRepository.instance;
      await _seedCard('doomed', 'a', 1);
      await _seedCard('kept', 'a', 2);

      await repo.deleteSet('doomed');

      expect(await repo.loadSet('doomed'), isNull);
      expect(await repo.loadCards('doomed'), isEmpty);
      expect(await repo.loadPlaylist(1), isNull);
      expect(await repo.loadMedia(1), isEmpty);
      expect(await repo.loadCards('kept'), hasLength(1));
      expect(await repo.loadMedia(2), hasLength(2));
    });

    test('Scenario: deleting a playlist removes its media', () async {
      await _seedCard('s', 'a', 1);

      await LautiRepository.instance.deletePlaylist(1);

      expect(await _count('lauti_media'), 0);
      expect(await _count('lauti_playlists'), 0);
    });

    test('Scenario: deleting one media row keeps its siblings', () async {
      await _seedCard('s', 'a', 1, mediaCount: 3);

      await LautiRepository.instance.deleteMedia(1, 1);

      final left = await LautiRepository.instance.loadMedia(1);
      expect(left.map((m) => m.mediaId), [0, 2]);
    });

    test('Scenario: deleting a set via the overview prunes the music cache',
        () async {
      final lauti = Lauti();
      lauti.setOverview.addSet('Bedtime');
      await _seedCard('Bedtime', 'a', 1);
      await settleDb();

      lauti.setOverview.removeSet('Bedtime');
      await settleDb();

      expect(await _count('lauti_sets', where: 'set_id = ?', args: ['Bedtime']),
          0);
      expect(await _count('lauti_media'), 0);
    });
  });

  group('Feature: records round-trip every field', () {
    test('Scenario: media keeps type, rss option, duration and cover ids',
        () async {
      await LautiRepository.instance.saveMedia(MediaRecord(
        mediaId: 7,
        playlistId: 3,
        position: 4,
        type: LautiMediaType.rss,
        url: 'https://example.com/feed.xml',
        name: 'Podcast',
        durationInSeconds: 12.5,
        rssOption: LautiRssOption.random,
        albumId: 'alb',
        coverArtId: 'https://example.com/c.jpg',
      ));

      final m = (await LautiRepository.instance.loadMedia(3)).single;

      expect(m.type, LautiMediaType.rss);
      expect(m.rssOption, LautiRssOption.random);
      expect(m.durationInSeconds, 12.5);
      expect(m.position, 4);
      expect(m.albumId, 'alb');
      expect(m.coverArtId, 'https://example.com/c.jpg');
    });

    test('Scenario: set keeps volume, audio control and last played',
        () async {
      final at = DateTime.parse('2026-03-04T05:06:07.000');
      await LautiRepository.instance.saveSet(SetRecord(
          setId: 's',
          kidsModeControls: KidsModeControls.buttons,
          maxVolume: 0.25,
          lastPlayedAt: at));

      final s = (await LautiRepository.instance.loadSet('s'))!;

      expect(s.kidsModeControls, KidsModeControls.buttons);
      expect(s.maxVolume, 0.25);
      expect(s.lastPlayedAt, at);
    });

    test('Scenario: playlist keeps shuffle sort', () async {
      await LautiRepository.instance.savePlaylist(PlaylistRecord(
          playlistId: 1,
          cardId: 'c',
          setId: 's',
          sort: PlaylistSort.shuffle));

      final p = (await LautiRepository.instance.loadPlaylist(1))!;

      expect(p.sort, PlaylistSort.shuffle);
    });

    test('Scenario: playlist keeps repeat, resume and its resume point',
        () async {
      final repo = LautiRepository.instance;
      await repo.savePlaylist(PlaylistRecord(
          playlistId: 1,
          cardId: 'c',
          setId: 's',
          repeat: PlaylistRepeat.repeat,
          resumeEnabled: true));
      await repo.saveResumePoint(1, 7, 42000);

      final p = (await repo.loadPlaylist(1))!;

      expect(p.repeat, PlaylistRepeat.repeat);
      expect(p.resumeEnabled, isTrue);
      expect(p.resumeMediaId, 7);
      expect(p.resumePositionMs, 42000);
    });

    test('Scenario: a resume point is not a change that syncs', () async {
      final repo = LautiRepository.instance;
      await repo.savePlaylist(
          PlaylistRecord(playlistId: 1, cardId: 'c', setId: 's'));
      var changes = 0;
      final sub = repo.changes.listen((_) => changes++);
      await repo.saveResumePoint(1, 3, 1000);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(changes, 0);
    });

    test('Scenario: a legacy play_mode of "all" reads as play once', () async {
      await LautiRepository.instance.savePlaylist(
          PlaylistRecord(playlistId: 1, cardId: 'c', setId: 's'));
      final db = await LautiDb.instance.database;
      await db.update('lauti_playlists', {'play_mode': 'all'});

      final p = (await LautiRepository.instance.loadPlaylist(1))!;

      expect(p.repeat, PlaylistRepeat.once);
    });
  });
}
