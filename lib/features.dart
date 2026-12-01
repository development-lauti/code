/// Feature switches.
class Features {
  /// Recorder (voice message cards). Switched off: the speed dial doesn't
  /// offer it and Kids Mode shows no record button; existing Record cards
  /// still play what was recorded. To bring it back, set true AND restore the
  /// microphone permissions in `android/app/src/main/AndroidManifest.xml`
  /// and `ios/Runner/Info.plist`. Not const so tests can switch it on.
  static bool recorder = false;
}
