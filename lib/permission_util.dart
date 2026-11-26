// coverage:ignore-file
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lauti/l10n/app_localizations.dart';
import 'package:lauti/widgets/lauti_bottom_sheet.dart';
import 'package:permission_handler/permission_handler.dart';

/// Checks whether the app can already read local audio files and, if not,
/// requests it. Only relevant on Android/iOS, and only actually needed for
/// picking local files — everything else in the app (cards, RSS, Subsonic,
/// recording, Kids Mode) works without it, since `file_picker` copies the
/// chosen file into the app's own cache.
///
/// [Permission.audio] (`READ_MEDIA_AUDIO`) only applies on Android 13+,
/// [Permission.storage] (`READ_EXTERNAL_STORAGE`) only applies on older
/// Android, and [Permission.mediaLibrary] is iOS-only — permission_handler
/// resolves any group that doesn't apply to the current OS/API level
/// without showing a dialog, so in practice at most one real prompt appears.
Future<bool> hasOrRequestFilePermission() async {
  if (!(Platform.isAndroid || Platform.isIOS)) return true;

  if (await Permission.audio.status.isGranted ||
      await Permission.storage.status.isGranted ||
      await Permission.mediaLibrary.status.isGranted) {
    return true;
  }

  return await Permission.audio.request().isGranted ||
      await Permission.storage.request().isGranted ||
      await Permission.mediaLibrary.request().isGranted;
}

/// Shown when [hasOrRequestFilePermission] came back false. Covers both a
/// plain denial and "don't ask again" with the same copy — opening Settings
/// is the correct next step either way.
Future<void> showFilePermissionRequiredDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final openSettings = await showConfirmSheet(
    context,
    title: l10n.permissionStorageRequiredTitle,
    body: l10n.permissionStorageRequiredBody,
    confirmLabel: l10n.buttonOpenSettings,
  );
  if (openSettings) openAppSettings();
}
