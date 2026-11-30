enum LautiMediaType { local, rss, webview, subsonic, record, none }

enum LautiRssOption { random, latest, none }

enum LautiModifyIndicator { none, insert, update, delete }

enum LautiMode { parent, kid }

enum PlaylistSort { inOrder, shuffle }

/// Whether a playlist stops after its last item or starts over.
/// Stored in `lauti_playlists.play_mode`; the legacy default `'all'` reads
/// as [once].
enum PlaylistRepeat {
  once,
  repeat;

  static PlaylistRepeat fromName(Object? name) =>
      name == PlaylistRepeat.repeat.name ? PlaylistRepeat.repeat : PlaylistRepeat.once;
}

/// What Kids Mode shows besides the four password buttons.
/// - [none]: nothing; only NFC cards start playback.
/// - [buttons]: transport (and record) buttons.
/// - [list]: transport buttons plus a tappable list of the set's cards, for
///   older children who may pick a card on screen.
enum KidsModeControls {
  none,
  buttons,
  list;

  bool get hasAudioControls => this != KidsModeControls.none;

  /// Value stored in `lauti_sets.is_audio_control_enabled` (0/1/2), which
  /// was a boolean before [list] existed.
  int get dbValue => index;

  static KidsModeControls fromDbValue(int? value) =>
      value != null && value >= 0 && value < values.length
          ? values[value]
          : KidsModeControls.none;

  /// Reads the style from an export manifest or sync snapshot: the
  /// `kidsModeControls` name when present, otherwise the older boolean
  /// `isAudioControlEnabled`.
  static KidsModeControls fromJson(Object? name, Object? legacyEnabled) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return legacyEnabled == true
        ? KidsModeControls.buttons
        : KidsModeControls.none;
  }
}
