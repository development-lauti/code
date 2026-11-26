import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/stats/stats_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StatsService.instance.resetForTest();
  });

  test('totals start at zero before initialize', () {
    final stats = StatsService.instance;
    expect(stats.totalCardsPlayed, equals(0));
    expect(stats.totalPlaybackDuration, equals(Duration.zero));
    expect(stats.totalDonatedEuros, equals(0));
  });

  test('increments and accumulates in memory', () async {
    final stats = StatsService.instance;
    await stats.initialize();

    await stats.incrementCardsPlayed();
    await stats.incrementCardsPlayed();
    expect(stats.totalCardsPlayed, equals(2));

    await stats.addPlaybackDuration(const Duration(minutes: 90));
    await stats.addPlaybackDuration(const Duration(minutes: 30));
    expect(stats.totalPlaybackDuration, equals(const Duration(hours: 2)));

    await stats.addDonation(2);
    await stats.addDonation(5);
    expect(stats.totalDonatedEuros, equals(7));
  });

  test('addPlaybackDuration ignores zero/negative durations', () async {
    final stats = StatsService.instance;
    await stats.initialize();

    await stats.addPlaybackDuration(Duration.zero);
    await stats.addPlaybackDuration(const Duration(seconds: -5));
    expect(stats.totalPlaybackDuration, equals(Duration.zero));
  });

  test('persists across a fresh instance re-initialized from the same prefs',
      () async {
    final stats = StatsService.instance;
    await stats.initialize();
    await stats.incrementCardsPlayed();
    await stats.addPlaybackDuration(const Duration(minutes: 5));
    await stats.addDonation(10);

    // Simulate app restart: drop the singleton, but keep the same
    // (mocked) SharedPreferences backing store.
    StatsService.instance.resetForTest();
    final reloaded = StatsService.instance;
    await reloaded.initialize();

    expect(reloaded.totalCardsPlayed, equals(1));
    expect(reloaded.totalPlaybackDuration, equals(const Duration(minutes: 5)));
    expect(reloaded.totalDonatedEuros, equals(10));
  });

  test('notifies onModify listeners on every mutation', () async {
    final stats = StatsService.instance;
    await stats.initialize();

    int notifyCount = 0;
    void listener() => notifyCount++;
    stats.onModify(listener);

    await stats.incrementCardsPlayed();
    await stats.addPlaybackDuration(const Duration(seconds: 10));
    await stats.addDonation(1);
    expect(notifyCount, equals(3));

    stats.offModify(listener);
    await stats.incrementCardsPlayed();
    expect(notifyCount, equals(3));
  });
}
