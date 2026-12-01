import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:lauti/card_id_settings.dart' show CardIdListTile;
import 'package:lauti/debug_locale.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/extras_password.dart' show PasswordListTile;
import 'package:lauti/kiosk_util.dart' show KioskModeListTile;
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/lauti_tile.dart'
    show
        LautiSectionHeader,
        RowChevron,
        SettingsIconAvatar,
        kRowChevronGap,
        kSettingsRowPadding;
import 'package:url_launcher/url_launcher.dart';
import 'package:lauti/navidrome/navidrome_settings_card.dart'
    show MusicServerListTile;
import 'package:lauti/support/support_widget.dart';
import 'package:lauti/theme_settings.dart' show DarkModeListTile;

class LautiExtrasPage extends StatefulWidget {
  final Lauti lauti;

  const LautiExtrasPage({super.key, required this.lauti});

  @override
  State<LautiExtrasPage> createState() => _LautiExtrasPageState();
}

class _LautiExtrasPageState extends State<LautiExtrasPage> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListView(
      children: [
        LautiSectionHeader(l10n.extrasGroupSupport),
        const SupportWidget(),
        LautiSectionHeader(l10n.extrasGroupAdvanced),
        PasswordListTile(lauti: widget.lauti),
        const KioskModeListTile(),
        const DarkModeListTile(),
        MusicServerListTile(lauti: widget.lauti),
        const CardIdListTile(),
        const AboutLautiListTile(),
        if (kDebugMode && !DebugLocale.hideTile) const DebugLanguageListTile(),
      ],
    );
  }
}

const _lautiSiteBase = 'https://development-lauti.github.io/lauti/';
const _lautiSiteLanguages = {'en', 'de', 'es', 'fr'};

class AboutLautiListTile extends StatelessWidget {
  const AboutLautiListTile({super.key});

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final code = l10n.localeName.split('_').first;
    final url =
        '$_lautiSiteBase${_lautiSiteLanguages.contains(code) ? code : 'en'}/';
    var ok = false;
    try {
      ok =
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) {
      messenger.showSnackBar(
          SnackBar(content: Text('${l10n.snackbarCantOpenLink}: $url')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Material(
      child: InkWell(
        onTap: () => _open(context),
        child: Padding(
          padding: kSettingsRowPadding,
          child: Row(
            children: [
              SettingsIconAvatar('setting:about', Icons.info_outline),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.textAboutLauti,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(l10n.textAboutLautiSubtitle,
                        style: const TextStyle(fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(width: kRowChevronGap),
              const RowChevron(icon: Icons.open_in_new, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
