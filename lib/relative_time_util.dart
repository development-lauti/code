import 'package:flutter/widgets.dart';
import 'package:lauti/l10n/app_localizations.dart';

/// "just now" / "5 min ago" / "3 h ago" / "12 d ago", capped at ">99 d ago".
String formatRelativeTime(BuildContext context, DateTime time) {
  final l10n = AppLocalizations.of(context)!;
  final diff = DateTime.now().difference(time);
  if (diff.inDays >= 1) {
    return l10n.diffDay(diff.inDays > 99 ? '>99' : diff.inDays.toString());
  }
  if (diff.inHours >= 1) return l10n.diffHour(diff.inHours.toString());
  if (diff.inMinutes >= 1) return l10n.diffMinute(diff.inMinutes.toString());
  return l10n.diffNow;
}
