import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/enums.dart';
import 'package:lauti/sync/set_snapshot.dart';

void main() {
  group('Feature: coupled sets carry the playlist playback settings', () {
    SnapshotCard card(
            {PlaylistRepeat repeat = PlaylistRepeat.once,
            bool resume = false}) =>
        SnapshotCard(
          cardId: 'c1',
          lastAttached: DateTime(2026),
          playlistName: 'Bedtime',
          repeat: repeat,
          resumeEnabled: resume,
        );

    test('Scenario: repeat and resume round-trip through the snapshot', () {
      final json = card(repeat: PlaylistRepeat.repeat, resume: true).toJson();
      final back = SnapshotCard.fromJson(json);

      expect(back.repeat, PlaylistRepeat.repeat);
      expect(back.resumeEnabled, isTrue);
    });

    test('Scenario: snapshots from older versions play once from the top', () {
      final json = card().toJson();
      final playlist = json['playlist'] as Map<String, dynamic>;
      playlist.remove('repeat');
      playlist.remove('resumeEnabled');
      final back = SnapshotCard.fromJson(json);

      expect(back.repeat, PlaylistRepeat.once);
      expect(back.resumeEnabled, isFalse);
    });

    test('Scenario: default settings keep the old signature', () {
      expect(card().signature, 'name=Bedtime\nsort=inOrder');
    });

    test('Scenario: changing repeat or resume changes the signature', () {
      final base = card().signature;
      expect(card(repeat: PlaylistRepeat.repeat).signature, isNot(base));
      expect(card(resume: true).signature, isNot(base));
    });
  });

  group('Feature: coupled sets carry the music server artist', () {
    test('Scenario: the artist round-trips and leaves the signature alone',
        () {
      const song = SnapshotMedia(
          position: 0,
          type: LautiMediaType.subsonic,
          url: 's1',
          artist: 'Rolf Zuckowski');
      final back = SnapshotMedia.fromJson(song.toJson(), 0);
      expect(back.artist, 'Rolf Zuckowski');

      SnapshotCard card(SnapshotMedia m) =>
          SnapshotCard(cardId: 'c1', lastAttached: DateTime(2026), media: [m]);
      expect(card(song).signature,
          card(const SnapshotMedia(
                  position: 0, type: LautiMediaType.subsonic, url: 's1'))
              .signature);
    });

    test('Scenario: snapshots from older versions have no artist', () {
      final json = const SnapshotMedia(
              position: 0, type: LautiMediaType.subsonic, url: 's1')
          .toJson();
      expect(json.containsKey('artist'), isFalse);
      expect(SnapshotMedia.fromJson(json, 0).artist, '');
    });
  });
}
