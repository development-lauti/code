// coverage:ignore-file
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lauti/lauti_tile.dart' show SettingsIconAvatar;
import 'package:lauti/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _channel = MethodChannel('lauti/kiosk');

/// Whether entering Kids Mode should also engage the OS-level kiosk lock
/// (Android screen pinning via [safeKioskEnter]/[safeKioskExit]). Persisted
/// via `shared_preferences`; defaults to `false` — it's an opt-in extra, not
/// something every user expects when first trying Kids Mode.
class KioskModeSettings {
  static const _prefsKey = 'kiosk_mode_enabled';
  static bool _enabled = false;

  static Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_prefsKey) ?? false;
  }

  static bool get isEnabled => _enabled;

  static Future<void> setEnabled(bool value) async {
    _enabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);
  }
}

Future<void> safeKioskEnter() async {
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  if (!Platform.isAndroid || !KioskModeSettings.isEnabled) return;
  try {
    await _channel.invokeMethod<void>('enter');
  } catch (e, st) {
    debugPrint('Kiosk enter failed: $e\n$st');
  }
}

Future<void> safeKioskExit() async {
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  if (!Platform.isAndroid || !KioskModeSettings.isEnabled) return;
  try {
    await _channel.invokeMethod<void>('exit');
  } catch (e, st) {
    debugPrint('Kiosk exit failed: $e\n$st');
  }
}

/// Extras-page settings tile with a title, a one-liner description, and a
/// trailing [Switch] for [KioskModeSettings.isEnabled]. Unlike
/// `MusicServerListTile`/`PasswordListTile` it has no subscreen to navigate
/// to — the toggle is the whole interaction.
class KioskModeListTile extends StatefulWidget {
  const KioskModeListTile({super.key});

  @override
  State<KioskModeListTile> createState() => _KioskModeListTileState();
}

class _KioskModeListTileState extends State<KioskModeListTile> {
  late bool _enabled = KioskModeSettings.isEnabled;

  void _toggle(bool value) {
    setState(() => _enabled = value);
    KioskModeSettings.setEnabled(value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          SettingsIconAvatar('setting:kiosk', Icons.phonelink_lock,
              iconOffset: const Offset(-2.3, 0)),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.titleKioskMode,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    overflow: TextOverflow.ellipsis,
                  ),
                  maxLines: 1,
                ),
                const SizedBox(height: 6),
                Text(l10n.textKioskModeDescription),
              ],
            ),
          ),
          Switch(value: _enabled, onChanged: _toggle),
        ],
      ),
    );
  }
}
