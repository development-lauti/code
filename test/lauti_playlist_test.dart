import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_audio.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'support/builders.dart';
import 'support/fakes.dart';

void main() {
  late LautiPlaylist playlist;

  setUp(() async {
    await LautiDb.initForTest();
    NfcFactory.setInstance(FakeNfc());
    LautiAudioFactory.register(() => FakeLautiAudio());
    final lauti = Lauti();
    final set = LautiSet(lauti: lauti, setId: 'set-1');
    final card = LautiCard(set: set, cardId: 'card-1');
    playlist = LautiPlaylist(card: card, playlistId: 1);
  });

  tearDown(() {
    NfcFactory.setInstance(null);
    LautiAudioFactory.register(null);
  });

  test('new playlist has correct identity and empty state', () {
    expect(playlist.card.set.setId, equals('set-1'));
    expect(playlist.card.cardId, equals('card-1'));
    expect(playlist.playlistId, equals(1));
    expect(playlist.name, equals(''));
    expect(playlist.media.length, equals(0));
  });

  test('createMedia assigns sequential ids and positions', () {
    final media1 = playlist.createMedia();
    expect(media1.mediaId, equals(1));
    expect(media1.position, equals(1));

    final media2 = playlist.createMedia();
    expect(media2.mediaId, equals(2));
    expect(media2.position, equals(2));

    expect(playlist.media.length, equals(2));
  });

  group('contentSignature', () {
    test('is versioned and stable across repeated calls', () {
      playlist.createMedia().localUrl = '/music/a.mp3';
      final first = playlist.contentSignature();
      expect(first, startsWith('v1'));
      expect(playlist.contentSignature(), equals(first));
    });

    test('changes when the playlist name changes', () {
      final before = playlist.contentSignature();
      playlist.name = 'Bedtime';
      expect(playlist.contentSignature(), isNot(equals(before)));
    });

    test('changes when a media item is added', () {
      final before = playlist.contentSignature();
      playlist.createMedia().localUrl = '/music/a.mp3';
      expect(playlist.contentSignature(), isNot(equals(before)));
    });

    test('changes when media items are reordered', () {
      playlist.createMedia().localUrl = '/music/a.mp3';
      playlist.createMedia().localUrl = '/music/b.mp3';
      final before = playlist.contentSignature();
      playlist.reorderMedia(playlist.media.first, 1);
      expect(playlist.contentSignature(), isNot(equals(before)));
    });

    test('changes when a media item is deleted', () {
      final a = playlist.createMedia()..localUrl = '/music/a.mp3';
      playlist.createMedia().localUrl = '/music/b.mp3';
      final before = playlist.contentSignature();
      playlist.deleteMedia(a);
      expect(playlist.contentSignature(), isNot(equals(before)));
    });

    test('does not change when only a media name changes', () {
      final media = playlist.createMedia()..localUrl = '/music/a.mp3';
      final before = playlist.contentSignature();
      media.name = 'A different display name';
      expect(playlist.contentSignature(), equals(before));
    });

    test('does not change when the sort mode is toggled', () {
      playlist.createMedia().localUrl = '/music/a.mp3';
      final before = playlist.contentSignature();
      playlist.sort = PlaylistSort.shuffle;
      expect(playlist.contentSignature(), equals(before));
    });

    test('does not change with repeat, resume or the resume point', () {
      final media = playlist.createMedia()..localUrl = '/music/a.mp3';
      final before = playlist.contentSignature();
      playlist.repeat = PlaylistRepeat.repeat;
      playlist.resumeEnabled = true;
      playlist.setResumePoint(media.mediaId, const Duration(seconds: 9));
      expect(playlist.contentSignature(), equals(before));
    });
  });

  group('Feature: continue where it stopped', () {
    test('Scenario: turning it off forgets the resume point', () {
      final media = playlist.createMedia()..localUrl = '/music/a.mp3';
      playlist.resumeEnabled = true;
      playlist.setResumePoint(media.mediaId, const Duration(seconds: 9));
      expect(playlist.resumeMediaId, media.mediaId);
      expect(playlist.resumePosition, const Duration(seconds: 9));

      playlist.resumeEnabled = false;

      expect(playlist.resumeMediaId, isNull);
      expect(playlist.resumePosition, Duration.zero);
    });

    test('Scenario: clearing the resume point starts from the top', () {
      final media = playlist.createMedia()..localUrl = '/music/a.mp3';
      playlist.resumeEnabled = true;
      playlist.setResumePoint(media.mediaId, const Duration(seconds: 3));

      playlist.clearResumePoint();

      expect(playlist.resumeMediaId, isNull);
      expect(playlist.resumePosition, Duration.zero);
    });

    test('Scenario: playback starts at the resume item and position', () {
      final a = aLocalMedia(playlist, url: '/a.mp3');
      final b = aLocalMedia(playlist, url: '/b.mp3');
      playlist.resumeEnabled = true;
      playlist.setResumePoint(b.mediaId, const Duration(seconds: 42));

      expect(LautiAudio.resumeStart(playlist, [a, b]),
          (1, const Duration(seconds: 42)));
      // Shuffled order: still the same item.
      expect(LautiAudio.resumeStart(playlist, [b, a]),
          (0, const Duration(seconds: 42)));
    });

    test('Scenario: without resume or a usable point it starts at the top', () {
      final a = aLocalMedia(playlist, url: '/a.mp3');
      final b = aLocalMedia(playlist, url: '/b.mp3');

      // No point yet.
      playlist.resumeEnabled = true;
      expect(LautiAudio.resumeStart(playlist, [a, b]), isNull);

      // The item was removed or can't be played.
      playlist.setResumePoint(b.mediaId, const Duration(seconds: 5));
      expect(LautiAudio.resumeStart(playlist, [a]), isNull);

      // Resume turned off.
      playlist.resumeEnabled = false;
      expect(LautiAudio.resumeStart(playlist, [a, b]), isNull);
    });

    test('Scenario: a podcast resumes at its item but from the beginning', () {
      final a = aLocalMedia(playlist, url: '/a.mp3');
      final feed = anRssMedia(playlist);
      expect(feed.type, LautiMediaType.rss);
      playlist.resumeEnabled = true;
      playlist.setResumePoint(feed.mediaId, const Duration(minutes: 3));

      expect(LautiAudio.resumeStart(playlist, [a, feed]), (1, Duration.zero));
    });

    test('Scenario: a stored playlist loads its settings and resume point', () {
      final loaded = LautiPlaylist.fromRecord(
        card: playlist.card,
        record: PlaylistRecord(
          playlistId: 5,
          cardId: playlist.card.cardId,
          setId: playlist.card.set.setId,
          repeat: PlaylistRepeat.repeat,
          resumeEnabled: true,
          resumeMediaId: 2,
          resumePositionMs: 1500,
        ),
      );

      expect(loaded.repeat, PlaylistRepeat.repeat);
      expect(loaded.resumeEnabled, isTrue);
      expect(loaded.resumeMediaId, 2);
      expect(loaded.resumePosition, const Duration(milliseconds: 1500));
    });
  });

  group('singleAlbumCoverArtId', () {
    LautiMedia addSong(String album, {String? cover}) => playlist.createMedia()
      ..setSubsonicSong(
        songId: 'song-${playlist.media.length}',
        title: 'Song',
        artist: 'Artist',
        albumId: album,
        coverArtId: cover ?? 'al-$album',
      );

    test('is null for an empty playlist', () {
      expect(playlist.singleAlbumCoverArtId, isNull);
    });

    test('is the album cover when all songs come from one album', () {
      addSong('a');
      addSong('a');
      expect(playlist.singleAlbumCoverArtId, equals('al-a'));
    });

    test('uses the first song\'s cover when per-track covers differ', () {
      addSong('a', cover: 'mf-1');
      addSong('a', cover: 'mf-2');
      expect(playlist.singleAlbumCoverArtId, equals('mf-1'));
    });

    test('is null when songs come from different albums', () {
      addSong('a');
      addSong('b');
      expect(playlist.singleAlbumCoverArtId, isNull);
    });

    test('is null when another media type is mixed in', () {
      addSong('a');
      playlist.createMedia().localUrl = '/music/a.mp3';
      expect(playlist.singleAlbumCoverArtId, isNull);
    });

    test('is null while the album is still unknown', () {
      addSong('', cover: '');
      expect(playlist.singleAlbumCoverArtId, isNull);
    });

    test('returns once the odd item is removed', () {
      addSong('a');
      final other = addSong('b');
      expect(playlist.singleAlbumCoverArtId, isNull);
      playlist.deleteMedia(other);
      expect(playlist.singleAlbumCoverArtId, equals('al-a'));
    });

    LautiMedia addPodcast(String cover) =>
        playlist.createMedia()..setRssForTest(cover);

    test('is the feed image for a single podcast item', () {
      addPodcast('https://example.com/a.jpg');
      expect(
          playlist.singleAlbumCoverArtId, equals('https://example.com/a.jpg'));
    });

    test('is null for podcasts with different covers or a mixed type', () {
      addPodcast('https://example.com/a.jpg');
      addPodcast('https://example.com/b.jpg');
      expect(playlist.singleAlbumCoverArtId, isNull);
    });

    test('is null when a podcast has no image', () {
      addPodcast('');
      expect(playlist.singleAlbumCoverArtId, isNull);
    });

    LautiMedia addLocal(String cover) => playlist.createMedia()
      ..setLocalForTest('/music/${playlist.media.length}.mp3', cover);

    test('is the embedded cover when all local files share it', () {
      addLocal('local_abc');
      addLocal('local_abc');
      expect(playlist.singleAlbumCoverArtId, equals('local_abc'));
    });

    test('is null for local files with different or missing covers', () {
      addLocal('local_abc');
      addLocal('local_def');
      expect(playlist.singleAlbumCoverArtId, isNull);
    });

    test('is null for a local file without an embedded cover', () {
      addLocal('');
      expect(playlist.singleAlbumCoverArtId, isNull);
    });

    test('is null when local files are mixed with podcasts', () {
      addLocal('https://example.com/a.jpg');
      addPodcast('https://example.com/a.jpg');
      expect(playlist.singleAlbumCoverArtId, isNull);
    });

    test('switching an item to another type clears its album', () {
      final media = addSong('a');
      media.rssUrl = 'https://example.com/feed.xml';
      expect(media.albumId, isEmpty);
      expect(media.coverArtId, isEmpty);
    });
  });

  group('Feature: editing a playlist', () {
    test('Scenario: removing the last item also clears the playlist name', () {
      playlist.name = 'Bedtime';
      final a = playlist.createMedia()..localUrl = '/music/a.mp3';

      playlist.deleteMedia(a);

      expect(playlist.media, isEmpty);
      expect(playlist.name, '');
    });

    test('Scenario: reordering moves an item and renumbers positions', () {
      final a = aLocalMedia(playlist, url: '/a.mp3');
      final b = aLocalMedia(playlist, url: '/b.mp3');
      final c = aLocalMedia(playlist, url: '/c.mp3');

      playlist.reorderMedia(c, 0);

      expect(playlist.media.map((m) => m.mediaId),
          [c.mediaId, a.mediaId, b.mediaId]);
      expect(playlist.media.map((m) => m.position), [0, 1, 2]);
    });

    test('Scenario: listeners hear about every change', () {
      var calls = 0;
      playlist.onModify(() => calls++);

      playlist.name = 'x';
      playlist.sort = PlaylistSort.shuffle;
      aLocalMedia(playlist);

      expect(calls, greaterThanOrEqualTo(3));
    });

    test('Scenario: a Record slot is a media item of type record, no audio yet',
        () {
      final slot = aRecordPlaceholder(playlist);

      expect(slot.type, LautiMediaType.record);
      expect(slot.url, isEmpty);
      expect(playlist.media, [slot]);
    });

    test('Scenario: a recorded file is stored on the Record slot', () {
      final slot = aRecordPlaceholder(playlist);

      slot.recordedFileUrl = '/rec/1.m4a';

      expect(slot.url, '/rec/1.m4a');
      expect(slot.type, LautiMediaType.record);
    });

    test('Scenario: a playlist with a webview item is reported as webview', () {
      playlist.createMedia().mediaType = LautiMediaType.webview;
      expect(playlist.isWebview(), isTrue);
    });
  });
}
