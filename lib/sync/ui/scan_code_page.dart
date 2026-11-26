import 'package:flutter/material.dart';
import 'package:lauti/card_settings.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/sync/invite_code.dart';
import 'package:lauti/sync/ui/coupling_ui.dart';
import 'package:flutter_zxing/scanner.dart';

/// Camera view that pops with the first lauti couple code it sees. A paste
/// button covers codes sent as text.
class ScanCodePage extends StatefulWidget {
  const ScanCodePage({super.key});

  @override
  State<ScanCodePage> createState() => _ScanCodePageState();
}

class _ScanCodePageState extends State<ScanCodePage> {
  final _controller = ScannerController(formats: {BarcodeFormat.qrCode});
  bool _done = false;

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.text;
      if (InviteCode.tryParse(value) != null) {
        _done = true;
        Navigator.of(context).pop(value);
        return;
      }
    }
  }

  Future<void> _paste() async {
    final text = await showPasteCodeSheet(context);
    if (text != null && mounted && !_done) {
      _done = true;
      Navigator.of(context).pop(text);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: LautiAppBar(title: Text(l10n.textScanCoupleCode)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Icon(Icons.wifi),
                const SizedBox(width: 12),
                Expanded(child: Text(l10n.textScanCoupleHint)),
              ],
            ),
          ),
          Expanded(
            child: BarcodeScanner(controller: _controller, onDetect: _onDetect),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.content_paste),
        label: Text(l10n.buttonPasteCode),
        onPressed: _paste,
      ),
    );
  }
}
