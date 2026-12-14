#!/bin/zsh
# tools/sizes/sweep.sh "<device type name>" <out_root> <combo>…
#   combo = lang-appearance[-extra], e.g. ko-dark  en-light  ko-dark-ax3  ko-dark-xxxl  en-dark-h24
# Creates ONE simulator "Cal Sizes" of that type (iOS 26.5), installs the Debug app built at
# .build/dd-sizes, runs run.sh per combo into <out_root>/<combo>/, then shuts down and deletes it.
set -u
HERE=${0:A:h}
ROOT=$HERE/../..
TYPE=$1 OUTR=$2; shift 2
APP=$ROOT/.build/dd-sizes/Build/Products/Debug-iphonesimulator/Cal.app
RT=com.apple.CoreSimulator.SimRuntime.iOS-26-5
UDID=$(xcrun simctl create "Cal Sizes" "$TYPE" $RT) || exit 1
export UDID
trap 'xcrun simctl shutdown $UDID >/dev/null 2>&1; xcrun simctl delete $UDID >/dev/null 2>&1' EXIT INT TERM
xcrun simctl boot $UDID && xcrun simctl bootstatus $UDID -b >/dev/null
xcrun simctl status_bar $UDID override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
xcrun simctl install $UDID "$APP"
for c in "$@"; do
  parts=(${(s:-:)c})
  extra=()
  case ${parts[3]:-} in
    ax3)  extra=(-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXL) ;;
    xxxl) extra=(-UIPreferredContentSizeCategoryName UICTContentSizeCategoryXXXL) ;;
    h24)  extra=(-AppleLocale $([[ ${parts[1]} == ko ]] && echo ko_KR || echo en_US)@hours=h23) ;;
  esac
  echo "== $TYPE $c"
  $HERE/run.sh $OUTR/$c ${parts[1]} ${parts[2]} $extra
done
