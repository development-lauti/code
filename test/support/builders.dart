import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/datamodel/lauti_set.dart';

/// In-memory (not yet persisted) domain objects for scenarios that only need
/// "a card with some media". Requires [useLautiHarness] to be active.

LautiSet aSet({Lauti? lauti, String setId = 'set-1'}) =>
    LautiSet(lauti: lauti ?? Lauti(), setId: setId);

LautiCard aCard({LautiSet? set, String cardId = 'card-1'}) =>
    LautiCard.create(set: set ?? aSet(), cardId: cardId);

LautiMedia aLocalMedia(LautiPlaylist playlist,
    {String url = '/music/a.mp3', String? name}) {
  final media = playlist.createMedia()..localUrl = url;
  if (name != null) media.name = name;
  return media;
}

LautiMedia aSubsonicMedia(LautiPlaylist playlist,
    {String songId = 'song-1',
    String title = 'Song',
    String artist = 'Artist',
    String albumId = '',
    String coverArtId = ''}) {
  final media = playlist.createMedia();
  media.setSubsonicSong(
    songId: songId,
    title: title,
    artist: artist,
    albumId: albumId,
    coverArtId: coverArtId,
  );
  return media;
}

LautiMedia anRssMedia(LautiPlaylist playlist,
    {String coverArtId = 'https://example.com/cover.jpg'}) {
  final media = playlist.createMedia();
  media.setRssForTest(coverArtId);
  return media;
}

LautiMedia aRecordPlaceholder(LautiPlaylist playlist,
    {String name = 'Record audio'}) {
  final media = playlist.createMedia();
  media.markAsRecordPlaceholder(name: name);
  return media;
}
