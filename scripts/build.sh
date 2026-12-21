#!/usr/bin/env bash
# Builds the iPhone/iPad app and the watch app for the simulator.
set -uo pipefail
source "$(dirname "$0")/env.sh"
cd "$ROOT" && xcodegen generate --quiet || exit 1
S=0
for pair in "MeltemiOBD|generic/platform=iOS Simulator" "MeltemiOBDWatch|generic/platform=watchOS Simulator"; do
  scheme="${pair%%|*}"; dest="${pair#*|}"; LOG="$BUILD/logs/build-$scheme.log"
  xcodebuild build "${XC_PATHS[@]}" -scheme "$scheme" -destination "$dest" CODE_SIGNING_ALLOWED=NO > "$LOG" 2>&1 || S=1
  echo "== $scheme"; grep -E "(error|warning): |\*\* BUILD" "$LOG" | sort -u | cut -c1-400 | head -60
done
exit $S
