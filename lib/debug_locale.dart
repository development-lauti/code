import 'package:flutter/material.dart';
import 'package:lauti/lauti_tile.dart'
    show RowChevron, SettingsIconAvatar, kRowChevronGap, kSettingsRowPadding;

/// Debug-only app language override (null = system default). Not persisted.
class DebugLocale {
  static final ValueNotifier<Locale?> locale = ValueNotifier<Locale?>(null);

  /// Hides [DebugLanguageListTile] (the journey videos run in debug mode).
  static bool hideTile = false;
}

const _languageNames = {
  'en': 'English',
  'de': 'Deutsch',
  'es': 'Español',
  'fr': 'Français',
};

class DebugLanguageListTile extends StatelessWidget {
  const DebugLanguageListTile({super.key});

  Future<void> _pick(BuildContext context) async {
    final current = DebugLocale.locale.value;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('System default'),
              selected: current == null,
              onTap: () {
                DebugLocale.locale.value = null;
                Navigator.pop(sheetContext);
              },
            ),
            for (final entry in _languageNames.entries)
              ListTile(
                title: Text(entry.value),
                selected: current?.languageCode == entry.key,
                onTap: () {
                  DebugLocale.locale.value = Locale(entry.key);
                  Navigator.pop(sheetContext);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      child: InkWell(
        onTap: () => _pick(context),
        child: Padding(
          padding: kSettingsRowPadding,
          child: Row(
            children: [
              SettingsIconAvatar('setting:language', Icons.language),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Language (debug)',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const SizedBox(height: 6),
                    ValueListenableBuilder<Locale?>(
                      valueListenable: DebugLocale.locale,
                      builder: (_, value, __) => Text(
                          value == null
                              ? 'System default'
                              : _languageNames[value.languageCode] ??
                                  value.languageCode,
                          style: const TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: kRowChevronGap),
              const RowChevron(),
            ],
          ),
        ),
      ),
    );
  }
}
