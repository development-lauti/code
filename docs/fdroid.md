# Publishing on F-Droid

Lauti's `fdroid` flavor builds without proprietary libraries (see "Build flavors" in `docs/ARCHITECTURE.md`). In it, Support opens the Ko-fi page (`donateUrl` in `lib/support/donate_link.dart`) instead of Play Billing.

F-Droid builds from the **public** repo https://github.com/development-lauti/code (GPL-3.0-or-later). This private repo keeps the full history; releases are exported to the public one as a single commit each, with `scripts/export_public.sh`. Store texts, icon, screenshots and changelogs come from `fastlane/metadata/android/` in the repo.

## Releasing a version

1. Bump `version:` in `pubspec.yaml`, **both parts** (e.g. `1.0.1+58`): F-Droid finds releases by tag (`v1.0.1`), so every release needs a new version name. Add `fastlane/metadata/android/{en-US,de-DE}/changelogs/58.txt`. Commit.
2. `scripts/export_public.sh ../lauti-public v1.0.1` creates one public commit and tags it. Review it, then `git -C ../lauti-public push origin main --tags`.
3. F-Droid's bot sees the new tag (`UpdateCheckMode: Tags`) and adds the build to the recipe on its own (`AutoUpdateMode: Version`). Allow a few days.

## Build locally like F-Droid

```bash
cp -r ../lauti-public /tmp/lauti-fdroid && cd /tmp/lauti-fdroid   # the script edits the tree
scripts/fdroid_prepare.sh
flutter build apk --release --flavor fdroid
# nothing non-free may be left:
(cd android && ./gradlew -q :app:dependencies --configuration fdroidReleaseRuntimeClasspath) \
  | grep -iE "billing|mlkit|gms|firebase"   # must print nothing
```

## fdroiddata recipe

File `metadata/com.limonaturan.lauti.yml` in https://gitlab.com/fdroid/fdroiddata:

```yaml
Categories:
  - Local Media Player
  - Multimedia
  - Podcast
License: GPL-3.0-or-later
AuthorName: Peter Schuch
WebSite: https://development-lauti.github.io/lauti/
SourceCode: https://github.com/development-lauti/code
IssueTracker: https://github.com/development-lauti/code/issues
Donate: https://ko-fi.com/development_lauti

AutoName: Lauti

RepoType: git
Repo: https://github.com/development-lauti/code.git

Builds:
  - versionName: 1.0.0
    versionCode: 57
    commit: v1.0.0
    output: build/app/outputs/flutter-apk/app-fdroid-release.apk
    srclibs:
      - flutter@3.47.6
    rm:
      - ios
      - macos
      - windows
      - linux
      - web
    prebuild:
      - export PATH=$$flutter$$/bin:$PATH
      - flutter config --no-analytics
      - scripts/fdroid_prepare.sh
    build:
      - export PATH=$$flutter$$/bin:$PATH
      - flutter build apk --release --flavor fdroid
    ndk: 28.2.13676358

AutoUpdateMode: Version
UpdateCheckMode: Tags
CurrentVersion: 1.0.0
CurrentVersionCode: 57
```

- Checked with fdroidserver 2.4.6: `fdroid lint` passes and `fdroid rewritemeta` leaves the file unchanged.
- `ndk` is Flutter's default NDK. `flutter_zxing` compiles zxing-cpp from bundled C++ sources with it; nothing prebuilt is downloaded.
- If F-Droid's scanner flags the `.wasm` web asset inside the `flutter_zxing` pub package, add a `scanignore` entry for it (the reviewers will say which path).

## Submitting (you, once)

1. Create a GitLab account and fork https://gitlab.com/fdroid/fdroiddata.
2. In the fork, on a new branch named `com.limonaturan.lauti`, add the recipe above as `metadata/com.limonaturan.lauti.yml`.
3. Push and open a merge request; fill in the "new app" template. The CI pipeline lints and test-builds it; fix whatever it reports.
4. The reviewers usually answer within days to a few weeks. After the merge the app appears on F-Droid with the next index update (about 1–3 days).

Optional, to catch problems before the merge request: `pip install fdroidserver`, then `fdroid lint com.limonaturan.lauti` and `fdroid build -v -l com.limonaturan.lauti` inside the fdroiddata checkout.
