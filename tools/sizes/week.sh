#!/bin/zsh
# tools/sizes/week.sh <out_root> <app_derived_data> [combo…]
# Week-strip shots (Tests/WeekShots.swift) + a screen recording of the run, on iPhone SE (3rd gen)
# and iPhone 17 Pro Max, one simulator at a time ("Cal Week", deleted after). Run through tools/heavy.sh.
#   <app_derived_data>: where the Debug Cal.app was built (…/Build/Products/Debug-iphonesimulator/Cal.app).
#   combo: dark (default) | light | ax3 (dark, Accessibility XL text) → <out_root>/<device>-<combo>/
set -u
HERE=${0:A:h}
OUTR=${1:A} APPDD=${2:A}; shift 2
combos=(${@:-dark})
APP=$APPDD/Build/Products/Debug-iphonesimulator/Cal.app
DD=$HERE/../../.build/dd-sizes-shots
RT=com.apple.CoreSimulator.SimRuntime.iOS-26-5
cd $HERE
[[ -d SizeShots.xcodeproj && -z ${REGEN:-} ]] || xcodegen generate -q
for TYPE in "iPhone SE (3rd generation)" "iPhone 17 Pro Max"; do
  UDID=$(xcrun simctl create "Cal Week" "$TYPE" $RT) || exit 1
  trap "xcrun simctl shutdown $UDID >/dev/null 2>&1; xcrun simctl delete $UDID >/dev/null 2>&1" EXIT INT TERM
  xcrun simctl boot $UDID && xcrun simctl bootstatus $UDID -b >/dev/null
  xcrun simctl status_bar $UDID override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
  xcrun simctl install $UDID "$APP"
  xcodebuild build-for-testing -project SizeShots.xcodeproj -scheme Shots -destination "id=$UDID" -derivedDataPath $DD -quiet 2>&1 | grep error
  short=${${TYPE// /}//[()]/}
  for c in $combos; do
    out=$OUTR/$short-$c; mkdir -p $out
    args="" appearance=dark
    case $c in
      light) appearance=light ;;
      ax3) args="-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXL" ;;
    esac
    echo "== $TYPE $c"
    xcrun simctl io $UDID recordVideo --codec h264 --force $out/run.mp4 >/dev/null 2>&1 &
    rec=$!
    sleep 1
    TEST_RUNNER_SIZE_DIR=$out TEST_RUNNER_SIZE_APPEARANCE=$appearance TEST_RUNNER_SIZE_ARGS="$args" \
      xcodebuild test-without-building -project SizeShots.xcodeproj -scheme Shots -destination "id=$UDID" \
      -derivedDataPath $DD -only-testing:Shots/WeekShots 2>&1 | grep -E "error:|Test Case.*(passed|failed)|Executed"
    kill -INT $rec; wait $rec 2>/dev/null
  done
  xcrun simctl shutdown $UDID >/dev/null 2>&1; xcrun simctl delete $UDID >/dev/null 2>&1
  trap - EXIT INT TERM
done
