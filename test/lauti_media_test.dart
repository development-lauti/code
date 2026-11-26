import 'dart:async';
import 'dart:io';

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
