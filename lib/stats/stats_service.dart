import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lifetime app usage stats — total cards played, total playback time, and
/// total money donated via the Play Store. Unlike `History` (which prunes to
/// the most recent 200 plays), these counters are never pruned; they persist
/// for the life of the install via `shared_preferences`, following the same
/// pattern as `SupportService`/`NavidromeService`.
class StatsService {
  static StatsService? _instance;
  static StatsService get instance => _instance ??= StatsService._();
  StatsService._();

  static const _keyCardsPlayed = 'stats_total_cards_played';
  static const _keyPlaybackSeconds = 'stats_total_playback_seconds';
  static const _keyDonatedCents = 'stats_total_donated_cents';

  int _totalCardsPlayed = 0;
  int _totalPlaybackSeconds = 0;
  int _totalDonatedCents = 0;
  bool _initialized = false;
  final List<VoidCallback> _onModify = [];

  int get totalCardsPlayed => _totalCardsPlayed;
  Duration get totalPlaybackDuration => Duration(seconds: _totalPlaybackSeconds);
  double get totalDonatedEuros => _totalDonatedCents / 100;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    final prefs = await SharedPreferences.getInstance();
    _totalCardsPlayed = prefs.getInt(_keyCardsPlayed) ?? 0;
    _totalPlaybackSeconds = prefs.getInt(_keyPlaybackSeconds) ?? 0;
    _totalDonatedCents = prefs.getInt(_keyDonatedCents) ?? 0;
  }

  Future<void> incrementCardsPlayed() async {
    _totalCardsPlayed++;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyCardsPlayed, _totalCardsPlayed);
    _notifyModify();
  }

  Future<void> addPlaybackDuration(Duration d) async {
    if (d <= Duration.zero) return;
    _totalPlaybackSeconds += d.inSeconds;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyPlaybackSeconds, _totalPlaybackSeconds);
    _notifyModify();
  }

  Future<void> addDonation(double euros) async {
    _totalDonatedCents += (euros * 100).round();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyDonatedCents, _totalDonatedCents);
    _notifyModify();
  }

  void onModify(VoidCallback callback) => _onModify.add(callback);

  void offModify(VoidCallback callback) => _onModify.remove(callback);

  void _notifyModify() {
    for (final callback in _onModify) {
      callback();
    }
  }

  /// Test-only: reset in-memory state and force a fresh load on next
  /// `initialize()`.
  @visibleForTesting
  void resetForTest() {
    _instance = null;
  }
}
