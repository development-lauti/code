# Lauti

Lauti is an NFC-based audio player for children. Tap a physical card, hear a story. No screens, no menus — just music and imagination.

Built for Android, with Linux desktop support for development.

## Install

- **Obtainium:** [add Lauti to Obtainium](https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/development-lauti/code) to install it and get updates from the GitHub releases.
- **Manually:** download the APK for your phone from the [latest release](https://github.com/development-lauti/code/releases/latest). Most phones need `arm64-v8a`; older ones `armeabi-v7a`.

These APKs are signed with the developer's key. A later F-Droid version will be signed by F-Droid, so switching between them requires uninstalling first, which removes the app's data.

## How it works

Each physical NFC tag is linked to an audio playlist. In Kids Mode, tapping a card immediately starts playing — no interaction required. Parents manage cards and playlists in the normal app.

Audio sources can be local files, RSS podcast feeds, or tracks from a self-hosted music server.

## Features

- **NFC card playback** — tap a tag, audio starts instantly
- **Kids Mode** — full-screen lock with a 4-button password; only the essentials are visible
- **Sets** — group cards into themed collections (e.g. "Bedtime", "Car trips")
- **Local audio files** — pick files from the device
- **RSS feeds** — play the latest or a random episode from any podcast feed
- **Music server** — connect to any Subsonic-compatible server (Navidrome, Airsonic, Gonic…)
- **History** — recently played playlists with a weekly top-5
- **Shuffle / repeat modes** — per playlist
- **Volume cap** — set a maximum volume per set for Kids Mode

## Getting started

### Prerequisites

- Flutter SDK (≥ 3.6.0)
- Android device with NFC, or Linux desktop for development

### Run

```bash
flutter pub get
flutter run                   # Android device
flutter run -d linux          # Linux desktop (NFC simulated via keyboard)
```

On Linux, press **E**, **R**, or **T** to simulate an NFC card tap.

### Build

```bash
flutter build apk             # Release APK
```

## Project structure

```
lib/
 ├── datamodel/        # Domain model (Lauti, LautiSet, LautiCard, LautiPlaylist, …)
 ├── storage/          # SQLite persistence (LautiDb, LautiRepository)
 ├── pages/            # Top-level page widgets
 ├── navidrome/        # Music server (Subsonic API client)
 ├── support/          # In-app support / donations
 ├── l10n/             # Localization (English, German)
 └── …
assets/
 └── images/           # Empty-state illustrations
```

## Localization

English, German, Spanish and French are supported. After editing `.arb` files in `lib/l10n/`, regenerate the Dart code:

```bash
flutter gen-l10n
```

## Development notes

- **Resetting data on Linux:** delete `.dart_tool/sqflite_common_ffi/databases/lauti_domain.db`
- **NFC simulation on Linux:** `NfcLinuxImpl.simulateCardAttached(cardId)` — wired to E/R/T keys
- See `docs/ARCHITECTURE.md` for full architecture documentation

## Get it

- [Google Play](https://play.google.com/store/apps/details?id=com.limonaturan.lauti)
- F-Droid (coming soon)
- Website: https://development-lauti.github.io/lauti/

Lauti is free, without ads or tracking. If you like it, you can support it on [Ko-fi](https://ko-fi.com/development_lauti).

## License

Copyright © 2026 Peter Schuch

Lauti is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version. See [LICENSE](LICENSE).

Third-party code keeps its own license, e.g. the vendored `third_party/nfc_manager` (MIT).
