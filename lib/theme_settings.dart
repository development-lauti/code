// coverage:ignore-file
import 'package:flutter/material.dart';
import 'package:lauti/lauti_tile.dart' show SettingsIconAvatar;
import 'package:lauti/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light/dark appearance, persisted via `shared_preferences`. Defaults to
/// light. [mode] is listened to by the root `MaterialApp`.
class ThemeSettings {
  static const _prefsKey = 'dark_mode_enabled';
  static final ValueNotifier<ThemeMode> mode = ValueNotifier(ThemeMode.light);

  static Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    mode.value =
        (prefs.getBool(_prefsKey) ?? false) ? ThemeMode.dark : ThemeMode.light;
  }

  static bool get isDark => mode.value == ThemeMode.dark;

  static Future<void> setDark(bool value) async {
    mode.value = value ? ThemeMode.dark : ThemeMode.light;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);
  }
}

/// Extras-page tile with a trailing [Switch] for [ThemeSettings.isDark].
class DarkModeListTile extends StatelessWidget {
  const DarkModeListTile({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          SettingsIconAvatar('setting:dark_mode', Icons.dark_mode_outlined),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.titleDarkMode,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(l10n.textDarkModeDescription),
              ],
            ),
          ),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: ThemeSettings.mode,
            builder: (_, __, ___) => Switch(
                value: ThemeSettings.isDark, onChanged: ThemeSettings.setDark),
          ),
        ],
      ),
    );
  }
}

/// The app's light or dark theme. Kids Mode's card list always uses the dark
/// one, whatever the app's theme setting is.
ThemeData lautiTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
      seedColor: const Color.fromARGB(255, 163, 33, 0), brightness: brightness);
  return ThemeData(
    colorScheme: scheme,
    floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer),
    useMaterial3: true,
  );
}
