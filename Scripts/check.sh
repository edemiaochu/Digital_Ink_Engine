#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

EXPECTED_XCODEGEN="2.49.0"
EXPECTED_SHA256="ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53"

if [[ -x "tools/xcodegen/xcodegen" ]]; then
  XCODEGEN="tools/xcodegen/xcodegen"
elif command -v xcodegen >/dev/null 2>&1; then
  XCODEGEN="$(command -v xcodegen)"
else
  echo "error: xcodegen not found. See README for installation." >&2
  exit 1
fi

VERSION="$("$XCODEGEN" --version | head -n 1)"
if [[ "$VERSION" != *"$EXPECTED_XCODEGEN"* ]]; then
  echo "error: expected XcodeGen $EXPECTED_XCODEGEN, got: $VERSION" >&2
  exit 1
fi

if [[ -f "tools/xcodegen/xcodegen.zip" ]]; then
  echo "$EXPECTED_SHA256  tools/xcodegen/xcodegen.zip" | shasum -a 256 -c -
fi

"$XCODEGEN" generate
./Scripts/test.sh
