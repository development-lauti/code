#!/usr/bin/env bash
#
# Reset local Lauti data so the next `flutter run -d linux` behaves like a
# brand-new install: no cards, no sets, default password (1234), onboarding
# inline product tour active again.
#
# By default it keeps the music-server (Navidrome) URL / user / password so you
# don't have to retype them. Pass --all to wipe those too.
#
#   ./refresh.sh          # fresh start, keep Navidrome credentials
#   ./refresh.sh --all    # wipe everything, including Navidrome credentials
#
set -euo pipefail
cd "$(dirname "$0")"

KEEP_NAVIDROME=1
if [[ "${1:-}" == "--all" ]]; then
  KEEP_NAVIDROME=0
elif [[ -n "${1:-}" ]]; then
  echo "Unknown option: $1 (use --all or no argument)" >&2
  exit 2
fi

echo "==> Deleting app databases"
rm -fv .dart_tool/sqflite_common_ffi/databases/lauti_domain.db
rm -fv .dart_tool/sqflite_common_ffi/databases/lauti.db

echo "==> Locating shared_preferences.json"
# The file lives under the Flutter application id (com.example.lauti). Depending
# on how the app / editor is launched it can be in the plain XDG dir or inside a
# snap/flatpak sandbox, so search the usual roots.
SEARCH_ROOTS=(
  "$HOME/.local/share"
  "$HOME/.config"
  "$HOME/snap"
  "$HOME/.var/app"
)
mapfile -t PREF_FILES < <(
  for root in "${SEARCH_ROOTS[@]}"; do
    [[ -d "$root" ]] || continue
    find "$root" -maxdepth 8 -type f -name shared_preferences.json 2>/dev/null \
      | grep -E '/(com\.example\.lauti|lauti)/shared_preferences\.json$' || true
  done | sort -u
)

if [[ ${#PREF_FILES[@]} -eq 0 ]]; then
  echo "   none found yet (the app hasn't stored preferences) — nothing to reset"
else
  for f in "${PREF_FILES[@]}"; do
    cp "$f" "$f.bak"
    if [[ $KEEP_NAVIDROME -eq 1 ]] && command -v python3 >/dev/null 2>&1; then
      python3 - "$f" <<'PY'
import json, sys
p = sys.argv[1]
try:
    d = json.load(open(p))
except Exception:
    d = {}
keep = {
    k: v for k, v in d.items()
    if k.startswith("flutter.navidrome_") and k != "flutter.navidrome_ever_connected"
}
json.dump(keep, open(p, "w"))
print("   %s  (kept %d Navidrome key%s)" % (p, len(keep), "" if len(keep) == 1 else "s"))
PY
    else
      echo '{}' > "$f"
      echo "   $f  (wiped)"
    fi
  done
fi

echo "==> Done. Backups written next to any modified file as *.bak"
echo "    Now run:  flutter run -d linux"
