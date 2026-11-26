#!/usr/bin/env bash
# Prepares a checkout for the F-Droid build, which must not contain Google
# Play Billing: removes the in_app_purchase plugin and switches the Support
# store backend to the stub (the F-Droid build links to a donation page).
#
# CHANGES THE WORKING TREE (pubspec.yaml, pubspec.lock, one Dart file). It is
# meant for F-Droid's build checkout (`prebuild` in the fdroiddata recipe).
# Locally, run it in a scratch clone, or `git restore .` afterwards.
#
# Then: flutter build apk --release --flavor fdroid
set -euo pipefail
cd "$(dirname "$0")/.."

flutter pub remove in_app_purchase

cat > lib/support/store_backend_select.dart <<'DART'
// Picks the store backend for this build. scripts/fdroid_prepare.sh rewrote
// this line for the F-Droid build, which has no Play Billing.
export 'store_backend_none.dart' show createStoreBackend;
DART

# The Play backend is the only in_app_purchase user; drop it too so nothing
# can import the removed plugin.
rm -f lib/support/store_backend_play.dart

if grep -rn "package:in_app_purchase" lib; then
  echo "fdroid_prepare: in_app_purchase is still imported (see above)" >&2
  exit 1
fi
echo "fdroid_prepare: done. Build with: flutter build apk --release --flavor fdroid"
