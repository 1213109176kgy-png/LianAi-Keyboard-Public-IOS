#!/bin/bash
# Archive and export locally. Does not upload or submit to App Review.
set -euo pipefail
project_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_root"
store_config="$project_root/config/StoreSigning.xcconfig"
export_options="$project_root/config/ExportOptions-AppStore.plist"
for required_file in "$store_config" "$export_options"; do
  if [[ ! -f "$required_file" ]]; then
    echo "Missing local distribution configuration: $required_file" >&2
    exit 1
  fi
done
if ! security find-identity -v -p codesigning | /usr/bin/grep -Eq '"(Apple Distribution:|iPhone Distribution:)'; then
  echo 'No usable distribution signing identity. Install the distribution certificate with its private key first.' >&2
  exit 1
fi
output_root="${1:-$project_root/.build-artifacts/AppStore-$(date +%Y%m%d-%H%M%S)}"
if [[ -e "$output_root" ]]; then
  echo "Output directory already exists; choose a new path: $output_root" >&2
  exit 1
fi
mkdir -p "$output_root"
output_root="$(cd "$output_root" && pwd)"
xcodebuild -project LianAiKeyboard.xcodeproj -scheme LianAiKeyboard \
  -configuration Release -destination 'generic/platform=iOS' \
  -xcconfig "$store_config" -archivePath "$output_root/LianAiKeyboard.xcarchive" \
  -derivedDataPath "$output_root/DerivedData" archive 2>&1 | tee "$output_root/archive.log"
xcodebuild -exportArchive -archivePath "$output_root/LianAiKeyboard.xcarchive" \
  -exportOptionsPlist "$export_options" -exportPath "$output_root/export" \
  2>&1 | tee "$output_root/export.log"
shopt -s nullglob
packages=("$output_root/export/"*.ipa)
if [[ ${#packages[@]} -ne 1 ]]; then
  echo 'Expected exactly one exported IPA.' >&2
  exit 1
fi
python3 scripts/verify_ios_package.py "${packages[0]}"
printf 'App Store package exported locally: %s\n' "${packages[0]}"
