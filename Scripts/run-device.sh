#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID="com.luokun.DigitalInkEngine"

if [[ -z "${INK_DEVICE_ID:-}" ]]; then
  DETECTED="$(python3 - <<'PY'
import json
import subprocess
import sys
import tempfile

path = tempfile.mktemp(suffix=".json")
subprocess.run(
    ["xcrun", "devicectl", "list", "devices", "--json-output", path],
    check=True,
    stdout=subprocess.DEVNULL,
    stderr=subprocess.DEVNULL,
)
with open(path) as handle:
    data = json.load(handle)

candidates = []
for device in data.get("result", {}).get("devices", []):
    props = device.get("properties", {})
    state = props.get("state", {})
    connection = device.get("connectionProperties", {})
    hardware = device.get("hardwareProperties", {})
    name = hardware.get("marketingName", device.get("deviceProperties", {}).get("name", ""))
    is_physical = "developerModeStatus" in state
    is_ipad = "iPad" in name
    is_ready = connection.get("pairingState") == "paired" and state.get("bootState") == "booted"
    if is_physical and is_ipad and is_ready:
        candidates.append(hardware.get("udid") or device.get("identifier"))

if len(candidates) == 1:
    print(candidates[0])
else:
    sys.exit(3)
PY
)" || {
    echo "error: could not auto-detect exactly one connected iPad." >&2
    echo "Set INK_DEVICE_ID to the UDID from: xcrun devicectl list devices" >&2
    exit 2
  }
  INK_DEVICE_ID="$DETECTED"
fi

echo "Using device: $INK_DEVICE_ID"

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
  -destination "platform=iOS,id=${INK_DEVICE_ID}" \
  -derivedDataPath build \
  -allowProvisioningUpdates \
  -allowProvisioningDeviceRegistration \
  build

APP="build/Build/Products/Debug-iphoneos/DigitalInkEngine.app"
xcrun devicectl device install app --device "$INK_DEVICE_ID" "$APP"
xcrun devicectl device process launch --device "$INK_DEVICE_ID" "$BUNDLE_ID"
