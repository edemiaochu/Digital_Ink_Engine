#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID="com.luokun.DigitalInkEngine"
MODE=""
SMOKE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --simulator)
      MODE="simulator"
      shift
      ;;
    --device)
      MODE="device"
      shift
      ;;
    --smoke)
      SMOKE=1
      shift
      ;;
    *)
      echo "usage: $0 --simulator|--device [--smoke]" >&2
      exit 2
      ;;
  esac
done

if [[ -z "$MODE" ]]; then
  echo "usage: $0 --simulator|--device [--smoke]" >&2
  exit 2
fi

mkdir -p artifacts

if [[ "$MODE" == "simulator" ]]; then
  SIM_UDID="${SIMULATOR_UDID:-}"
  if [[ -z "$SIM_UDID" ]]; then
    SIM_UDID="$(xcrun simctl list devices booted -j | python3 -c '
import json, sys
data = json.load(sys.stdin)
for runtime, devices in data.get("devices", {}).items():
    if "iOS-17" not in runtime:
        continue
    for device in devices:
        if device.get("state") == "Booted" and "iPad" in device.get("name", ""):
            print(device["udid"])
            raise SystemExit
raise SystemExit(3)
')" || {
      echo "error: no booted iPad simulator found. Boot one in Xcode or set SIMULATOR_UDID." >&2
      exit 2
    }
  fi
  CONTAINER="$(xcrun simctl get_app_container "$SIM_UDID" "$BUNDLE_ID" data)"
  DEST="artifacts/simulator-${SIM_UDID}"
  rm -rf "$DEST"
  mkdir -p "$DEST"
  cp -R "$CONTAINER/Documents" "$DEST/"
  if [[ "$SMOKE" == "1" && ! -f "$DEST/Documents/launch-marker.txt" ]]; then
    echo "error: launch-marker.txt not found in simulator Documents" >&2
    exit 1
  fi
  echo "Exported simulator Documents to $DEST/Documents"
else
  if [[ -z "${INK_DEVICE_ID:-}" ]]; then
    echo "error: INK_DEVICE_ID is required with --device" >&2
    exit 2
  fi
  DEST="artifacts/device-${INK_DEVICE_ID}"
  RAW="$DEST/raw"
  rm -rf "$DEST"
  mkdir -p "$RAW"
  xcrun devicectl device copy from \
    --device "$INK_DEVICE_ID" \
    --domain-type appDataContainer \
    --domain-identifier "$BUNDLE_ID" \
    --source Documents \
    --destination "$RAW"
  mkdir -p "$DEST/Documents"
  cp -R "$RAW"/. "$DEST/Documents/"
  rm -rf "$RAW"
  if [[ "$SMOKE" == "1" && ! -f "$DEST/Documents/launch-marker.txt" ]]; then
    echo "error: launch-marker.txt not found in device Documents" >&2
    exit 1
  fi
  echo "Exported device Documents to $DEST/Documents"
fi
