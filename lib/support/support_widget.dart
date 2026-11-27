import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/message/msg.dart';
import 'package:lauti/support/donate_link.dart';
import 'package:lauti/support/support_service.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';
import 'package:url_launcher/url_launcher.dart';

/// The "Support Lauti" button on the Extras page. Opens a sheet offering the
/// donation amounts; tapping one starts the purchase.
class SupportWidget extends StatefulWidget {
  const SupportWidget({super.key});

  @override
  State<SupportWidget> createState() => _SupportWidgetState();
}

class _SupportWidgetState extends State<SupportWidget> {
  @override
  void initState() {
    super.initState();
    SupportService.instance.onChange(() {
      if (mounted) setState(() {});
    });
    SupportService.instance.onDonated(() {
      if (!mounted) return;
      Message(AppLocalizations.of(context)!.supportThankYou)
          .showSnackBar(context);
    });
    SupportService.instance.initialize().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    SupportService.instance.onDonated(null);
    super.dispose();
  }

  Future<void> _onPressed() => useDonateLink ? _openDonatePage() : _openSheet();

  Future<void> _openDonatePage() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(donateUrl),
          mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) {
      messenger.showSnackBar(
          SnackBar(content: Text('${l10n.snackbarCantOpenLink}: $donateUrl')));
    }
  }

  Future<void> _openSheet() async {
    final amount = await showLautiSheet<int>(
      context,
      builder: (_) => const _SupportSheet(),
    );
    if (amount != null) await _purchase(amount);
  }

  Future<void> _purchase(int amount) async {
    if (kDebugMode) {
      await SupportService.instance.buyDummy(amount);
      return;
    }
    final product = SupportService.instance.productFor(amount);
    if (product == null) return;
    await SupportService.instance.buy(product);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.supportDescription,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: FloatingActionButton.extended(
              heroTag: null,
              label: Text(l10n.supportCta),
              onPressed: _onPressed,
            ),
          ),
        ],
      ),
    );
  }
}

/// Sheet content: description and one FAB-style button per amount. Pops the
/// chosen amount in euros.
class _SupportSheet extends StatelessWidget {
  const _SupportSheet();

  // Shown while the store's product list hasn't loaded yet (or isn't
  // available, e.g. on desktop) so the sheet still offers something.
  // These are nominal amounts only — once the store's product list loads,
  // the real (tax-inclusive) price from the API is shown instead.
  static const _fallbackAmounts = [1, 2, 5, 10];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final service = SupportService.instance;
    final products = service.products;
    final fallbackFormat = NumberFormat.currency(
      locale: Localizations.localeOf(context).toString(),
      symbol: '€',
      decimalDigits: 0,
    );

    final options = <(int, String)>[
      if (products.isNotEmpty)
        for (final p in products) (service.amountFor(p)!, p.price)
      else
        for (final a in _fallbackAmounts) (a, fallbackFormat.format(a)),
    ];

    Widget amountButton(int index) {
      final (amount, price) = options[index];
      final label = index == options.length - 1 ? '$price ★' : price;
      final enabled = service.storeAvailable;
      final scheme = Theme.of(context).colorScheme;
      return FloatingActionButton.extended(
        heroTag: null,
        backgroundColor: enabled ? null : scheme.surfaceContainerHighest,
        foregroundColor: enabled ? null : scheme.onSurface.withAlpha(97),
        elevation: enabled ? null : 0,
        extendedPadding: const EdgeInsets.symmetric(horizontal: 14),
        label: Text(label),
        onPressed: enabled ? () => Navigator.of(context).pop(amount) : null,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LautiSheetTitle(l10n.extrasGroupSupport),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              l10n.supportSheetThanks,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            // All amounts in one row; only shrinks if they don't fit.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  for (var i = 0; i < options.length; i++) amountButton(i),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
