#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

DESTINATION='platform=iOS Simulator,name=iPad Pro (11-inch) (4th generation),OS=17.0'

if [[ "${1:-}" == "--device" ]]; then
  shift
  if [[ -z "${INK_DEVICE_ID:-}" ]]; then
    echo "error: INK_DEVICE_ID is required with --device" >&2
    exit 2
  fi
  DESTINATION="platform=iOS,id=${INK_DEVICE_ID}"
fi

xcodebuild \
  -project DigitalInkEngine.xcodeproj \
  -scheme DigitalInkEngine \
  -destination "$DESTINATION" \
  -derivedDataPath build \
  "$@" \
  test
