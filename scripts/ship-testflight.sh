#!/usr/bin/env bash
# Archives, signs and uploads to TestFlight. It never submits anything to App Review.
#   BUMP=1 bash scripts/ship-testflight.sh      raises the build number first (every later upload needs it)
#   ARCHIVE_ONLY=1 bash scripts/ship-testflight.sh
# With ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH set it signs in with that App Store Connect key, otherwise with the Apple ID in Xcode.
set -euo pipefail
source "$(dirname "$0")/env.sh"
unset CFFIXED_USER_HOME                         # signing needs the certificates and the Xcode account of the real home folder
XC_PATHS[3]="$BUILD/DerivedData-archive"
cd "$ROOT"
grep -qE "DEVELOPMENT_TEAM = [A-Z0-9]{10}" Config/Local.xcconfig 2>/dev/null || { echo "Put DEVELOPMENT_TEAM = <team> in Config/Local.xcconfig"; exit 1; }
AUTH=(-allowProvisioningUpdates)
if [ -n "${ASC_KEY_ID:-}" ]; then
  AUTH+=(-authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID" -authenticationKeyPath "$ASC_KEY_PATH")
fi
N=$(sed -nE 's/^CURRENT_PROJECT_VERSION = ([0-9]+)/\1/p' Config/App.xcconfig)
if [ "${BUMP:-0}" = 1 ]; then N=$((N + 1)); sed -i '' "s/^CURRENT_PROJECT_VERSION = .*/CURRENT_PROJECT_VERSION = $N/" Config/App.xcconfig; fi
echo "Version $(sed -nE 's/^MARKETING_VERSION = (.*)/\1/p' Config/App.xcconfig) build $N"; xcodegen generate --quiet
A="$BUILD/MeltemiOBD.xcarchive"; rm -rf "$A"
xcodebuild archive "${XC_PATHS[@]}" -scheme MeltemiOBD -configuration Release -destination "generic/platform=iOS" -archivePath "$A" "${AUTH[@]}" \
  > "$BUILD/logs/archive.log" 2>&1 || { grep -E "error:" "$BUILD/logs/archive.log" | sort -u; exit 1; }
echo "Archived: $A"; grep -E " warning: " "$BUILD/logs/archive.log" | grep -v appintentsmetadataprocessor | sort -u | head || true
[ "${ARCHIVE_ONLY:-0}" = 1 ] && exit 0
xcodebuild -exportArchive -archivePath "$A" -exportOptionsPlist ExportOptions.plist -exportPath "$BUILD/export" "${AUTH[@]}" 2>&1 \
  | tee "$BUILD/logs/export.log" | grep -E "error|EXPORT|Upload|Progress"
