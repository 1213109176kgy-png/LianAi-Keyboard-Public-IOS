#!/bin/bash
# Run only simulator tests, using a disposable simulator created by this script.
set -euo pipefail

readonly PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly SUITE="${1:?Usage: bash scripts/test_input_experience.sh host|typing|setup|pages|knowledge|ai}"
case "$SUITE" in host|typing|setup|pages|knowledge|ai) ;; *) printf 'Unknown suite: %s\n' "$SUITE" >&2; exit 2 ;; esac
if [[ "$(uname -s)" != Darwin ]] || ! command -v xcodebuild >/dev/null || ! command -v xcrun >/dev/null; then
  printf 'These tests require a Mac with Xcode and an available iPhone Simulator runtime.\n' >&2
  exit 2
fi
cd "$PROJECT_ROOT"
readonly OUTPUT="${IOS_TEST_OUTPUT_DIR:-${RUNNER_TEMP:-$PROJECT_ROOT/.build-artifacts}/ios-input-$SUITE}"
mkdir -p "$OUTPUT"
readonly DERIVED_DATA="$OUTPUT/DerivedData"
simulator_id=""
cleanup() {
  local status=$?
  trap - EXIT
  if [[ -n "$simulator_id" ]]; then
    xcrun simctl io "$simulator_id" screenshot "$OUTPUT/final-screen.png" >/dev/null 2>&1 || true
    if [[ -n "$created_simulator" ]]; then
      xcrun simctl shutdown "$created_simulator" >/dev/null 2>&1 || true
      xcrun simctl delete "$created_simulator" >/dev/null 2>&1 || true
    fi
  fi
  exit "$status"
}
created_simulator=""
trap cleanup EXIT

xcodebuild -version | tee "$OUTPUT/xcode-version.txt"
git rev-parse HEAD > "$OUTPUT/source-commit.txt"
git diff --stat > "$OUTPUT/source-diff.txt"
xcrun simctl list devices available --json > "$OUTPUT/available-devices.json"
xcrun simctl list devicetypes --json > "$OUTPUT/device-types.json"
xcrun simctl list runtimes --json > "$OUTPUT/runtimes.json"
selection="$(python3 - "$OUTPUT" <<'PY'
import json, os, pathlib, re, sys
output = pathlib.Path(sys.argv[1])
devices = json.loads((output / 'available-devices.json').read_text())['devices']
types = json.loads((output / 'device-types.json').read_text())['devicetypes']
by_name = {item['name']: item['identifier'] for item in types}
requested = os.environ.get('IOS_TEST_DEVICE_NAME')
def runtime_version(identifier):
    return tuple(int(part) for part in re.findall(r'\d+', identifier))
for runtime in sorted(devices, key=runtime_version, reverse=True):
    if '.iOS-' not in runtime:
        continue
    iphones = [d for d in devices[runtime] if d['name'].startswith('iPhone') and d.get('isAvailable', True)]
    if requested:
        iphones = [d for d in iphones if d['name'] == requested]
    else:
        iphones.sort(key=lambda d: (d['name'] != 'iPhone 17 Pro', d['name']))
    if not iphones:
        continue
    device = iphones[0]
    device_type = device.get('deviceTypeIdentifier') or by_name.get(device['name'])
    if not device_type:
        continue
    selection = {'suite': sys.argv[1].rsplit('-', 1)[-1], 'device': device['name'],
                 'device_type': device_type, 'runtime': runtime}
    (output / 'environment.json').write_text(json.dumps(selection, indent=2) + '\n')
    print(device_type + '\t' + runtime + '\t' + device['udid'])
    break
else:
    raise SystemExit('No available iPhone Simulator matches IOS_TEST_DEVICE_NAME on an installed iOS runtime')
PY
)"
IFS=$'\t' read -r device_type runtime_id runner_device <<< "$selection"
# Each GitHub-hosted job already gets a fresh VM. On a developer's Mac only
# operate on a simulator created here, never an existing user's device.
if [[ "${RUNNER_ENVIRONMENT:-}" == github-hosted ]]; then
  simulator_id="$runner_device"
else
  created_simulator="$(xcrun simctl create "LianAi-input-$SUITE-$$" "$device_type" "$runtime_id")"
  simulator_id="$created_simulator"
fi
if [[ ! "$simulator_id" =~ ^[0-9A-Fa-f-]{36}$ ]]; then
  printf 'simctl did not return a valid UUID; refusing to operate on a simulator.\n' >&2
  simulator_id=""
  exit 2
fi
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool NO
cat "$OUTPUT/environment.json"
# Wait for the system UI and its launch services before XCTest starts the app.
# A cold boot during XCUIApplication.launch() can consume its entire timeout.
xcrun simctl bootstatus "$simulator_id" -b | tee "$OUTPUT/simulator-boot.log"
printf 'suite\tstatus\n' > "$OUTPUT/status.tsv"

run_tests() {
  local name=$1
  shift
  local status=0
  if xcodebuild -project LianAiKeyboard.xcodeproj -scheme LianAiKeyboard \
    -configuration Debug -destination "platform=iOS Simulator,id=$simulator_id" \
    -derivedDataPath "$DERIVED_DATA" -parallel-testing-enabled NO \
    -test-timeouts-enabled YES -maximum-test-execution-time-allowance 480 \
    -resultBundlePath "$OUTPUT/$name.xcresult" \
    "$@" CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO \
    test 2>&1 | tee "$OUTPUT/$name.log"; then
    status=0
  else
    status=$?
  fi
  printf '%s\t%s\n' "$name" "$status" >> "$OUTPUT/status.tsv"
  if [[ -d "$OUTPUT/$name.xcresult" ]]; then
    xcrun xcresulttool get test-results summary --path "$OUTPUT/$name.xcresult" \
      > "$OUTPUT/$name-summary.json" || true
  fi
  return "$status"
}

failed=0
case "$SUITE" in
  pages|knowledge|ai)
    run_tests enable-extension -only-testing:LianAiKeyboardUITests/KeyboardExtensionTests || failed=1
    case "$SUITE" in
      pages) run_tests pages -only-testing:LianAiKeyboardUITests/AppFlowTests || failed=1 ;;
      knowledge)
        run_tests knowledge -only-testing:LianAiKeyboardUITests/KnowledgeFlowTests || failed=1 ;;
      ai)
        if [[ "${RUNNER_ENVIRONMENT:-}" == github-hosted || "$created_simulator" == "$simulator_id" ]]; then
          xcrun simctl launch "$simulator_id" com.apple.Preferences
          sleep 3
          xcrun simctl io "$simulator_id" screenshot "$OUTPUT/Screenshot.png"
          xcrun simctl addmedia "$simulator_id" "$OUTPUT/Screenshot.png"
        fi
        run_tests ai -only-testing:LianAiKeyboardUITests/KeyboardAIFlowTests/testColdLaunchPolishBeforeAnyReply -only-testing:LianAiKeyboardUITests/KeyboardAIFlowTests/testFullAccessNoModelAndOpenAppFallbackDoNotCrash || failed=1 ;;
    esac
    ;;
  host)
    run_tests host -only-testing:LianAiKeyboardTests || failed=1
    ;;
  setup)
    run_tests setup -only-testing:LianAiKeyboardUITests/KeyboardSetupFlowTests || failed=1
    ;;
  typing)
    # This uses Settings independently of the app's setup guide. If a later
    # extension regression fails, still run the typing suite and retain both results.
    run_tests enable-extension -only-testing:LianAiKeyboardUITests/KeyboardExtensionTests || failed=1
    run_tests typing -only-testing:LianAiKeyboardUITests/KeyboardTypingUITests/testCustomStyleIsolationAndCancel || failed=1
    ;;
esac
cat "$OUTPUT/status.tsv"
exit "$failed"
