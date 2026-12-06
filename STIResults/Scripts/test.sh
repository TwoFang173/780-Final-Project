#!/bin/sh
# Run the actual iOS targets, including PDFKit/Vision integration and UI navigation.
# A supplied destination makes the selected simulator explicit instead of depending
# on whichever device happens to be the local Xcode default.
set -eu

if [ "$(uname -s)" != "Darwin" ] || ! command -v xcodebuild >/dev/null 2>&1; then
    printf '%s\n' "Native iOS tests require macOS with Xcode and an installed iOS Simulator runtime." >&2
    exit 2
fi

project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
if [ "$#" -eq 0 ]; then
    printf '%s\n' "Usage: sh Scripts/test.sh 'platform=iOS Simulator,id=<SIMULATOR-UDID>' [xcodebuild options]" >&2
    xcodebuild -showdestinations -project "$project_dir/STIResults.xcodeproj" -scheme STIResults
    exit 2
fi

destination=$1
shift
# A unique result bundle preserves each run's diagnostics without overwriting or
# recursively deleting anything. Build output stays within this project directory.
run_id=$(date -u +%Y%m%dT%H%M%SZ)-$$
mkdir -p "$project_dir/TestResults"
exec xcodebuild test \
    -project "$project_dir/STIResults.xcodeproj" \
    -scheme STIResults \
    -configuration Debug \
    -destination "$destination" \
    -derivedDataPath "$project_dir/.build/DerivedData" \
    -resultBundlePath "$project_dir/TestResults/$run_id.xcresult" \
    -enableCodeCoverage YES \
    -test-timeouts-enabled YES \
    -maximum-test-execution-time-allowance 180 \
    "$@"
