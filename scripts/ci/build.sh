#!/bin/bash
# Build the app, its Live Activity and the interface tests once for the simulator,
# keep the full log, and print each compiler error a single time.
set -uo pipefail
cd "$(dirname "$0")/../.."
log="${1:-build.log}"
mkdir -p "$(dirname "$log")"
derived="${BOFIT_DERIVED_DATA:-${RUNNER_TEMP:-$PWD/.build}/BoFitDerivedData}"

udid="$(./scripts/ci/pick-simulator.sh --udid)"
if [ -z "$udid" ]; then
  echo "No iPhone simulator is available." | tee "$log"
  exit 1
fi
echo "Simulator: $(./scripts/ci/pick-simulator.sh) ($udid)"

xcodebuild build-for-testing \
  -project BoFit.xcodeproj \
  -scheme BoFit \
  -destination "platform=iOS Simulator,id=$udid" \
  -derivedDataPath "$derived" \
  CODE_SIGNING_ALLOWED=NO \
  COMPILER_INDEX_STORE_ENABLE=NO \
  OTHER_SWIFT_FLAGS='$(inherited) -continue-building-after-errors' \
  >"$log" 2>&1
status=$?

grep -E "(error|fatal error):" "$log" | sed -E "s#^$PWD/##" | sort -u | head -n 300
tail -n 4 "$log"
exit "$status"
