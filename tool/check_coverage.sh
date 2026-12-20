#!/usr/bin/env bash
# Führt die Tests des Core-Pakets mit Abdeckungsmessung aus und bricht ab,
# wenn weniger als MIN_COVERAGE Prozent der Zeilen getestet sind
# (Vorgabe aus BAU_PROMPT.md, Meilenstein M2: mindestens 90 %).
set -euo pipefail

MIN_COVERAGE="${MIN_COVERAGE:-90}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${ROOT}/packages/core"

rm -rf coverage
dart test --coverage-path=coverage/lcov.info

awk -F: -v min="${MIN_COVERAGE}" '
  /^LF:/ { total_found += $2 }
  /^LH:/ { total_hit += $2 }
  END {
    pct = 100 * total_hit / total_found
    printf "Abdeckung Core-Paket: %.1f %% (%d von %d Zeilen)\n", pct, total_hit, total_found
    if (pct < min) {
      printf "Zu wenig: mindestens %s %% verlangt.\n", min
      exit 1
    }
  }' coverage/lcov.info
