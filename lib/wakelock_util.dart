// coverage:ignore-file
import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

Future<void> safeWakelockEnable() async {
  try {
    await WakelockPlus.enable();
  } catch (exception, stackTrace) {
    debugPrint('Wakelock enable failed: $exception\n$stackTrace');
  }
}

Future<void> safeWakelockDisable() async {
  try {
    await WakelockPlus.disable();
  } catch (exception, stackTrace) {
    debugPrint('Wakelock disable failed: $exception\n$stackTrace');
  }
}
