import 'package:flutter/foundation.dart';

/// Sync diagnostics. Unlike `dart:developer`'s `log`, this also shows in
/// release builds (`adb logcat | grep lauti-sync`).
void log(String message) => debugPrint('lauti-sync: $message');
