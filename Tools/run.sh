#!/bin/zsh
# Builds, installs and launches Typewriter on the test simulator, always silent.
#   Tools/run.sh [launch args...]      e.g. Tools/run.sh -demo YES -type "Hello|world"
set -e
cd "$(dirname "$0")/.."
SIM=${SIM:-26F62EB3-2D46-4EF2-A826-E9E8F81E13F4}
xcodebuild -project Typewriter.xcodeproj -scheme Typewriter -configuration Debug \
  -destination "id=$SIM" -derivedDataPath .build/DerivedData build 2>&1 \
  | grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" | grep -v "appintentsmetadataprocessor" | head -40
APP=.build/DerivedData/Build/Products/Debug-iphonesimulator/Typewriter.app
[ -d "$APP" ] || exit 1
xcrun simctl install "$SIM" "$APP"
xcrun simctl terminate "$SIM" com.brucegao.typewriter >/dev/null 2>&1 || true
xcrun simctl launch "$SIM" com.brucegao.typewriter -sound NO "$@"
