#!/bin/zsh
# tools/sizes/run.sh <out_dir> <ko|en> <dark|light> [extra launch args…]
# Runs Tests/Sizes.swift (all 26 states + editor/onboarding with keyboard) against the INSTALLED
# Debug Cal app on the simulator in $UDID. See tools/sizes/README.md.
set -u
HERE=${0:A:h}
: ${UDID:?set UDID to the simulator}
OUT=$1 LANG_=$2 APP_=$3; shift 3
DD=${DD:-$HERE/../../.build/dd-sizes-shots}
cd $HERE
[[ -d SizeShots.xcodeproj ]] || xcodegen generate -q
if [[ ! -d $DD/Build/Products ]] || [[ -n ${REBUILD:-} ]]; then
  xcodebuild build-for-testing -project SizeShots.xcodeproj -scheme Shots -destination "id=$UDID" -derivedDataPath $DD -quiet 2>&1 | grep error
fi
mkdir -p $OUT
# TESTS: one test or several, comma-separated (e.g. TESTS=test1Tabs,test3Sheet); none = all.
only=(-only-testing:Shots/Sizes)
[[ -n ${TESTS:-} ]] && only=(${(s:,:)TESTS})
[[ -n ${TESTS:-} ]] && only=(${only/#/-only-testing:Shots/Sizes/})
TEST_RUNNER_SIZE_DIR=$OUT TEST_RUNNER_SIZE_LANG=$LANG_ TEST_RUNNER_SIZE_APPEARANCE=$APP_ TEST_RUNNER_SIZE_ARGS="$*" \
TEST_RUNNER_SIZE_ONLY=${ONLY:-} \
  xcodebuild test-without-building -project SizeShots.xcodeproj -scheme Shots -destination "id=$UDID" \
  -derivedDataPath $DD $only 2>&1 | grep -E "error:|Test Case.*(passed|failed)|Executed"
