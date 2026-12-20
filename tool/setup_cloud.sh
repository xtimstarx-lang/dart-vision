#!/usr/bin/env bash
# Richtet eine frische Cloud-Umgebung für die Entwicklung ein:
# installiert Flutter (stable, gleiche Version wie in der CI) und holt die
# Abhängigkeiten. Ein Android-SDK ist dort nicht nötig, die APK baut GitHub
# Actions.
set -euo pipefail

FLUTTER_VERSION="3.50.3"
SDK_DIR="${HOME}/sdk"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [ ! -x "${SDK_DIR}/flutter/bin/flutter" ]; then
  mkdir -p "${SDK_DIR}"
  git clone --depth 1 --branch "${FLUTTER_VERSION}" \
    https://github.com/flutter/flutter.git "${SDK_DIR}/flutter"
fi
export PATH="${SDK_DIR}/flutter/bin:${PATH}"

flutter config --no-analytics >/dev/null
dart --disable-analytics >/dev/null
flutter --version

(cd "${ROOT}/packages/core" && dart pub get)
(cd "${ROOT}/app" && flutter pub get)

echo "Fertig. PATH ergänzen mit: export PATH=${SDK_DIR}/flutter/bin:\$PATH"
