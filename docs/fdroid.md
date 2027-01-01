# Publishing on F-Droid

Lauti's `fdroid` flavor builds without proprietary libraries (see "Build flavors" in `docs/ARCHITECTURE.md`). In it, Support opens the Ko-fi page (`donateUrl` in `lib/support/donate_link.dart`) instead of Play Billing.

F-Droid builds from the **public** repo https://github.com/development-lauti/code (GPL-3.0-or-later). This private repo keeps the full history; releases are exported to the public one as a single commit each, with `scripts/export_public.sh`. Store texts, icon, screenshots and changelogs come from `fastlane/metadata/android/` in the repo.

## Releasing a version

1. Bump `version:` in `pubspec.yaml`, **both parts** (e.g. `1.0.1+58`): F-Droid finds releases by tag (`v1.0.1`), so every release needs a new version name. Add `fastlane/metadata/android/{en-US,de-DE}/changelogs/58.txt`. Commit.
2. `scripts/export_public.sh ../lauti-public v1.0.1` creates one public commit and tags it. Review it, then `git -C ../lauti-public push origin main --tags`.
3. `scripts/github_release.sh ../lauti-public v1.0.1` builds the three F-Droid-flavor APKs (per ABI, release key, versionCodes 1000/2000/4000 + build number) from that tag in a scratch clone, checks the signing certificate and publishes them as a GitHub release (needs `gh` logged in as limonaturan). Obtainium users update from these; the README links to it.
4. Once the F-Droid MR is merged: F-Droid's bot sees the new tag (`UpdateCheckMode: Tags`) and adds the build to the recipe on its own (`AutoUpdateMode: Version`). Allow a few days.

**Online podcast search:** the Podcast Index key and secret live only in the private `secrets/podcast_index.json` and are never exported. F-Droid's own builds therefore have no online podcast search (the sheet then only suggests feeds the user added). The store description mentions the search, so qualify it there before Lauti goes live on F-Droid. The GitHub release APKs do have it: `github_release.sh` passes the file with `--dart-define-from-file`.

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
    versionCode: 1059
    commit: 287989bec07eccb830270e6aef7585458fcaa3de
    output: build/app/outputs/flutter-apk/app-armeabi-v7a-fdroid-release.apk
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
      - flutter build apk --release --flavor fdroid --split-per-abi --target-platform=android-arm
    ndk: 28.2.13676358

  - versionName: 1.0.0
    versionCode: 2059
    commit: 287989bec07eccb830270e6aef7585458fcaa3de
    output: build/app/outputs/flutter-apk/app-arm64-v8a-fdroid-release.apk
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
      - flutter build apk --release --flavor fdroid --split-per-abi --target-platform=android-arm64
    ndk: 28.2.13676358

  - versionName: 1.0.0
    versionCode: 4059
    commit: 287989bec07eccb830270e6aef7585458fcaa3de
    output: build/app/outputs/flutter-apk/app-x86_64-fdroid-release.apk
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
      - flutter build apk --release --flavor fdroid --split-per-abi --target-platform=android-x64
    ndk: 28.2.13676358

AutoUpdateMode: Version
UpdateCheckMode: Tags
VercodeOperation:
  - '%c + 1000'
  - '%c + 2000'
  - '%c + 4000'
UpdateCheckData: pubspec.yaml|version:\s.+\+(\d+)|.|version:\s(.+)\+
CurrentVersion: 1.0.0
CurrentVersionCode: 4059
```

- Checked with fdroidserver 2.4.6: `fdroid lint` passes and `fdroid rewritemeta` leaves the file unchanged.
- One build per ABI with Flutter's `--split-per-abi --target-platform=…`: Android's ABI split then also drops other ABIs' plugin libs (CameraX, DataStore), which `--target-platform` alone doesn't (F-Droid's report flags that as "APK has different libs in different ABI"). Flutter numbers split APKs 1000 × abi + build number (armeabi-v7a 1, arm64-v8a 2, x86_64 4), so F-Droid versionCodes are 1059 / 2059 / 4059 via `VercodeOperation`; outputs are `app-<abi>-fdroid-release.apk`. Play keeps the plain pubspec code.
- `commit` is the full hash of the public release commit (fdroiddata wants no tags there).
- Signed by F-Droid (no reproducible builds yet): Flutter + NDK reproducibility is unverified. Switching to our own key later would force F-Droid users to reinstall.
- `ndk` is Flutter's default NDK. `flutter_zxing` compiles zxing-cpp from bundled C++ sources with it; nothing prebuilt is downloaded.
- If F-Droid's scanner flags the `.wasm` web asset inside the `flutter_zxing` pub package, add a `scanignore` entry for it (the reviewers will say which path).

## Submission

Merge request https://gitlab.com/fdroid/fdroiddata/-/merge_requests/59401 from the fork https://gitlab.com/limonaturan/fdroiddata, branch `com.limonaturan.lauti`, into `fdroid/fdroiddata` `master`. Its pipeline passed (incl. `fdroid build` of all three ABIs), but a reviewer **closed it on 2026-11-27**: an app must be maintained publicly for more than 3 months, and the public repo only started on 2026-11-26 (the private history doesn't count).

**Plan:** keep exporting every release to the public repo. From about **2027-03-01**, update the recipe on the fork branch to the latest public release (`commit` hash, the three `versionCode`s = 1000/2000/4000 + build number, `CurrentVersion`, `CurrentVersionCode`), check that the fork pipeline is green, then ask on the MR (or in F-Droid's Matrix chat) to reopen it. Don't open a new MR. After the merge, F-Droid's bot updates the recipe on new tags.

Fork CI notes: GitLab requires identity verification before the fork can run CI (otherwise pipelines fail as "yaml invalid" with 0 jobs). The MR's Reports tab lists the APK scan; "Major" findings must be fixed, permissions are explained in the MR text.

Updating the recipe in the merge request (this machine's SSH key is registered with GitLab):

```bash
S=$(mktemp -d)
git clone --depth 1 --filter=blob:none --sparse --branch com.limonaturan.lauti \
  git@gitlab.com:limonaturan/fdroiddata.git $S/fd && cd $S/fd
git sparse-checkout set --no-cone /metadata/com.limonaturan.lauti.yml
# edit metadata/com.limonaturan.lauti.yml (keep it equal to the recipe above), then:
git commit -am "Lauti: <what changed>" && git push
```

Check a changed recipe first: in a folder with `metadata/com.limonaturan.lauti.yml` and fdroiddata's `config/categories.yml`, run `fdroid lint com.limonaturan.lauti` and `fdroid rewritemeta com.limonaturan.lauti` (the latter must not change the file). `pip install fdroidserver` needs Python ≥ 3.10 (`python3.12 -m venv`).

Merge-request facts for the reviewers: GPL-3.0-or-later; no ads, no tracking; no proprietary libraries (the fdroid flavor drops Play Billing via `scripts/fdroid_prepare.sh`; QR scanning is zxing-cpp); network only for user-chosen podcast feeds and the user's own music server, plus LAN coupling between the user's own phones.
