#!/usr/bin/env bash
# Builds the F-Droid flavor APKs (one per ABI, signed with the release key from
# android/key.properties) from a tag of the PUBLIC repo and publishes them as a
# GitHub release there, so they can be installed manually or via Obtainium.
#
# Usage: scripts/github_release.sh <public-repo-dir> <tag>
#   e.g. scripts/github_release.sh ../lauti-public v1.0.2
# Run after scripts/export_public.sh and pushing the tag. Needs `gh` logged in
# with write access to github.com/development-lauti/code.
#
# Set LAUTI_JDK to a JDK 17-21 directory if the default Java is newer.
# Builds in a scratch clone, because scripts/fdroid_prepare.sh edits the tree.
set -euo pipefail
cd "$(dirname "$0")/.."

public=${1:?usage: scripts/github_release.sh <public-repo-dir> <tag>}
tag=${2:?usage: scripts/github_release.sh <public-repo-dir> <tag>}
repo=development-lauti/code
version=${tag#v}
[[ -f android/key.properties ]] || { echo "github_release: android/key.properties missing" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git clone -q --branch "$tag" "$public" "$work/src"
cp android/key.properties "$work/src/android/"
# Gradle 8 needs JDK 17-21; LAUTI_JDK=<jdk dir> overrides a newer default.
[[ -n ${LAUTI_JDK:-} ]] && echo "org.gradle.java.home=$LAUTI_JDK" >> "$work/src/android/gradle.properties"
code=$(sed -n 's/^version: .*+//p' "$work/src/pubspec.yaml")

# The public tree has no secrets: pass the private Podcast Index key in.
defines=()
[[ -f secrets/podcast_index.json ]] &&
  defines=(--dart-define-from-file="$PWD/secrets/podcast_index.json")
(cd "$work/src" && scripts/fdroid_prepare.sh &&
  flutter build apk --release --flavor fdroid --split-per-abi "${defines[@]}")

mkdir "$work/out"
for abi in armeabi-v7a arm64-v8a x86_64; do
  cp "$work/src/build/app/outputs/flutter-apk/app-$abi-fdroid-release.apk" "$work/out/lauti-$version-$abi.apk"
done
(cd "$work/out" && sha256sum ./*.apk | sed 's| \./| |' > SHA256SUMS)

# build.gradle falls back to the debug key if the release key isn't usable;
# never publish that.
cert=1cce1bae52e59c171d2aa1c05bec6d5bf5aca683416968bfb6eac0cca5fb0550
apksigner=$(ls -d "${ANDROID_HOME:-$HOME/Android/Sdk}"/build-tools/*/apksigner | tail -1)
for apk in "$work"/out/*.apk; do
  "$apksigner" verify --print-certs "$apk" | grep -q "SHA-256 digest: $cert" \
    || { echo "github_release: $apk is not signed with the release key" >&2; exit 1; }
done

changelog="$work/src/fastlane/metadata/android/en-US/changelogs/$code.txt"
cat > "$work/notes.md" <<EOF
$(cat "$changelog" 2>/dev/null)

### Install

Download the APK for your phone. Most phones need **arm64-v8a**, older ones **armeabi-v7a**. Or add Lauti to [Obtainium](https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/$repo) to get updates automatically.

This is the F-Droid flavor: no Google libraries, donations via Ko-fi.

Signing certificate SHA-256: \`1c:ce:1b:ae:52:e5:9c:17:1d:2a:a1:c0:5b:ec:6d:5b:f5:ac:a6:83:41:69:68:bf:b6:ea:c0:cc:a5:fb:05:50\`

A later F-Droid version will be signed by F-Droid, so switching between them requires uninstalling first, which removes the app's data.
EOF

gh release create "$tag" -R "$repo" --verify-tag --title "Lauti $version" \
  --notes-file "$work/notes.md" "$work"/out/*.apk "$work/out/SHA256SUMS"
