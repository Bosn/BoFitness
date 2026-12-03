#!/bin/bash
# Print the name of an available iPhone simulator (or its UDID with --udid).
# Prefers iPhone 17 Pro Max, then any Pro Max, then any iPhone, on the newest iOS runtime first.
# BOFIT_SIMULATOR_UDID selects a specific available iPhone, including a named QA device.
set -uo pipefail
field=1
if [ "${1:-}" = "--udid" ]; then field=2; fi

if [ -n "${BOFIT_SIMULATOR_UDID:-}" ]; then
  xcrun simctl list devices available -j | python3 -c '
import json, sys
requested, field = sys.argv[1:]
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if ".SimRuntime.iOS-" not in runtime:
        continue
    for device in devices:
        if device["udid"].lower() == requested.lower() and ".iPhone-" in device.get("deviceTypeIdentifier", ""):
            print(device["udid"] if field == "2" else device["name"])
            sys.exit(0)
sys.exit(f"pick-simulator: no available iPhone matches {requested}")
' "$BOFIT_SIMULATOR_UDID" "$field"
  exit $?
fi

listing="$(xcrun simctl list devices available 2>&1)"
status=$?
if [ "$status" -ne 0 ]; then
  echo "pick-simulator: xcrun simctl list failed ($status): $listing" >&2
  exit 1
fi

# Lines look like "    iPhone 17 Pro Max (UDID) (Shutdown)" under "-- iOS 26.0 --" headers.
# Keep iOS sections only, emit "name|udid", newest runtime (listed last) first.
devices="$(printf '%s\n' "$listing" \
  | awk '/^-- /{ ios = ($0 ~ /^-- iOS /); next } ios && /^[[:space:]]+iPhone/' \
  | sed -E -n 's/^[[:space:]]+(iPhone.*[^[:space:]])[[:space:]]+\(([0-9A-Fa-f-]+)\)[[:space:]]+\([^()]*\).*$/\1|\2/p' \
  | awk '{ line[NR] = $0 } END { for (i = NR; i > 0; i--) print line[i] }')"

if [ -z "$devices" ]; then
  echo "pick-simulator: no available iPhone simulator" >&2
  printf '%s\n' "$listing" >&2
  exit 1
fi

choice="$(printf '%s\n' "$devices" | awk -F'|' '$1 == "iPhone 17 Pro Max"' | head -n 1)"
if [ -z "$choice" ]; then choice="$(printf '%s\n' "$devices" | awk -F'|' '$1 ~ /Pro Max/' | head -n 1)"; fi
if [ -z "$choice" ]; then choice="$(printf '%s\n' "$devices" | head -n 1)"; fi

printf '%s\n' "$choice" | cut -d'|' -f"$field"
