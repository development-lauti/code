# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

How the app is built (domain model, storage, audio, NFC, music server, UI) is described in **`docs/ARCHITECTURE.md`**. Read the relevant section before changing a subsystem. When a change alters how a subsystem works, update that file, not this one.

## Commands

```bash
flutter run --dart-define-from-file=secrets/podcast_index.json            # Run on connected Android device
flutter run -d linux --dart-define-from-file=secrets/podcast_index.json   # Run on Linux desktop (no Android needed)
flutter build apk --dart-define-from-file=secrets/podcast_index.json      # Build release APK (play flavor, the default)
scripts/fdroid_prepare.sh && flutter build apk --flavor fdroid  # F-Droid build; prepare script edits the tree, use a scratch clone
scripts/export_public.sh ../lauti-public v1.0.1             # Export HEAD as one commit to the public GitHub repo (see below)
scripts/github_release.sh ../lauti-public v1.0.1           # After pushing the tag: per-ABI F-Droid APKs as a GitHub release (Obtainium)
flutter analyze                                # Lint
flutter test                                   # Run all unit tests
flutter test test/lauti_playlist_test.dart     # Run a single test file
scripts/coverage.sh                            # Tests with coverage, enforces 80 % lines
flutter gen-l10n                               # Regenerate l10n after editing lib/l10n/*.arb
scripts/record_journey.sh kids_mode            # Record a YouTube journey clip (Linux/Xvfb; --android for emulator)
(cd video && npm run render -- kids_mode)      # Render it with Motion Canvas → video/output/ (docs/VIDEOS.md)
```

On Linux, NFC is simulated via `NfcLinuxImpl.simulateCardAttached(cardId)`. Recording on Linux needs `parecord`, `pactl` and `ffmpeg` installed.

**Resetting app data on Linux:** the SQLite DB is at `.dart_tool/sqflite_common_ffi/databases/lauti_domain.db` (inside the project). Delete it to start fresh. `./refresh.sh` simulates a new user (also clears `shared_preferences`, keeps Navidrome credentials); `./refresh.sh --all` wipes those too. `shared_preferences` on Linux lives under `com.example.lauti/shared_preferences.json`, possibly inside a snap/flatpak sandbox (e.g. `~/snap/code/<rev>/.local/share/...` when launched from a snap VS Code).

## Rules that bite

- **No state-management library.** Domain objects use `onModify`/`offModify` callbacks, and widgets `setState` in them. Don't introduce Provider/Riverpod/Bloc.
- **Persistence:** setters only save when `_isPersistedToDb` is set. New objects must be inserted, then `markPersistedToDb()`.
- **Startup order** in `main()`: `LautiDb.initialize()` before `Lauti()`, then `Lauti.initialize()`. `PasswordService.initialize()` and `NavidromeService.instance.load()` also run in `main()`.
- **In-app purchases** must stay behind `Platform.isAndroid || Platform.isIOS`, because the plugin isn't registered on desktop. Import `in_app_purchase` only in `lib/support/store_backend_play.dart`; the F-Droid build deletes that file and the plugin.

## Build flavors and releases

Details: "Build flavors" in `docs/ARCHITECTURE.md`, release and F-Droid steps in `docs/fdroid.md`.

- **Two Android flavors, same `applicationId` `com.limonaturan.lauti`:** `play` (default via `default-flavor: play` in `pubspec.yaml`; Play Billing donations) and `fdroid` (no proprietary libs; Support opens `donateUrl` = `https://ko-fi.com/development_lauti` in `lib/support/donate_link.dart`, chosen at runtime by `appFlavor == 'fdroid'`).
- **Never run `scripts/fdroid_prepare.sh` in this checkout.** It removes `in_app_purchase` from `pubspec.yaml`, deletes `store_backend_play.dart` and rewrites `store_backend_select.dart`. Use a scratch copy.
- **No proprietary dependencies** (Google Play Services, ML Kit, Firebase, Play Billing outside `store_backend_play.dart`): F-Droid rejects them. The QR scanner is `flutter_zxing` in both flavors. Check a new plugin's Android deps before adding it.
- **Output paths include the flavor:** `build/app/outputs/bundle/playRelease/app-play-release.aab`, `build/app/outputs/flutter-apk/app-play-release.apk`.
- **Versioning:** bump **both** parts of `version:` per release (e.g. `1.0.1+58`). F-Droid finds releases by tag `v<versionName>`, so a version name must never repeat. Add `fastlane/metadata/android/{en-US,de-DE}/changelogs/<versionCode>.txt` for each release.
- **Two repos:** `origin` is the private Gitea (full history). The public repo is `github.com/development-lauti/code` (GPL-3.0-or-later), local clone `../lauti-public`. Publish only via `scripts/export_public.sh ../lauti-public v<versionName>` (one squashed commit per release, author `Peter Schuch <limonaturan@gmail.com>`), then `git -C ../lauti-public push origin main --tags`. Never push the private history to GitHub: it has a work email in it. `development-lauti/lauti` is the website, not the code.
- **Store listing for F-Droid** lives in `fastlane/metadata/android/` (texts, icon, screenshots, feature graphic). The fdroiddata recipe, the submission (fork `gitlab.com/limonaturan/fdroiddata`, branch `com.limonaturan.lauti`) and how to update it are in `docs/fdroid.md` → "Submission"; re-check the recipe with `fdroid lint` after changing it.
- **Podcast Index key/secret** live only in `secrets/podcast_index.json`: committed to the private repo, excluded by `export_public.sh` (which also aborts if one of its values shows up in the export). Never put them in source. Builds without `--dart-define-from-file=secrets/podcast_index.json` (incl. F-Droid) have no online podcast search.
- **Don't commit build output.** `android/app/.cxx/` and the vendored plugin's `build/` are gitignored; they leak local paths into the public repo.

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
