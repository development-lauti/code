import 'package:flutter/material.dart';

/// Whether a page's [PinnedSettingsPanel] is open. The page owns it (and
/// disposes it) and hands it to the panel and to [HideWhileSettingsOpen].
class SettingsPanelOpen extends ValueNotifier<bool> {
  SettingsPanelOpen() : super(false);

  bool _disposed = false;

  /// The panel left the tree, e.g. on a tab switch or when the last item is
  /// removed. Waits for the frame to end: listeners can't rebuild while the
  /// tree is being torn down.
  void _panelRemoved() {
    if (!value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) value = false;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Hides [child] (a page's floating action button) while the settings panel is
/// open. The child stays mounted, because the playlist's speed dial still has
/// to receive the result of a file or podcast that is loading.
class HideWhileSettingsOpen extends StatelessWidget {
  final SettingsPanelOpen open;
  final Widget child;

  const HideWhileSettingsOpen(
      {super.key, required this.open, required this.child});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: open,
      child: child,
      builder: (context, hidden, child) =>
          Visibility(visible: !hidden, maintainState: true, child: child!),
    );
  }
}

/// Settings pinned above a list ([child]): a header row that shows the
/// current values and, when tapped, opens [panel] floating over the list
/// instead of pushing it down. Tapping the list behind the panel closes it.
/// Used for the Kids Mode settings above a set's cards and the playback
/// settings above a playlist's items.
class PinnedSettingsPanel extends StatefulWidget {
  /// Bold title of the header row.
  final String title;

  /// The current values, under [title] (see [SettingsPanelValue]).
  final Widget summary;

  /// The choices, shown in the opened panel.
  final Widget panel;
  final Widget child;

  /// Told when the panel opens and closes.
  final SettingsPanelOpen? open;
  final Key? headerKey;
  final Key? panelKey;
  final Key? barrierKey;

  const PinnedSettingsPanel({
    super.key,
    required this.title,
    required this.summary,
    required this.panel,
    required this.child,
    this.open,
    this.headerKey,
    this.panelKey,
    this.barrierKey,
  });

  @override
  State<PinnedSettingsPanel> createState() => _PinnedSettingsPanelState();
}

class _PinnedSettingsPanelState extends State<PinnedSettingsPanel> {
  bool _open = false;

  void _toggle() {
    setState(() => _open = !_open);
    widget.open?.value = _open;
  }

  @override
  void dispose() {
    widget.open?._panelRemoved();
    super.dispose();
  }

  Widget _header(BuildContext context) {
    return InkWell(
      key: widget.headerKey,
      onTap: _toggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: const Icon(Icons.expand_more),
                ),
              ],
            ),
            const SizedBox(height: 6),
            widget.summary,
          ],
        ),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    return Material(
      key: widget.panelKey,
      elevation: 3,
      color: Theme.of(context).colorScheme.surfaceContainer,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(12))),
      clipBehavior: Clip.antiAlias,
      // Scrolls when the choices don't fit (small screens, large text).
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: widget.panel,
        ),
      ),
    );
  }

  /// Space below the panel that stays free, so tapping beside it closes it
  /// even when the panel would fill the whole list.
  static const _minBarrierStrip = 48.0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _header(context),
        const Divider(height: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => Stack(
              children: [
                Positioned.fill(child: widget.child),
                if (_open) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      key: widget.barrierKey,
                      behavior: HitTestBehavior.opaque,
                      onTap: _toggle,
                      child: ColoredBox(
                          color: Colors.black.withValues(alpha: 0.2)),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                          maxHeight: (constraints.maxHeight - _minBarrierStrip)
                              .clamp(0.0, double.infinity)),
                      child: _panel(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One value in a [PinnedSettingsPanel] header: a small caption over an
/// icon and a label (or any [value] widget).
class SettingsPanelValue extends StatelessWidget {
  final String caption;
  final IconData? icon;
  final String? label;

  /// Every value [label] can take. The label is as wide as the widest of
  /// them, so the icon doesn't shift when the value changes.
  final List<String> labelOptions;

  /// Replaces [icon] and [label], e.g. for the fixed-width volume label.
  final Widget? value;
  final CrossAxisAlignment alignment;

  const SettingsPanelValue({
    super.key,
    required this.caption,
    this.icon,
    this.label,
    this.labelOptions = const [],
    this.value,
    this.alignment = CrossAxisAlignment.start,
  });

  double _widestOption(BuildContext context, TextStyle? style) {
    var widest = 0.0;
    for (final option in labelOptions) {
      final painter = TextPainter(
        text: TextSpan(text: option, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return widest.ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(caption, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
        const SizedBox(height: 2),
        value ??
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: muted),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                        minWidth:
                            _widestOption(context, theme.textTheme.bodyLarge)),
                    child: Text(
                      label ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                ),
              ],
            ),
      ],
    );
  }
}
