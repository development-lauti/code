# Lauti

Lauti is an audio player for children on Android. Hold an NFC card to the phone, and its story, music or podcast starts. Older kids can also pick their cards on a simple screen, even without NFC.

Free and open source, without ads, tracking or an account. Guides and pictures are on the [website](https://development-lauti.github.io/lauti/).

## Install

Lauti runs on Android 8.0 or newer.

- **Obtainium:** [add Lauti to Obtainium](https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/development-lauti/code) to install it and get updates from the GitHub releases.
- **Manually:** download the APK for your phone from the [latest release](https://github.com/development-lauti/code/releases/latest). Most phones need `arm64-v8a`; older ones `armeabi-v7a`.
- **Google Play:** Lauti is in a closed test. [Here is how to join](https://development-lauti.github.io/lauti/en/install.html#play-test).
- **F-Droid:** planned.

Each source signs the app with its own key. Switching between them requires uninstalling first, which removes the app's data.

## How it works

1. **Add a card.** Hold an NFC card or sticker to the phone, or tap **+** for a virtual card that needs no tag. You can link a tag to it later.
2. **Add audio.** Give the card local files, a podcast, or songs from your own music server.
3. **Start Kids Mode.** The phone now only plays cards. You leave it with a code of four buttons.

## Features

**For children**
- **Kids Mode** – a locked full screen with three kinds of controls:
  - *NFC cards*: nothing on the screen to play with, only cards start playback
  - *Audio buttons*: large previous, play/pause and next buttons
  - *Screen*: a list of the cards with a player, for older kids and phones without NFC
- **Kiosk Mode** – pins the screen, so the home and back buttons don't leave the app
- **Maximum volume** – set per set of cards

**Audio**
- **Local files** – titles and covers are read from the files
- **Podcasts** – search by title or paste a feed link; a card plays the latest or a random episode
- **Music server** – any Subsonic-compatible server (Navidrome, Airsonic, Gonic…), with songs kept on the device if you like
- **Playback per card** – in order or shuffled, once or on repeat, and resume where it stopped

**For parents**
- **Sets** – group cards, e.g. "Bedtime" or "Car trips"
- **Coupled phones** – share a set between phones on the same Wi-Fi; changes travel directly and encrypted, without a cloud
- **Share as a file** – export a set with its audio files and import it elsewhere
- **History** – what was played in the last 7 days, with a top 5

The app is available in English, German, Spanish and French.

## Development

Lauti is a Flutter app. Releases are built with Flutter 3.50. You need an Android device, or Linux for the desktop build, where NFC is simulated.

```bash
flutter pub get
flutter run                   # Android device
flutter run -d linux          # Linux desktop
flutter analyze
flutter test
flutter gen-l10n              # after editing lib/l10n/*.arb
```

On Linux, the keys **E** and **R** stand in for two fixed NFC tags, and **T** for a new one each time. To start over, delete `.dart_tool/sqflite_common_ffi/databases/lauti_domain.db`.

The online podcast search needs a free API key, see [`secrets/README.md`](secrets/README.md). Without one, podcasts are added by their feed link.

### Build

```bash
flutter build apk             # play flavor (default)
```

There are two Android flavors: `play` takes donations through Google Play, `fdroid` contains no proprietary libraries and links to Ko-fi instead. The `fdroid` build needs a preparation step that changes the source tree, see [`docs/fdroid.md`](docs/fdroid.md).

### Project structure

```
lib/
 ├── datamodel/        # Domain model and its widgets (Lauti, LautiSet, LautiCard, LautiPlaylist, …)
 ├── storage/          # SQLite persistence
 ├── pages/            # Top-level pages
 ├── widgets/          # Shared widgets
 ├── kids_mode.dart    # Kids Mode
 ├── navidrome/        # Music server (Subsonic API client, song and cover cache)
 ├── podcast_search/   # Online podcast search
 ├── sync/             # Coupled sets
 ├── export_import/    # .lauti files
 ├── onboarding/       # Hints for the first steps
 ├── support/          # Donations
 └── l10n/             # Translations
test/                  # Unit and widget tests
docs/                  # Documentation
```

### Documentation

- [Architecture](docs/ARCHITECTURE.md): how the app is built, and why
- [Test plan](docs/TEST_PLAN.md) and [coverage](test/COVERAGE.md)
- [F-Droid and releases](docs/fdroid.md)
- [Videos](docs/VIDEOS.md): how the videos on the website are made

## Support

If Lauti brings joy to your family, you can support it on [Ko-fi](https://ko-fi.com/development_lauti). Feedback and bugs: [open an issue](https://github.com/development-lauti/code/issues) or write to development.lauti@gmail.com.

## License

Copyright © 2026 Peter Schuch

Lauti is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. See [LICENSE](LICENSE).

Third-party code keeps its own license, e.g. the vendored `third_party/nfc_manager` (MIT).
