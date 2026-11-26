# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

How the app is built (domain model, storage, audio, NFC, music server, UI) is described in **`docs/ARCHITECTURE.md`**. Read the relevant section before changing a subsystem. When a change alters how a subsystem works, update that file, not this one.

## Commands

```bash
flutter run                                    # Run on connected Android device
flutter run -d linux                           # Run on Linux desktop (no Android needed)
flutter build apk                              # Build release APK (play flavor, the default)
scripts/fdroid_prepare.sh && flutter build apk --flavor fdroid  # F-Droid build; prepare script edits the tree, use a scratch clone
scripts/export_public.sh <public-dir> v1.0.0                 # Export HEAD as one commit to the public GitHub repo (see docs/fdroid.md)
flutter analyze                                # Lint
flutter test                                   # Run all unit tests
flutter test test/lauti_playlist_test.dart     # Run a single test file
scripts/coverage.sh                            # Tests with coverage, enforces 80 % lines
flutter gen-l10n                               # Regenerate l10n after editing lib/l10n/*.arb
```

On Linux, NFC is simulated via `NfcLinuxImpl.simulateCardAttached(cardId)`. Recording on Linux needs `parecord`, `pactl` and `ffmpeg` installed.

**Resetting app data on Linux:** the SQLite DB is at `.dart_tool/sqflite_common_ffi/databases/lauti_domain.db` (inside the project). Delete it to start fresh. `./refresh.sh` simulates a new user (also clears `shared_preferences`, keeps Navidrome credentials); `./refresh.sh --all` wipes those too. `shared_preferences` on Linux lives under `com.example.lauti/shared_preferences.json`, possibly inside a snap/flatpak sandbox (e.g. `~/snap/code/<rev>/.local/share/...` when launched from a snap VS Code).

## Rules that bite

- **No state-management library.** Domain objects use `onModify`/`offModify` callbacks, and widgets `setState` in them. Don't introduce Provider/Riverpod/Bloc.
- **Persistence:** setters only save when `_isPersistedToDb` is set. New objects must be inserted, then `markPersistedToDb()`.
- **Startup order** in `main()`: `LautiDb.initialize()` before `Lauti()`, then `Lauti.initialize()`. `PasswordService.initialize()` and `NavidromeService.instance.load()` also run in `main()`.
- **In-app purchases** must stay behind `Platform.isAndroid || Platform.isIOS`, because the plugin isn't registered on desktop. Import `in_app_purchase` only in `lib/support/store_backend_play.dart`; the F-Droid build deletes that file and the plugin.

## Testing

- BDD plan and per-step status: `docs/TEST_PLAN.md`. Coverage baseline: `test/COVERAGE.md`.
- Use `useLautiHarness()` and the fakes/builders in `test/support/`. Without the harness: `await LautiDb.initForTest()` (in-memory SQLite) and register fakes **before** constructing any domain object, then reset them in `tearDown`:
  ```dart
  NfcFactory.setInstance(FakeNfc());
  LautiAudioFactory.register(() => FakeLautiAudio());
  LautiRecorderFactory.register(() => FakeLautiRecorder()); // Kids Mode record button
  ```
- `Lauti()` creates `LautiAudio` in a field initializer. If the factory isn't registered first, a real `AudioPlayer` is built and the test crashes. `LautiAudio` is concrete, so fakes `implements` it and must cover every public method.
- In Kids Mode, a card with an empty playlist plings instead of playing. Give cards media (`aLocalMedia(card.playlist)`) when a test expects playback.
