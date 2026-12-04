#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -x "tools/xcodegen/xcodegen" ]]; then
  XCODEGEN="tools/xcodegen/xcodegen"
elif command -v xcodegen >/dev/null 2>&1; then
  XCODEGEN="$(command -v xcodegen)"
else
  echo "error: xcodegen not found. See README for installation." >&2
  exit 1
fi

"$XCODEGEN" generate

xcodebuild \
  -project DigitalInkEngine.xcodeproj \
  -scheme DigitalInkEngine \
  -destination 'platform=iOS Simulator,name=iPad Pro (11-inch) (4th generation),OS=17.0' \
  -derivedDataPath build \
  build
