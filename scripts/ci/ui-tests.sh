#!/bin/bash
# Run the screenshot tour, clipboard check and remaining interface tests built by build.sh.
# Export attachments under their test names and report the result of each pass.
# Usage: ui-tests.sh <output directory>. Set BOFIT_FRESH_INSTALL=1 to uninstall the app from the
# simulator before each pass, which continuous integration always does.
# Set BOFIT_TEST_PINYIN=1 on a simulator configured with the Simplified Chinese Pinyin keyboard
# to run the native composition check in its own pass and require it to pass without skipping.
set -uo pipefail
cd "$(dirname "$0")/../.."
out="${1:?output directory}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
derived="${BOFIT_DERIVED_DATA:-${RUNNER_TEMP:-$PWD/.build}/BoFitDerivedData}"
results="${BOFIT_RESULTS:-${RUNNER_TEMP:-$PWD/.build}/BoFitResults}"
mkdir -p "$results"

udid="$(./scripts/ci/pick-simulator.sh --udid)"
if [ -z "$udid" ]; then
  echo "No iPhone simulator is available." | tee "$out/ui-tests.log"
  exit 1
fi
echo "Simulator: $(./scripts/ci/pick-simulator.sh) ($udid)"
destination="platform=iOS Simulator,id=$udid"
bundle_id="com.bosn.BoFit"
runner_id="com.bosn.BoFit.UITests.xctrunner"

# Boot ahead of the first launch so the first test does not absorb the boot time.
xcrun simctl boot "$udid" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$udid" -b >"$out/boot.log" 2>&1 &
boot=$!
for _ in $(seq 1 300); do
  kill -0 "$boot" 2>/dev/null || break
  sleep 1
done
if kill -0 "$boot" 2>/dev/null; then
  echo "The simulator did not report booted within 300 s; continuing."
  kill "$boot" 2>/dev/null || true
fi
wait "$boot" 2>/dev/null || true
xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularBars 4 --wifiBars 3 >/dev/null 2>&1 || true

# run <label> <xcodebuild test selection arguments...>
run() {
  local label="$1"
  shift
  local bundle="$results/$label.xcresult"
  local log="$out/$label.log"
  local shots="$out/$label"
  rm -rf "$bundle" "$shots"
  mkdir -p "$shots"
  # Release both processes before the next XCUITest session takes the device.
  xcrun simctl terminate "$udid" "$runner_id" >/dev/null 2>&1 || true
  xcrun simctl terminate "$udid" "$bundle_id" >/dev/null 2>&1 || true
  # A fresh install also drops the Live Activity and the container. On a developer's Mac that container may
  # hold a library worth keeping, so remove it only in continuous integration or when asked to.
  if [ "${GITHUB_ACTIONS:-}" = "true" ] || [ "${BOFIT_FRESH_INSTALL:-0}" = "1" ]; then
    xcrun simctl uninstall "$udid" "$bundle_id" >/dev/null 2>&1 || true
  fi
  echo "Running the $label pass."
  xcodebuild test-without-building \
    -project BoFit.xcodeproj \
    -scheme BoFit \
    -destination "$destination" \
    -derivedDataPath "$derived" \
    -resultBundlePath "$bundle" \
    -parallel-testing-enabled NO \
    "$@" \
    CODE_SIGNING_ALLOWED=NO \
    >"$log" 2>&1
  local status=$?
  grep -E "error:|Test [Cc]ase .* (passed|failed|skipped)|Executed [0-9]+ test|\*\* TEST" "$log" \
    | sed -E "s#^$PWD/##" | awk '!seen[$0]++' | head -n 200
  tail -n 4 "$log"
  if [ -d "$bundle" ]; then
    if ! xcrun xcresulttool export attachments --path "$bundle" --output-path "$shots" >>"$log" 2>&1; then
      echo "Attachment export failed for $label (see $label.log)."
      return 1
    fi
    python3 scripts/ci/rename-attachments.py "$shots" || return 1
  else
    echo "No result bundle for $label."
  fi
  echo "$label: xcodebuild exited with $status"
  return "$status"
}

run tour -only-testing:BoFitUITests/ScreenshotTourTests
tour=$?

# Read the simulator clipboard from the host after the two copy actions. An iOS
# test runner is a different app and cannot reliably read BoFit's pasteboard.
run_clipboard() {
  printf '%s' 'BoFit clipboard fixture' | xcrun simctl pbcopy "$udid" || return 1
  run "$1" -only-testing:BoFitUITests/CopyWorkoutTests
}

run_clipboard clipboard
clipboard=$?
if [ "$clipboard" -eq 65 ] &&
    grep -Fq "Failed to launch app with identifier: $runner_id" "$out/clipboard.log" &&
    grep -Fq 'for reason: Busy ("Application failed preflight checks")' "$out/clipboard.log" &&
    ! grep -Fq "Test Case '-[" "$out/clipboard.log"; then
  echo "The simulator rejected the clipboard test runner as busy before any test started. Retrying once."
  sleep 2
  run_clipboard clipboard-retry
  clipboard=$?
fi

if [ "$clipboard" -eq 0 ]; then
  xcrun simctl pbpaste "$udid" | python3 -c '
import json, sys
workout = json.load(sys.stdin)
assert workout["documentType"] == "boFitWorkout"
assert workout["status"] == "completed"
assert workout["completedSetCount"] == 0
'
  clipboard=$?
fi

run tests \
  -skip-testing:BoFitUITests/CopyWorkoutTests \
  -skip-testing:BoFitUITests/ScreenshotTourTests \
  -skip-testing:BoFitUITests/ChineseInputTests/testComposedPinyinSearchAndMultilineNoteSurviveRelaunch
tests=$?

pinyin=0
if [ "${BOFIT_TEST_PINYIN:-0}" = "1" ]; then
  run pinyin -only-testing:BoFitUITests/ChineseInputTests/testComposedPinyinSearchAndMultilineNoteSurviveRelaunch
  pinyin=$?
  if [ "$pinyin" -eq 0 ] && ! grep -E -q 'Test [Cc]ase .*testComposedPinyinSearchAndMultilineNoteSurviveRelaunch.* passed' "$out/pinyin.log"; then
    echo "The requested native Pinyin test did not pass. Check the simulator keyboard configuration."
    pinyin=1
  fi
fi

find "$out" -type f \( -name "*.png" -o -name "*.jpg" -o -name "*.jpeg" \) | sed -E "s#^$out/##" | sort
if [ "$tour" -ne 0 ] || [ "$clipboard" -ne 0 ] || [ "$tests" -ne 0 ] || [ "$pinyin" -ne 0 ]; then
  echo "Interface tests failed (tour $tour, clipboard $clipboard, tests $tests, pinyin $pinyin)."
  exit 1
fi
