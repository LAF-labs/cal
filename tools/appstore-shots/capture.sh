#!/bin/zsh
# App Store screenshots for Cal.
#
#   tools/appstore-shots/capture.sh [--sizes "6.9 6.3 6.5 duo"] [--locales "en-US ko de …"|all] [--now 2027-03-12T09:41] [--no-build]
#   (--langs "en ko" is the old spelling: en = en-US)
#
# For each size: creates ONE headless simulator, overrides the status bar (9:41, full bars,
# charged), runs UITests/AppStoreShots.swift per store locale
# (in that locale's app language and region: tools/appstore-shots/locales.py), checks the PNG sizes, then shuts the
# simulator down and deletes it. Output: docs/appstore/screenshots/<locale>/<size>/NN-name.png
#   01-today 02-calendar 03-tasks 04-editor-time 05-icons (dark)  06-today-light (light)
# The app runs on in-memory sample data (-useSampleData) with its clock pinned by -screenshotNow.
set -euo pipefail

ROOT=${0:A:h:h:h}
DD=$ROOT/.build/dd-release
OUT=$ROOT/docs/appstore/screenshots
SIZES=(6.9 6.5)
LOCALES=(en-US ko)
NOW=2027-03-12T09:41      # a Friday: matches the sample week's shape (SampleData anchors on "Fri 23 Jan")
BUILD=1

while (( $# )); do
  case $1 in
    --sizes) SIZES=(${=2}); shift 2 ;;
    --locales) LOCALES=(${=2}); shift 2 ;;
    --langs) LOCALES=(${${=2}/#%en/en-US}); shift 2 ;;
    --now)   NOW=$2; shift 2 ;;
    --no-build) BUILD=0; shift ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done

typeset -A DEVICE=( 6.9 "iPhone 17 Pro Max" 6.3 "iPhone 17 Pro" 6.5 "iPhone 14 Plus" duo "iPhone Duo" )
typeset -A PIXELS=( 6.9 "1320x2868" 6.3 "1206x2622" 6.5 "1284x2778" duo "1398x2034" )   # duo: the outer display (a new Duo simulator boots closed; inner = 2007x2853)
LOCPY=$ROOT/tools/appstore-shots/locales.py
[[ $LOCALES == all ]] && LOCALES=($(python3 -I "$LOCPY" list))
for loc in $LOCALES; do python3 -I "$LOCPY" env "$loc" >/dev/null; done   # fail early on an unknown locale

# Runtime: the one tools/perf/launch-baseline.txt names (e.g. "iOS 26.5") if installed, else the newest that can
# host both shot devices (a device-only runtime such as iOS-27-2-iPhone19-4 can't).
NEED=(); for z in $SIZES; do NEED+=("${DEVICE[$z]:?unknown size $z}"); done
BASE_OS=$(sed -n 's/^runtime[=: ]*iOS //p' "$ROOT/tools/perf/launch-baseline.txt" 2>/dev/null | head -1)
RUNTIME=$(xcrun simctl list runtimes -j | python3 -I -c '
import json,sys
base=sys.argv[1]
need=set(sys.argv[2:])
rs=[r for r in json.load(sys.stdin)["runtimes"] if r["platform"]=="iOS" and r["isAvailable"]
    and need <= {d["name"] for d in r.get("supportedDeviceTypes",[])}]
same=[r for r in rs if r["version"]==base]
print(sorted(same or rs,key=lambda r:[int(x) for x in r["version"].split(".")])[-1]["identifier"])' "${BASE_OS:-26.5}" "${NEED[@]}")

if (( BUILD )); then
  echo "== build-for-testing"
  xcodebuild build-for-testing -project "$ROOT/Cal.xcodeproj" -scheme Cal -configuration Debug \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$DD" -quiet
fi

UDID=""
cleanup() {
  if [[ -n $UDID ]]; then
    xcrun simctl shutdown "$UDID" 2>/dev/null || true
    xcrun simctl delete "$UDID" 2>/dev/null || true
    UDID=""
  fi
}
trap cleanup EXIT INT TERM

failed=0
for size in $SIZES; do
  device=${DEVICE[$size]:?unknown size $size}
  echo "== $size\" ($device, ${PIXELS[$size]})"
  UDID=$(xcrun simctl create "Cal Shots $size" "$device" "$RUNTIME")
  xcrun simctl boot "$UDID"
  xcrun simctl bootstatus "$UDID" -b >/dev/null
  xcrun simctl status_bar "$UDID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --operatorName "" --batteryState charged --batteryLevel 100

  for loc in $LOCALES; do
    eval "$(python3 -I "$LOCPY" env "$loc")"   # APPLE_LANG, APPLE_LOCALE, LABELS
    dir=$OUT/$loc/${size}in
    rm -rf "$dir"; mkdir -p "$dir"
    echo "   -> $loc ($APPLE_LANG, $APPLE_LOCALE): $dir"
    log=$ROOT/.build/shots-$loc-$size.log
    if ! TEST_RUNNER_SHOT_DIR=$dir TEST_RUNNER_SHOT_APPLE_LANG=$APPLE_LANG TEST_RUNNER_SHOT_APPLE_LOCALE=$APPLE_LOCALE \
        TEST_RUNNER_SHOT_LABELS=$LABELS TEST_RUNNER_SHOT_NOW=$NOW \
        xcodebuild test-without-building -project "$ROOT/Cal.xcodeproj" -scheme Cal -configuration Debug \
        -destination "id=$UDID" -derivedDataPath "$DD" -only-testing:CalUITests/AppStoreShots \
        -resultBundlePath "$ROOT/.build/shots-$loc-$size.xcresult" >"$log" 2>&1; then
      echo "      test failed — see $log"; failed=1
    fi
    rm -rf "$ROOT/.build/shots-$loc-$size.xcresult"
    for png in $dir/*.png(N); do
      wh=$(sips -g pixelWidth -g pixelHeight "$png" | awk '/pixelWidth/{w=$2}/pixelHeight/{h=$2}END{print w"x"h}')
      if [[ $wh != ${PIXELS[$size]} ]]; then echo "      WRONG SIZE $wh: $png"; failed=1; fi
    done
    count=$(ls $dir/*.png(N) | wc -l | tr -d ' ')
    echo "      $count/6 shots"
    (( count == 6 )) || failed=1
  done
  cleanup
done
exit $failed
