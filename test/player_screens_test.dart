import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_media.dart';
import 'package:lauti/datamodel/lauti_playlist.dart';
import 'package:lauti/lauti_tile.dart';
import 'package:lauti/pages/lauti_player_page.dart';
import 'package:lauti/stats/stats_service.dart';
import 'package:lauti/storage/lauti_repository.dart';
import 'package:lauti/widgets/audio_player_bar.dart';

import 'support/builders.dart';
import 'support/fakes.dart';
import 'support/harness.dart';
import 'support/pump_app.dart';

/// Audio fake with live streams and a current item, recording transport taps.
class _BarAudio extends FakeLautiAudio {
  final position = StreamController<Duration>.broadcast(sync: true);
  final duration = StreamController<Duration?>.broadcast(sync: true);
  final index = StreamController<int?>.broadcast(sync: true);
  final List<void Function(bool)> _playPause = [];
  LautiMedia? media;
  bool playing = false;
  final calls = <String>[];

  @override
  LautiMedia? get currentMedia => media;
  @override
  Stream<Duration> get positionStream => position.stream;
  @override
  Stream<Duration?> get durationStream => duration.stream;
  @override
  Stream<int?> get currentIndexStream => index.stream;
  @override
  bool isPlaying() => playing;
  @override
  void registerOnPlayPause(void Function(bool) cb) => _playPause.add(cb);
  @override
  void deregisterOnPlayPause(void Function(bool) cb) => _playPause.remove(cb);
  @override
  Future<void> seekToPrevious() async => calls.add('previous');
  @override
  Future<void> seekToNext() async => calls.add('next');
  @override
  Future<void> seekRelative(Duration offset) async =>
      calls.add('seek ${offset.inSeconds}');
  @override
  Future<void> playOrPause() async {
    calls.add('playOrPause');
    playing = !playing;
    for (final cb in List.of(_playPause)) {
      cb(playing);
    }
  }
}

void main() {
  final h = useLautiHarness();

  Future<void> real(WidgetTester tester, FutureOr<void> Function() body) async {
    await tester.runAsync(() async {
      await body();
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
  }

  Future<Lauti> givenLauti(WidgetTester tester) async {
    late Lauti lauti;
    await real(tester, () async {
      lauti = Lauti();
      await lauti.currentSet.load();
    });
    return lauti;
  }

  /// Scans [cardId] so the set holds it, optionally with one local media item.
  Future<LautiPlaylist> givenCard(WidgetTester tester, Lauti lauti, String cardId,
      {String? media}) async {
    late LautiPlaylist playlist;
    await real(tester, () async {
      h.nfc.attachCard(cardId);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      playlist =
          lauti.currentSet.cards.firstWhere((c) => c.cardId == cardId).playlist;
      if (media != null) aLocalMedia(playlist, url: '/m/$media.mp3', name: media);
    });
    return playlist;
  }

  /// Seeds a history row [ago] in the past and reloads history from the DB.
  Future<void> givenPlayed(WidgetTester tester, Lauti lauti, String cardId,
      String name, Duration ago,
      {int? playlistId}) async {
    await real(tester, () async {
      await LautiRepository.instance.addHistory(HistoryRecord(
        playlistId: playlistId ?? cardId.hashCode,
        playlistName: name,
        cardId: cardId,
        setId: '',
        playedAt: DateTime.now().subtract(ago),
      ));
    });
  }

  Future<void> loadHistory(WidgetTester tester, Lauti lauti) =>
      real(tester, lauti.history.loadFromDb);

  group('Feature: History page', () {
    testWidgets('Scenario: nothing played yet → empty state', (tester) async {
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      expect(find.text('No media has been played yet.'), findsOneWidget);
      expect(find.text('YOUR STATS'), findsNothing);
      expect(find.byType(LautiSectionHeader), findsNothing);
    });

    testWidgets('Scenario: played playlists listed newest first with relative time',
        (tester) async {
      final lauti = await givenLauti(tester);
      await givenPlayed(tester, lauti, 'a', 'Bedtime', const Duration(hours: 3));
      await givenPlayed(tester, lauti, 'b', 'Dinosaurs', const Duration(minutes: 5));
      await givenPlayed(tester, lauti, 'c', 'Old one', const Duration(days: 150));
      await loadHistory(tester, lauti);
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      expect(find.text('LAST PLAYED'), findsOneWidget);
      final last = tester.getTopLeft(find.text('LAST PLAYED')).dy;
      final dino = tester.getTopLeft(find.text('Dinosaurs').last).dy;
      final bed = tester.getTopLeft(find.text('Bedtime').last).dy;
      expect(dino, lessThan(bed));
      expect(dino, greaterThan(last));
      expect(find.textContaining('5 min ago'), findsOneWidget);
      expect(find.textContaining('3 h ago'), findsOneWidget);
      expect(find.textContaining('>99 d ago'), findsOneWidget);
    });

    testWidgets('Scenario: a nameless playlist is shown as "Unnamed Playlist"',
        (tester) async {
      final lauti = await givenLauti(tester);
      await givenPlayed(tester, lauti, 'a', '', const Duration(minutes: 1));
      await loadHistory(tester, lauti);
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      expect(find.text('Unnamed Playlist'), findsWidgets);
    });

    testWidgets('Scenario: Top 5 this week counts plays and ignores older ones',
        (tester) async {
      final lauti = await givenLauti(tester);
      for (var i = 0; i < 3; i++) {
        await givenPlayed(tester, lauti, 'a', 'Bedtime', Duration(hours: i + 1),
            playlistId: 1);
      }
      await givenPlayed(tester, lauti, 'b', 'Dinosaurs', const Duration(hours: 5),
          playlistId: 2);
      await givenPlayed(tester, lauti, 'c', 'Ancient', const Duration(days: 20),
          playlistId: 3);
      await loadHistory(tester, lauti);
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      expect(find.text('TOP 5 – THIS WEEK'), findsOneWidget);
      // Bedtime: once under Top 5 (count 3), once under Last Played (deduped).
      expect(find.text('Bedtime'), findsNWidgets(2));
      expect(find.text(' 3'), findsOneWidget);
      // Ancient only appears under Last Played.
      expect(find.text('Ancient'), findsOneWidget);
      final top = tester.getTopLeft(find.text('TOP 5 – THIS WEEK')).dy;
      final lastHeader = tester.getTopLeft(find.text('LAST PLAYED')).dy;
      final ancient = tester.getTopLeft(find.text('Ancient')).dy;
      expect(ancient, greaterThan(lastHeader));
      expect(lastHeader, greaterThan(top));
    });

    testWidgets('Scenario: Last Played lists each playlist once', (tester) async {
      final lauti = await givenLauti(tester);
      await givenPlayed(tester, lauti, 'a', 'Bedtime', const Duration(days: 20),
          playlistId: 1);
      await givenPlayed(tester, lauti, 'a', 'Bedtime', const Duration(days: 21),
          playlistId: 1);
      await loadHistory(tester, lauti);
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      expect(find.text('Bedtime'), findsOneWidget);
    });

    testWidgets('Scenario: playing a card while the page is open adds a row',
        (tester) async {
      final lauti = await givenLauti(tester);
      final playlist = await givenCard(tester, lauti, 'card-1', media: 'Story');
      await real(tester, () async {
        playlist.name = 'Story time';
      });
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));
      expect(find.text('No media has been played yet.'), findsOneWidget);

      await real(tester, () => lauti.history.addPlaylist(playlist));
      await tester.pumpAndSettle();

      expect(find.text('No media has been played yet.'), findsNothing);
      expect(find.text('Story time'), findsWidgets);
      expect(find.textContaining('just now'), findsWidgets);
    });

    testWidgets('Scenario: a row whose card was deleted is flagged "deleted"',
        (tester) async {
      final lauti = await givenLauti(tester);
      await givenPlayed(tester, lauti, 'gone', 'Lost tale', const Duration(hours: 1));
      await loadHistory(tester, lauti);
      await real(tester, () async {});
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));
      await real(tester, () async {});
      await tester.pumpAndSettle();

      expect(find.textContaining('deleted'), findsWidgets);
    });

    testWidgets('Scenario: editing a played playlist flags its row "changed"',
        (tester) async {
      final lauti = await givenLauti(tester);
      final playlist =
          await givenCard(tester, lauti, 'card-1', media: 'One');
      await real(tester, () async => lauti.history.addPlaylist(playlist));
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));
      await real(tester, () async {});
      await tester.pumpAndSettle();
      expect(find.textContaining('changed'), findsNothing);

      await real(tester, () async => aLocalMedia(playlist, url: '/m/two.mp3'));
      // The page re-checks its rows whenever history or stats change.
      await real(tester, () => StatsService.instance.incrementCardsPlayed());
      await real(tester, () async {});
      await tester.pumpAndSettle();

      expect(find.textContaining('changed'), findsWidgets);
    });

    testWidgets('Scenario: a row of a single-album card shows its cover',
        (tester) async {
      final lauti = await givenLauti(tester);
      final playlist = await givenCard(tester, lauti, 'card-1');
      await real(tester, () async {
        aSubsonicMedia(playlist, albumId: 'al-1', coverArtId: 'cover-1');
        lauti.history.addPlaylist(playlist);
      });
      // Reload from the DB so the row only knows the playlist by id.
      await loadHistory(tester, lauti);
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));
      await real(tester, () async {});
      await tester.pump();

      expect(
          find.byWidgetPredicate((w) =>
              w is CoverArtAvatar &&
              w.id == 'card-1' &&
              w.coverArtId == 'cover-1'),
          findsWidgets);
    });

    testWidgets('Scenario: tapping a row opens that playlist', (tester) async {
      final lauti = await givenLauti(tester);
      final playlist = await givenCard(tester, lauti, 'card-1', media: 'Story');
      await real(tester, () async => lauti.history.addPlaylist(playlist));
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      await tester.tap(find.byType(InkWell).first);
      await tester.pumpAndSettle();

      expect(find.byType(PlaylistWidget), findsOneWidget);
      expect(find.text('Story'), findsWidgets);
    });

    testWidgets('Scenario: tapping a deleted row does not navigate',
        (tester) async {
      final lauti = await givenLauti(tester);
      await givenPlayed(tester, lauti, 'gone', 'Lost tale', const Duration(hours: 1));
      await loadHistory(tester, lauti);
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      await tester.tap(find.byType(InkWell).first);
      await real(tester, () async {});
      await tester.pumpAndSettle();

      expect(find.byType(PlaylistWidget), findsNothing);
    });

    testWidgets('Scenario: scrolling to the end loads more rows', (tester) async {
      final lauti = await givenLauti(tester);
      for (var i = 0; i < 25; i++) {
        await givenPlayed(tester, lauti, 'c$i', 'Tale $i', Duration(days: 10 + i),
            playlistId: 100 + i);
      }
      await loadHistory(tester, lauti);
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      final list = find.byType(Scrollable).first;
      expect(find.text('Tale 12', skipOffstage: false), findsNothing);

      await tester.dragUntilVisible(
          find.text('Tale 9'), list, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
          find.text('Tale 12'), list, const Offset(0, -300));
      await tester.pumpAndSettle();

      expect(find.text('Tale 12'), findsOneWidget);
    });
  });

  group('Feature: Lifetime stats on the History page', () {
    testWidgets('Scenario: no stats section before the first card was played',
        (tester) async {
      final lauti = await givenLauti(tester);
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      expect(find.text('YOUR STATS'), findsNothing);
    });

    testWidgets('Scenario: stats show cards, time and cost per hour',
        (tester) async {
      final lauti = await givenLauti(tester);
      await real(tester, () async {
        for (var i = 0; i < 3; i++) {
          await StatsService.instance.incrementCardsPlayed();
        }
        await StatsService.instance
            .addPlaybackDuration(const Duration(hours: 2, minutes: 5, seconds: 7));
        await StatsService.instance.addDonation(5);
      });
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      expect(find.text('YOUR STATS'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('cards played'), findsOneWidget);
      expect(find.text('2:05:07 h'), findsOneWidget);
      expect(find.text('playback time'), findsOneWidget);
      expect(find.text('€2.40/h'), findsOneWidget);
      expect(find.text('costs'), findsOneWidget);
      // Stats stay visible with an otherwise empty history.
      expect(find.text('No media has been played yet.'), findsOneWidget);
    });

    testWidgets('Scenario: short play time is mm:ss and no donation shows 0 cost',
        (tester) async {
      final lauti = await givenLauti(tester);
      await real(tester, () async {
        await StatsService.instance.incrementCardsPlayed();
        await StatsService.instance.addPlaybackDuration(const Duration(seconds: 75));
      });
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      expect(find.text('01:15 min'), findsOneWidget);
      expect(find.text('€0.00/h'), findsOneWidget);
    });

    testWidgets('Scenario: cost is a dash while nothing has played for a while',
        (tester) async {
      final lauti = await givenLauti(tester);
      await real(tester, () => StatsService.instance.incrementCardsPlayed());
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));

      expect(find.text('–'), findsOneWidget);
    });

    testWidgets('Scenario: stats update live while the page is open',
        (tester) async {
      final lauti = await givenLauti(tester);
      await real(tester, () => StatsService.instance.incrementCardsPlayed());
      await pumpLauti(tester, LautiPlayerPage(lauti: lauti));
      expect(find.text('1'), findsOneWidget);

      await real(tester, () => StatsService.instance.incrementCardsPlayed());
      await tester.pumpAndSettle();

      expect(find.text('2'), findsOneWidget);
    });
  });

  group('Feature: Audio player bar', () {
    late _BarAudio audio;

    Future<Lauti> givenBar(WidgetTester tester,
        {String? title, bool playing = false}) async {
      audio = _BarAudio();
      h.audio = audio;
      final lauti = await givenLauti(tester);
      if (title != null) {
        final playlist = await givenCard(tester, lauti, 'card-1');
        late LautiMedia media;
        await real(tester, () async {
          media = aLocalMedia(playlist, url: '/m/t.mp3', name: title);
        });
        audio.media = media;
      }
      audio.playing = playing;
      await pumpLauti(tester, AudioPlayerBar(lauti: lauti));
      return lauti;
    }

    testWidgets('Scenario: nothing loaded → no controls', (tester) async {
      await givenBar(tester);

      expect(find.byType(IconButton), findsNothing);
    });

    testWidgets('Scenario: a loaded item shows title, 00:00 / 00:00 and controls',
        (tester) async {
      await givenBar(tester, title: 'Moon Tales');

      expect(find.text('Moon Tales'), findsOneWidget);
      expect(find.text('00:00 / 00:00'), findsOneWidget);
      expect(find.byIcon(Icons.skip_previous), findsOneWidget);
      expect(find.byIcon(Icons.fast_rewind), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.fast_forward), findsOneWidget);
      expect(find.byIcon(Icons.skip_next), findsOneWidget);
    });

    testWidgets('Scenario: position and duration streams update the time',
        (tester) async {
      await givenBar(tester, title: 'Moon Tales');

      audio.duration.add(const Duration(minutes: 3, seconds: 20));
      audio.position.add(const Duration(seconds: 65));
      await tester.pump();

      expect(find.text('01:05 / 03:20'), findsOneWidget);
    });

    testWidgets('Scenario: items of an hour or more show hours', (tester) async {
      await givenBar(tester, title: 'Long story');

      audio.duration.add(const Duration(hours: 1, minutes: 2, seconds: 3));
      audio.position.add(const Duration(minutes: 5));
      await tester.pump();

      expect(find.text('00:05:00 / 01:02:03'), findsOneWidget);
    });

    testWidgets('Scenario: play/pause toggles the icon', (tester) async {
      await givenBar(tester, title: 'Moon Tales');

      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();
      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsNothing);

      await tester.tap(find.byIcon(Icons.pause));
      await tester.pump();
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(audio.calls, ['playOrPause', 'playOrPause']);
    });

    testWidgets('Scenario: bar opened while already playing shows pause',
        (tester) async {
      await givenBar(tester, title: 'Moon Tales', playing: true);

      expect(find.byIcon(Icons.pause), findsOneWidget);
    });

    testWidgets('Scenario: skip and seek buttons drive the player',
        (tester) async {
      await givenBar(tester, title: 'Moon Tales');

      await tester.tap(find.byIcon(Icons.skip_previous));
      await tester.tap(find.byIcon(Icons.fast_rewind));
      await tester.tap(find.byIcon(Icons.fast_forward));
      await tester.tap(find.byIcon(Icons.skip_next));

      expect(audio.calls, ['previous', 'seek -15', 'seek 15', 'next']);
    });

    testWidgets('Scenario: next item in the playlist changes the title',
        (tester) async {
      final lauti = await givenBar(tester, title: 'Part one');
      final playlist = lauti.currentSet.cards.first.playlist;
      late LautiMedia second;
      await real(tester, () async {
        second = aLocalMedia(playlist, url: '/m/2.mp3', name: 'Part two');
      });

      audio.media = second;
      audio.index.add(1);
      await tester.pump();

      expect(find.text('Part two'), findsOneWidget);
      expect(find.text('Part one'), findsNothing);
    });

    testWidgets('Scenario: leaving the page releases the player callbacks',
        (tester) async {
      await givenBar(tester, title: 'Moon Tales');

      await tester.pumpWidget(const SizedBox());

      expect(audio._playPause, isEmpty);
      // Late stream events after dispose must not throw.
      audio.position.add(const Duration(seconds: 1));
      await tester.pump();
    });
  });
}
