import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_audio.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/datamodel/lauti_set.dart';
import 'package:lauti/storage/lauti_db.dart';
import 'package:lauti/storage/lauti_repository.dart';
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

  test('Set rssUrl loads name from feed', () async {
    final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1);

    final completer = Completer<void>();
    media.onAsyncModifyCompleted(() {
      if (!completer.isCompleted) completer.complete();
    });

    media.rssUrl =
        'https://www.deutschlandfunk.de/deutschlandfunk-der-rest-ist-geschichte-100.xml';

    await completer.future.timeout(const Duration(seconds: 15));

    expect(media.isAsyncModifyInProgress, isFalse);
    expect(media.name, equals('Der Rest ist Geschichte'));
  });

  test(
      'adding a feed fetches it once, so its name is set before anyone is told',
      () async {
    // The new item's row calls refreshRssInfoIfMissing right after rssUrl is
    // set. That second fetch used to finish first and notify while the name
    // was still empty, and the add flow then dropped the feed as unreachable.
    var requests = 0;
    final release = Completer<void>();
    final client = MockClient((request) async {
      requests++;
      await release.future;
      return http.Response(
          '<rss><channel><title>Kids Feed</title>'
          '<itunes:image href="https://example.com/cover.jpg"/>'
          '</channel></rss>',
          200);
    });

    await http.runWithClient(() async {
      final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1);
      final namesSeen = <String>[];
      media.onAsyncModifyCompleted(() => namesSeen.add(media.name));

      media.rssUrl = 'https://example.com/feed.xml';
      final rowRefresh = media.refreshRssInfoIfMissing();
      release.complete();
      await rowRefresh;
      await pumpEventQueue();

      expect(requests, 1);
      expect(namesSeen, isNotEmpty);
      expect(namesSeen, everyElement('Kids Feed'));
      expect(media.coverArtId, 'https://example.com/cover.jpg');
    }, () => client);
  });

  test('Set rssUrl with invalid URL sets name to empty', () async {
    final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1);

    final completer = Completer<void>();
    media.onAsyncModifyCompleted(() {
      if (!completer.isCompleted) completer.complete();
    });

    media.rssUrl = 'https://invalid-url-for-testing-12345.com/feed.xml';

    await completer.future.timeout(const Duration(seconds: 15));

    expect(media.isAsyncModifyInProgress, isFalse);
    expect(media.name, equals(''));
  });

  test('Set rssOption marks media as modified', () {
    final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1);

    expect(media.rssOption, equals(LautiRssOption.none));

    media.rssOption = LautiRssOption.random;

    expect(media.rssOption, equals(LautiRssOption.random));
    expect(media.modifyIndicator, equals(LautiModifyIndicator.update));
  });

  test('Set localUrl sets type and derives name from filename', () {
    final file = File('test/resources/audio/dummy.mp3');
    final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1);

    media.localUrl = file.absolute.path;

    expect(media.type, equals(LautiMediaType.local));
    expect(media.name, equals('dummy'));
  });

  group('Local file titles from tags', () {
    const tagged = 'test/resources/audio/tagged.mp3';
    const untagged = 'test/resources/audio/dummy.mp3';

    test('readTrackTags reads title and artist', () {
      expect(readTrackTags(tagged),
          (title: 'Gute Nacht', artist: 'Die Sandmänner'));
    });

    test('readTrackTags gives nulls without tags or file', () {
      expect(readTrackTags(untagged), (title: null, artist: null));
      expect(readTrackTags('/no/such/file.mp3'), (title: null, artist: null));
    });

    test('blank tags count as missing, so the file name is used', () {
      const blank = 'test/resources/audio/blank_tags.mp3';
      expect(readTrackTags(blank), (title: null, artist: null));
      final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1)
        ..localUrl = blank;
      expect(media.name, 'blank_tags');
    });

    test('a local file is named after its title tag', () {
      final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1)
        ..localUrl = tagged;
      expect(media.name, 'Gute Nacht');
    });

    test('without a title tag the file name is used', () {
      final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1)
        ..localUrl = untagged;
      expect(media.name, 'dummy');
    });

    test('an older item named after its file takes the tag title once',
        () async {
      final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1)
        ..localUrl = tagged
        ..name = 'tagged';
      playlist.name = 'tagged';
      await media.refreshLocalTitleIfMissing();
      expect(media.name, 'Gute Nacht');
      expect(playlist.name, 'Gute Nacht');
    });

    test('a name the user chose is kept', () async {
      final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1)
        ..localUrl = tagged
        ..name = 'Mein Lied';
      await media.refreshLocalTitleIfMissing();
      expect(media.name, 'Mein Lied');
    });
  });

  test('Set localUrl loads duration via audio backend', () async {
    final file = File('test/resources/audio/dummy.mp3');
    final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1);

    media.localUrl = file.absolute.path;

    final completer = Completer<void>();
    media.onAsyncModifyCompleted(() {
      if (!completer.isCompleted) completer.complete();
    });

    await completer.future.timeout(const Duration(seconds: 15));

    expect(media.durationInSeconds, closeTo(1.0, 0.1));
  });

  test('markAsRecordPlaceholder sets type with no audio yet', () {
    final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1);

    media.markAsRecordPlaceholder(name: 'Voice message');

    expect(media.type, equals(LautiMediaType.record));
    expect(media.name, equals('Voice message'));
    expect(media.url, equals(''));
    expect(media.durationInSeconds, equals(0));
  });

  test('recordedFileUrl updates the file behind a Record slot and its duration',
      () async {
    final file = File('test/resources/audio/dummy.mp3');
    final media = LautiMedia(playlist: playlist, mediaId: 1, position: 1);
    media.markAsRecordPlaceholder(name: 'Voice message');

    final completer = Completer<void>();
    media.onAsyncModifyCompleted(() {
      if (!completer.isCompleted) completer.complete();
    });

    media.recordedFileUrl = file.absolute.path;

    await completer.future.timeout(const Duration(seconds: 15));

    expect(media.type, equals(LautiMediaType.record));
    expect(media.url, equals(file.absolute.path));
    expect(media.durationInSeconds, closeTo(1.0, 0.1));
  });

  test('record media type round-trips through the repository', () async {
    final media = LautiMedia(playlist: playlist, mediaId: 42, position: 1);
    media.markAsRecordPlaceholder(name: 'Voice message');
    await playlist.saveToDb();
    await media.saveToDb();

    final records =
        await LautiRepository.instance.loadMedia(playlist.playlistId);
    final loaded = records.singleWhere((r) => r.mediaId == 42);

    expect(loaded.type, equals(LautiMediaType.record));
    expect(loaded.name, equals('Voice message'));
    expect(loaded.url, equals(''));
  });

  test('setSubsonicSong stores the artist', () async {
    final media = LautiMedia(playlist: playlist, mediaId: 8, position: 1);
    media.setSubsonicSong(songId: 'song-2', title: 'Song', artist: 'Rolf');
    await media.saveToDb();

    final records =
        await LautiRepository.instance.loadMedia(playlist.playlistId);
    final loaded = records.singleWhere((r) => r.mediaId == 8);
    expect(loaded.artist, 'Rolf');
    expect(LautiMedia.fromRecord(playlist: playlist, record: loaded).artist,
        'Rolf');
  });

  test('setSubsonicSong stores the song duration', () async {
    final media = LautiMedia(playlist: playlist, mediaId: 7, position: 1);
    media.setSubsonicSong(
        songId: 'song-1',
        title: 'Song',
        artist: 'Artist',
        durationInSeconds: 185);
    await media.saveToDb();

    final records =
        await LautiRepository.instance.loadMedia(playlist.playlistId);
    final loaded = records.singleWhere((r) => r.mediaId == 7);

    expect(loaded.type, equals(LautiMediaType.subsonic));
    expect(loaded.url, equals('song-1'));
    expect(loaded.durationInSeconds, equals(185));
  });
}
