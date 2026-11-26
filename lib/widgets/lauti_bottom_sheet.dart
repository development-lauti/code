import 'package:flutter/material.dart';
import 'package:lauti/l10n/app_localizations.dart';

/// Shows [builder]'s content in a modal bottom sheet that grows with the
/// keyboard and scrolls when it does not fit. Replaces dialogs and popup menus.
///
/// Set [fullHeight] for content that brings its own scrolling list (search
/// results); the sheet then takes most of the screen instead of shrink-wrapping.
Future<T?> showLautiSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool fullHeight = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (sheetContext) {
      // Keep the content above the keyboard, or else above the system
      // navigation bar (three-button navigation draws over the app).
      final media = MediaQuery.of(sheetContext);
      final insets = media.viewInsets.bottom > media.viewPadding.bottom
          ? media.viewInsets.bottom
          : media.viewPadding.bottom;
      final content = Padding(
        padding: EdgeInsets.only(bottom: insets),
        child: builder(sheetContext),
      );
      if (fullHeight) {
        return SizedBox(
          height: MediaQuery.of(sheetContext).size.height * 0.85,
          child: content,
        );
      }
      return SingleChildScrollView(child: content);
    },
  );
}

/// Title row used at the top of a sheet.
class LautiSheetTitle extends StatelessWidget {
  final String text;
  const LautiSheetTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    );
  }
}

/// Cancel / confirm buttons at the bottom of a sheet. A null [onConfirm]
/// disables the confirm button; a null [confirmLabel] shows Cancel only.
class LautiSheetActions extends StatelessWidget {
  final String? confirmLabel;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;

  /// Replaces "Cancel", e.g. with "Deny".
  final String? cancelLabel;
  const LautiSheetActions({
    super.key,
    this.confirmLabel,
    this.onConfirm,
    this.onCancel,
    this.cancelLabel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: onCancel ?? () => Navigator.of(context).pop(),
            child: Text(cancelLabel ?? l10n.buttonTextCancel),
          ),
          if (confirmLabel != null)
            TextButton(onPressed: onConfirm, child: Text(confirmLabel!)),
        ],
      ),
    );
  }
}

/// Sheet with a single name field and Cancel/confirm; used to create, save and
/// import sets. Pops the trimmed name, or null when cancelled.
Future<String?> showNameSheet(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String initialText = '',
  Set<String> existingNames = const {},
}) {
  return showLautiSheet<String>(
    context,
    builder: (_) => _NameSheet(
      title: title,
      confirmLabel: confirmLabel,
      initialText: initialText,
      existingNames: existingNames,
    ),
  );
}

class _NameSheet extends StatefulWidget {
  final String title;
  final String confirmLabel;
  final String initialText;
  final Set<String> existingNames;
  const _NameSheet({
    required this.title,
    required this.confirmLabel,
    required this.initialText,
    required this.existingNames,
  });

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final name = _controller.text.trim();
    final nameExists = widget.existingNames.contains(name);
    final valid = name.isNotEmpty && !nameExists;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LautiSheetTitle(widget.title),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText: l10n.textTitle,
              errorText: nameExists ? l10n.errorSetNameExists : null,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        LautiSheetActions(
          confirmLabel: widget.confirmLabel,
          onConfirm: valid ? () => Navigator.of(context).pop(name) : null,
        ),
      ],
    );
  }
}

/// Sheet with a title, body text and Cancel/confirm. Resolves to true when
/// confirmed.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  String? cancelLabel,
}) async {
  final result = await showLautiSheet<bool>(
    context,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LautiSheetTitle(title),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(body),
        ),
        LautiSheetActions(
          confirmLabel: confirmLabel,
          cancelLabel: cancelLabel,
          onCancel: () => Navigator.of(sheetContext).pop(false),
          onConfirm: () => Navigator.of(sheetContext).pop(true),
        ),
      ],
    ),
  );
  return result == true;
}

/// One tappable entry of a menu sheet.
class LautiMenuEntry {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const LautiMenuEntry(this.icon, this.label, this.onTap);
}

/// Overflow menu as a bottom sheet: [entries] as list tiles, then the
/// [sharing] entries (export, coupling) as their own block, then optional
/// [extra] widgets (e.g. the playlist settings). Tapping an entry closes the
/// sheet first, then runs its action.
Future<void> showMenuSheet(
  BuildContext context, {
  required List<LautiMenuEntry> entries,
  List<LautiMenuEntry> sharing = const [],
  List<Widget> extra = const [],
}) {
  Widget tile(BuildContext sheetContext, LautiMenuEntry e) => ListTile(
        leading: Icon(e.icon),
        title: Text(e.label),
        onTap: () {
          Navigator.of(sheetContext).pop();
          e.onTap();
        },
      );
  return showLautiSheet<void>(
    context,
    builder: (sheetContext) => Padding(
      // Extra room so the volume slider stays clear of the system
      // bottom-edge gesture zone.
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in entries) tile(sheetContext, e),
          if (entries.isNotEmpty && sharing.isNotEmpty) const Divider(),
          for (final e in sharing) tile(sheetContext, e),
          if ((entries.isNotEmpty || sharing.isNotEmpty) && extra.isNotEmpty)
            const Divider(),
          ...extra,
        ],
      ),
    ),
  );
}
