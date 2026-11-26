#!/usr/bin/env bash
# Runs the tests with coverage and checks line-coverage thresholds.
# Excludes generated code, l10n, third_party and files marked `coverage:ignore-file`.
# Usage: scripts/coverage.sh [--no-test]   (env: MIN_OVERALL, default 80)
# Needs only awk (no lcov).
set -euo pipefail
cd "$(dirname "$0")/.."

MIN_OVERALL="${MIN_OVERALL:-80}"

if [ "${1:-}" != "--no-test" ]; then
  flutter test -j 1 --coverage
fi

awk -v min="$MIN_OVERALL" '
  /^SF:/ { file = substr($0, 4); skip = (file ~ /(\.g\.dart|\.freezed\.dart|\/l10n\/|third_party)/); next }
  /^DA:/ && !skip { split(substr($0, 4), a, ","); tot[file]++; if (a[2] > 0) hit[file]++ }
  END {
    for (f in tot) { t += tot[f]; h += hit[f]; printf "%5.1f%%  %4d/%-4d  %s\n", 100 * hit[f] / tot[f], hit[f], tot[f], f | "sort -n" }
    close("sort -n")
    pct = t ? 100 * h / t : 0
    printf "\nOverall: %.1f%% (%d/%d lines), minimum %d%%\n", pct, h, t, min
    exit (pct < min)
  }' coverage/lcov.info
