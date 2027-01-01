import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/datamodel/lauti_card.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/message/msg.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';

/// Asks for an NFC tag and links it to the virtual [card], which makes it a
/// physical one. Messages tell how it went.
Future<void> linkCardToTag(BuildContext context, LautiCard card) async {
  final available = await NfcFactory.getInstance().isAvailable();
  if (!context.mounted) return;
  final l10n = AppLocalizations.of(context)!;
  if (!available) {
    Message(l10n.snackbarLinkNeedsNfc).showSnackBar(context);
    return;
  }
  final linked = await showLautiSheet<bool>(context,
      builder: (_) => _NfcLinkSheet(card: card));
  if (linked != true || !context.mounted) return;
  Message(l10n.snackbarCardLinked).showSnackBar(context);
}

/// After a confirmation, removes the tag from the physical [card], which
/// makes it a virtual one.
Future<void> unlinkCardFromTag(BuildContext context, LautiCard card) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showConfirmSheet(
    context,
    title: l10n.textUnlinkCardTitle,
    body: l10n.textUnlinkCardBody,
    confirmLabel: l10n.buttonUnlinkCard,
  );
  if (!confirmed) return;
  card.set.unlinkCard(card.cardId);
  if (!context.mounted) return;
  Message(l10n.snackbarCardUnlinked).showSnackBar(context);
}

/// Waits for the tag to link [card] to, for as long as the sheet is open.
/// Pops true once it is linked.
class _NfcLinkSheet extends StatefulWidget {
  final LautiCard card;
  const _NfcLinkSheet({required this.card});

  @override
  State<_NfcLinkSheet> createState() => _NfcLinkSheetState();
}

class _NfcLinkSheetState extends State<_NfcLinkSheet> {
  final _focusNode = FocusNode();
  LautiCard? _usedBy;

  @override
  void initState() {
    super.initState();
    widget.card.set.startLinking(widget.card.cardId, _onAttempt);
  }

  @override
  void dispose() {
    widget.card.set.stopLinking();
    _focusNode.dispose();
    super.dispose();
  }

  void _onAttempt(LautiCard? usedBy) {
    if (!mounted) return;
    if (usedBy == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _usedBy = usedBy);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final usedBy = _usedBy;
    final usedByName = usedBy == null || usedBy.displayName.isEmpty
        ? l10n.unnamedPlaylist
        : usedBy.displayName;
    return KeyboardListener(
      // Linux: the keys that simulate tags work here too.
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: NfcLinuxImpl.onKeyEvent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LautiSheetTitle(l10n.textLinkCardTitle),
          const Center(child: NfcWaves()),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              l10n.textLinkCardWaiting,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          // Always two lines high, so the sheet doesn't jump when a used tag
          // is held to the phone.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                const ExcludeSemantics(child: Text('\n')),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    usedBy == null
                        ? l10n.textLinkCardKeeps
                        : l10n.textTagInUse(usedByName),
                    textAlign: TextAlign.center,
                    style:
                        usedBy == null ? null : TextStyle(color: scheme.error),
                  ),
                ),
              ],
            ),
          ),
          const LautiSheetActions(),
        ],
      ),
    );
  }
}

/// An NFC icon with waves running outwards: the app is waiting for a tag.
class NfcWaves extends StatefulWidget {
  const NfcWaves({super.key});

  @override
  State<NfcWaves> createState() => _NfcWavesState();
}

class _NfcWavesState extends State<NfcWaves>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      size: const Size.square(180),
      painter: _WavesPainter(_controller, scheme.primary),
      child: SizedBox.square(
        dimension: 180,
        child: Center(
          child: Container(
            width: 72,
            height: 72,
            decoration:
                BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
            child: Icon(Icons.nfc, size: 36, color: scheme.onPrimary),
          ),
        ),
      ),
    );
  }
}

/// Rings that grow from the icon to the edge and fade out.
class _WavesPainter extends CustomPainter {
  final Animation<double> progress;
  final Color color;
  _WavesPainter(this.progress, this.color) : super(repaint: progress);

  static const _waves = 3;
  static const _minRadius = 36.0;

  @override
  void paint(Canvas canvas, Size size) {
    final maxRadius = size.shortestSide / 2;
    for (var i = 0; i < _waves; i++) {
      final t = (progress.value + i / _waves) % 1.0;
      canvas.drawCircle(
        size.center(Offset.zero),
        _minRadius + (maxRadius - _minRadius) * t,
        Paint()..color = color.withValues(alpha: 0.28 * (1 - t)),
      );
    }
  }

  @override
  bool shouldRepaint(_WavesPainter old) => old.color != color;
}
