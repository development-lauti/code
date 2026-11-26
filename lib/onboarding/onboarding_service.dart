import 'package:shared_preferences/shared_preferences.dart';

/// Tracks first-run onboarding progress. Follows the same singleton pattern as
/// `StatsService` / `NavidromeService`.
///
/// The inline product tour on the Cards page is active until Kids Mode has
/// been started at least once (`kidsModeStarted`). Which step is shown is
/// derived from live card/media state, so only this milestone is persisted.
class OnboardingService {
  static OnboardingService? _instance;
  static OnboardingService get instance =>
      _instance ??= OnboardingService._();
  OnboardingService._();

  static const _keyKidsModeCompleted = 'onboarding_kids_mode_completed';
  static const _keyKidsModeStarted = 'onboarding_kids_mode_started';

  bool _kidsModeCompleted = false;
  bool _kidsModeStarted = false;

  /// Whether the user has ever started Kids Mode and returned from it.
  bool get kidsModeCompleted => _kidsModeCompleted;

  /// Whether the user has ever started Kids Mode.
  bool get kidsModeStarted => _kidsModeStarted;

  /// Whether the inline tour should still be shown.
  bool get tourActive => !_kidsModeStarted;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _kidsModeCompleted = prefs.getBool(_keyKidsModeCompleted) ?? false;
    // Users who finished a Kids Mode round trip before the tour existed have
    // obviously started it.
    _kidsModeStarted =
        (prefs.getBool(_keyKidsModeStarted) ?? false) || _kidsModeCompleted;
  }

  Future<void> markKidsModeCompleted() async {
    await markKidsModeStarted();
    if (_kidsModeCompleted) return;
    _kidsModeCompleted = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyKidsModeCompleted, true);
    } catch (_) {
      // Best-effort — not worth failing a Kids Mode exit over.
    }
  }

  Future<void> markKidsModeStarted() async {
    if (_kidsModeStarted) return;
    _kidsModeStarted = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyKidsModeStarted, true);
    } catch (_) {
      // Best-effort — not worth failing over.
    }
  }

  /// Test seam: forget the milestones so a fresh-user flow can be re-exercised.
  void resetForTest() {
    _kidsModeCompleted = false;
    _kidsModeStarted = false;
  }
}
