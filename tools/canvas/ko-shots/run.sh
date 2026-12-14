#!/bin/zsh
# tools/canvas/ko-shots/run.sh <dark|light> <out_dir> [testName]
# Drives the INSTALLED Cal app (com.laflabs.cal, Debug, -useSampleData) on the simulator in $UDID and writes
# the 26 canvas captures to <out_dir>. See tools/canvas/README.md "2026-12-14 recapture".
set -u
HERE=${0:A:h}
: ${UDID:?set UDID to the simulator}
DD=${DD:-$HERE/../../../.build/dd-ko-shots}
cd $HERE && xcodegen generate -q
xcodebuild build-for-testing -project CanvasShots.xcodeproj -scheme Shots -destination "id=$UDID" -derivedDataPath $DD -quiet 2>&1 | grep error
TEST_RUNNER_SHOT_DIR=$2 TEST_RUNNER_SHOT_APPEARANCE=$1 TEST_RUNNER_SHOT_DUMP=${DUMP:-} \
  xcodebuild test-without-building -project CanvasShots.xcodeproj -scheme Shots -destination "id=$UDID" \
  -derivedDataPath $DD -only-testing:Shots/Screens${3:+/$3} 2>&1 | grep -E "error:|Test Case.*(passed|failed)"
