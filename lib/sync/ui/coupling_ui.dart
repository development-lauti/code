import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lauti/datamodel/lauti.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/message/msg.dart';
import 'package:lauti/sync/coupling.dart';
import 'package:lauti/sync/coupling_service.dart';
import 'package:lauti/sync/invite_code.dart';
import 'package:lauti/sync/set_snapshot.dart';
import 'package:lauti/sync/ui/scan_code_page.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';
import 'package:qr_flutter/qr_flutter.dart';

CouplingService? get _service => CouplingService.instance;

/// Rebuilds [builder] whenever [setId]'s coupling appears, disappears or
/// changes state. Passes null while the set isn't coupled.
class CouplingBuilder extends StatefulWidget {
  final String setId;
  final Widget Function(BuildContext context, SetCoupling? coupling) builder;
  const CouplingBuilder({super.key, required this.setId, required this.builder});

  @override
  State<CouplingBuilder> createState() => _CouplingBuilderState();
}

class _CouplingBuilderState extends State<CouplingBuilder> {
  SetCoupling? _coupling;

  @override
  void initState() {
    super.initState();
    _service?.revision.addListener(_rebind);
    _rebind();
  }

  @override
  void didUpdateWidget(CouplingBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.setId != widget.setId) _rebind();
  }

  void _rebind() {
    final next = _service?.couplingFor(widget.setId);
    if (!identical(next, _coupling)) {
      _coupling?.offModify(_changed);
      _coupling = next;
      _coupling?.onModify(_changed);
    }
    _changed();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _service?.revision.removeListener(_rebind);
    _coupling?.offModify(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _coupling);
}

/// Icon next to a set's title: linked, changes available or conflict.
class CouplingStateIcon extends StatelessWidget {
  final String setId;
  final double size;

  /// Pulls on tap (page titles); null for plain indicators (list rows).
  final bool pullOnTap;

  const CouplingStateIcon(
      {super.key, required this.setId, this.size = 20, this.pullOnTap = true});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return CouplingBuilder(
      setId: setId,
      builder: (context, coupling) {
        if (coupling == null) return const SizedBox.shrink();
        final (icon, tooltip, color) = switch (coupling.state) {
          CouplingState.changesAvailable => (
              Icons.cloud_download_outlined,
              l10n.tooltipChangesAvailable,
              scheme.primary
            ),
          CouplingState.conflict => (
              Icons.sync_problem,
              l10n.tooltipConflict,
              scheme.error
            ),
          _ => (Icons.link, l10n.tooltipCoupled, scheme.onSurfaceVariant),
        };
        final iconWidget = Icon(icon,
            key: ValueKey('coupling-${coupling.state.name}'),
            size: size,
            color: color);
        if (!pullOnTap) return Tooltip(message: tooltip, child: iconWidget);
        return IconButton(
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          icon: iconWidget,
          onPressed: () => pullCoupledSet(context, setId),
        );
      },
    );
  }
}

/// A page title with the coupling icon after it.
class CoupledTitle extends StatelessWidget {
  final String setId;
  final String title;
  const CoupledTitle({super.key, required this.setId, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
        CouplingStateIcon(setId: setId),
      ],
    );
  }
}

/// Wraps a set's card list so it can be pulled down to fetch changes from
/// coupled phones. [child] must be scrollable.
class CouplingRefresh extends StatelessWidget {
  final String setId;
  final Widget child;
  const CouplingRefresh({super.key, required this.setId, required this.child});

  @override
  Widget build(BuildContext context) {
    return CouplingBuilder(
      setId: setId,
      builder: (context, coupling) => coupling == null
          ? child
          : RefreshIndicator(
              onRefresh: () => pullCoupledSet(context, setId),
              child: child,
            ),
    );
  }
}

/// Pulls the newest version of [setId] and reports the outcome in a
/// snackbar. Asks first when the pull would overwrite local changes.
Future<void> pullCoupledSet(BuildContext context, String setId) async {
  final service = _service;
  if (service == null) return;
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  PullResult result;
  try {
    result = await service.pull(setId,
        onConflict: () => _askConflict(context));
  } catch (_) {
    result = const PullResult(PullStatus.failed);
  }
  final text = switch (result.status) {
    PullStatus.updated => _summary(l10n, result.diff),
    PullStatus.unreachable => l10n.msgSyncUnreachable,
    PullStatus.uncoupled => l10n.msgUncoupled,
    PullStatus.failed => l10n.msgSyncFailed,
    // Nothing to report: the icon already says so.
    PullStatus.upToDate || PullStatus.cancelled => null,
  };
  if (text == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
        SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));
}

/// "1 card modified, 2 cards added", leaving out what didn't change.
String _summary(AppLocalizations l10n, SetDiff diff) {
  final parts = [
    if (diff.modified > 0) l10n.msgSyncModified(diff.modified),
    if (diff.added > 0) l10n.msgSyncAdded(diff.added),
    if (diff.deleted > 0) l10n.msgSyncDeleted(diff.deleted),
    if (diff.files > 0) l10n.msgSyncFiles(diff.files),
  ];
  return parts.isEmpty ? l10n.msgSyncUpdated : parts.join(', ');
}

Future<ConflictChoice?> _askConflict(BuildContext context) {
  if (!context.mounted) return Future.value(null);
  final l10n = AppLocalizations.of(context)!;
  return showLautiSheet<ConflictChoice>(
    context,
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LautiSheetTitle(l10n.textConflictTitle),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(l10n.textConflictBody),
        ),
        const SizedBox(height: 8),
        ListTile(
          leading: const Icon(Icons.cloud_download_outlined),
          title: Text(l10n.buttonOverwriteMine),
          onTap: () =>
              Navigator.of(sheetContext).pop(ConflictChoice.overwriteMine),
        ),
        ListTile(
          leading: const Icon(Icons.link_off),
          title: Text(l10n.textUncouple),
          onTap: () => Navigator.of(sheetContext).pop(ConflictChoice.uncouple),
        ),
        LautiSheetActions(onCancel: () => Navigator.of(sheetContext).pop()),
      ],
    ),
  );
}

/// Menu entries for a set's overflow menu: couple it, or show its code and
/// uncouple it.
List<LautiMenuEntry> couplingMenuEntries(BuildContext context, String setId) {
  final service = _service;
  if (service == null) return const [];
  final l10n = AppLocalizations.of(context)!;
  if (!service.isCoupled(setId)) {
    return [
      LautiMenuEntry(Icons.link, l10n.textCoupleSet,
          () => showCoupleSheet(context, setId)),
    ];
  }
  return [
    LautiMenuEntry(Icons.qr_code_2, l10n.textShowCoupleCode,
        () => showCoupleSheet(context, setId)),
    LautiMenuEntry(Icons.link_off, l10n.textUncouple, () async {
      final confirmed = await showConfirmSheet(
        context,
        title: l10n.textUncoupleConfirmTitle,
        body: l10n.textUncoupleConfirmBody,
        confirmLabel: l10n.textUncouple,
      );
      if (!confirmed) return;
      await service.uncouple(setId);
      if (context.mounted) Message(l10n.msgUncoupled).showSnackBar(context);
    }),
  ];
}

/// Couples [setId] (if needed) and shows a one-time QR code another phone
/// scans. When a phone uses it, the user is asked whether to let it in;
/// afterwards a fresh code is shown. The code stops working when the sheet
/// closes.
Future<void> showCoupleSheet(BuildContext context, String setId) async {
  final service = _service;
  if (service == null) return;
  final l10n = AppLocalizations.of(context)!;
  final code = ValueNotifier<InviteCode?>(null);
  var open = true;

  Future<bool> approve(String deviceId) async {
    if (!open || !context.mounted) return false;
    final allowed = await showConfirmSheet(
      context,
      title: l10n.textAllowJoinTitle,
      body: l10n.textAllowJoinBody,
      confirmLabel: l10n.buttonAllow,
      cancelLabel: l10n.buttonDeny,
    );
    // The used code is dead either way; show a fresh one.
    if (open) {
      final next = await service.couple(setId, approve: approve);
      if (open) {
        code.value = next;
      } else {
        await service.closeInvite(next);
      }
    }
    return allowed && open;
  }

  code.value = await service.couple(setId, approve: approve);
  if (!context.mounted) {
    await service.closeInvite(code.value!);
    return;
  }
  StreamSubscription<String>? sub;
  await showLautiSheet<void>(
    context,
    builder: (sheetContext) {
      sub ??= service.joined.where((id) => id == setId).listen((_) {
        if (sheetContext.mounted) Navigator.of(sheetContext).pop();
        if (context.mounted) Message(l10n.msgPhoneJoined).showSnackBar(context);
      });
      return ValueListenableBuilder<InviteCode?>(
        valueListenable: code,
        builder: (context, current, _) {
          final text = current?.encode() ?? '';
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LautiSheetTitle(l10n.textCoupleSet),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(l10n.textCoupleSheetBody),
              ),
              const SizedBox(height: 16),
              Center(
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(12),
                  child: QrImageView(
                    key: const ValueKey('couple-qr'),
                    data: text,
                    size: 240,
                    backgroundColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Text(l10n.textWaitingForPhone),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.copy),
                      label: Text(l10n.buttonCopyCode),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: text));
                        if (context.mounted) {
                          Message(l10n.msgCodeCopied).showSnackBar(context);
                        }
                      },
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      child: Text(MaterialLocalizations.of(context)
                          .closeButtonLabel),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );
    },
  );
  open = false;
  await sub?.cancel();
  final last = code.value;
  if (last != null) await service.closeInvite(last);
  code.dispose();
}

/// Scans (or pastes) another phone's couple code and receives the set into
/// [target]: the Cards tab (after confirming to replace its cards) or a new
/// set (after asking for its name).
Future<void> joinCoupledSet(BuildContext context, Lauti lauti,
    {required JoinTarget target}) async {
  final service = _service;
  if (service == null) return;
  final l10n = AppLocalizations.of(context)!;
  // Start looking for phones on the Wi-Fi while the user scans.
  unawaited(service.ensureLinks());

  final String? raw = Platform.isAndroid || Platform.isIOS
      ? await Navigator.of(context).push<String>(
          MaterialPageRoute(builder: (_) => const ScanCodePage()))
      : await showPasteCodeSheet(context);
  if (raw == null || !context.mounted) return;
  final code = InviteCode.tryParse(raw);
  if (code == null) {
    Message(l10n.errorInvalidCoupleCode).showSnackBar(context);
    return;
  }

  var denied = false;
  final preview = await _withProgress(context, l10n.textWaitingForApproval,
      () async {
    try {
      return await service.fetchForJoin(code);
    } on SyncException catch (e) {
      denied = e.isDenied;
      rethrow;
    }
  });
  if (preview == null) {
    if (context.mounted) {
      Message(denied ? l10n.errorJoinDenied : l10n.errorPhoneUnreachable)
          .showSnackBar(context);
    }
    return;
  }
  var handedOver = false;
  try {
    if (!context.mounted) return;
    final setId = await _resolveTarget(context, lauti, preview, target);
    if (setId == null || !context.mounted) return;

    final progress = ValueNotifier<double?>(null);
    handedOver = true;
    final diff = await _withProgress(
      context,
      l10n.textPreparing,
      () => service.completeJoin(preview, setId, onProgress: (done, total) {
        progress.value = total == 0 ? null : done / total;
      }),
      progress: progress,
    );
    progress.dispose();
    await lauti.setOverview.reload();
    if (!context.mounted) return;
    if (diff == null) {
      Message(l10n.msgSyncFailed).showSnackBar(context);
      return;
    }
    Message(l10n.msgSetReceived).showSnackBar(context);
    if (target == JoinTarget.cards) lauti.setOverview.requestSwitchToCards();
  } finally {
    if (!handedOver) await preview.channel.close();
  }
}

/// Where a joined set goes. Decided by where "Join Set" was opened: the
/// Cards page's menu or the set overview.
enum JoinTarget { cards, newSet }

/// Returns the set id [preview] goes into for [target], after asking to
/// replace existing cards or for a set name; null when cancelled.
Future<String?> _resolveTarget(BuildContext context, Lauti lauti,
    JoinPreview preview, JoinTarget target) async {
  final l10n = AppLocalizations.of(context)!;
  if (target == JoinTarget.cards) {
    final cards = lauti.getOrCreateSet('');
    await cards.load();
    if (cards.cards.isEmpty || !context.mounted) return '';
    final confirmed = await showConfirmSheet(
      context,
      title: l10n.textJoinReplaceCardsTitle,
      body: l10n.textJoinReplaceCardsBody,
      confirmLabel: l10n.buttonConfirm,
    );
    return confirmed ? '' : null;
  }
  final existing = lauti.setOverview.sets.map((s) => s.setId).toSet();
  return showNameSheet(
    context,
    title: l10n.textJoinNameTitle,
    confirmLabel: l10n.buttonConfirm,
    initialText: existing.contains(preview.setName) ? '' : preview.setName,
    existingNames: existing,
  );
}

/// Runs [work] while a non-dismissible sheet shows [label], or the
/// percentage once [progress] has a value. Returns null if [work] throws.
Future<T?> _withProgress<T>(
  BuildContext context,
  String label,
  Future<T> Function() work, {
  ValueNotifier<double?>? progress,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final navigator = Navigator.of(context);
  var open = true;
  unawaited(showModalBottomSheet<void>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => PopScope(
      canPop: false,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ValueListenableBuilder<double?>(
          valueListenable: progress ?? ValueNotifier(null),
          builder: (context, value, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Until the download starts (this phone first checks which
              // files it already has) there is no percentage to show.
              Text(value == null
                  ? label
                  : l10n.textReceiving((value * 100).round())),
              const SizedBox(height: 16),
              LinearProgressIndicator(value: value),
            ],
          ),
        ),
      ),
    ),
  ).whenComplete(() => open = false));
  try {
    return await work();
  } catch (_) {
    return null;
  } finally {
    if (open) navigator.pop();
  }
}

/// Text field sheet for a couple code copied from another phone.
Future<String?> showPasteCodeSheet(BuildContext context) async {
  final clip = await Clipboard.getData(Clipboard.kTextPlain);
  if (!context.mounted) return null;
  final initial = InviteCode.tryParse(clip?.text ?? '') != null ? clip!.text! : '';
  return showLautiSheet<String>(
    context,
    builder: (_) => _PasteCodeSheet(initial: initial),
  );
}

/// Owns its text controller, so it lives as long as the sheet (including
/// its closing animation).
class _PasteCodeSheet extends StatefulWidget {
  final String initial;
  const _PasteCodeSheet({required this.initial});

  @override
  State<_PasteCodeSheet> createState() => _PasteCodeSheetState();
}

class _PasteCodeSheetState extends State<_PasteCodeSheet> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LautiSheetTitle(l10n.buttonPasteCode),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            key: const ValueKey('couple-code-field'),
            controller: _controller,
            autofocus: true,
            maxLines: 3,
            minLines: 1,
          ),
        ),
        LautiSheetActions(
          confirmLabel: l10n.buttonConfirm,
          onConfirm: () => Navigator.of(context).pop(_controller.text),
        ),
      ],
    );
  }
}
