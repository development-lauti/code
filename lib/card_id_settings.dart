import 'package:flutter/material.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_tile.dart'
    show SettingsIconAvatar, kSettingsRowPadding;
import 'package:shared_preferences/shared_preferences.dart';

/// A short, stable pseudo ID for [cardId]: FNV-1a 32-bit hash in base 36,
/// seven characters. Lets parents tell physical cards apart in the card list.
String shortCardId(String cardId) {
  int hash = 0x811c9dc5;
  for (int i = 0; i < cardId.length; i++) {
    hash ^= cardId.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  const alphabet = '0123456789abcdefghijklmnopqrstuvwxyz';
  final chars = List<String>.filled(7, '0');
  for (int i = 0; i < 7; i++) {
    chars[i] = alphabet[hash % 36];
    hash ~/= 36;
  }
  return chars.join();
}

/// Whether card rows show [shortCardId] before their details line. Persisted
/// via `shared_preferences`; off by default. Card rows listen to [visible].
class CardIdSettings {
  static const prefsKey = 'show_card_id';
  static final ValueNotifier<bool> visible = ValueNotifier(false);

  static Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    visible.value = prefs.getBool(prefsKey) ?? false;
  }

  static Future<void> setVisible(bool value) async {
    visible.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefsKey, value);
  }
}

/// Extras-page tile with a trailing [Switch] for [CardIdSettings.visible].
class CardIdListTile extends StatelessWidget {
  const CardIdListTile({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: kSettingsRowPadding,
      child: Row(
        children: [
          SettingsIconAvatar('setting:card_id', Icons.cookie_outlined),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.titleShowCardId,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(l10n.textShowCardIdDescription),
              ],
            ),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: CardIdSettings.visible,
            builder: (_, visible, __) =>
                Switch(value: visible, onChanged: CardIdSettings.setVisible),
          ),
        ],
      ),
    );
  }
}
