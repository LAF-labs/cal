#!/bin/zsh
# App Store App Preview recordings (docs/appstore/app-preview-plan.md).
#
#   tools/heavy.sh tools/appstore-shots/preview.sh [--locales "en-US ko …"|all] [--no-build]
#
# One headless iPhone 17 Pro Max simulator (6.9"), deleted after. Per store locale, UITests/AppPreviewFlow.swift
# plays the storyboard in that locale's language and region and asks for each beat to be recorded (`serve`
# below: one `simctl io recordVideo` per beat). Clips land in .build/preview-raw/<locale>/<n-beat>.mov with
# .t0/.t1 wall times. tools/appstore-shots/preview_edit.py then frames, joins and encodes the 886 × 1920 previews.
set -euo pipefail

ROOT=${0:A:h:h:h}
DD=$ROOT/.build/dd-release
RAW=$ROOT/.build/preview-raw
LOCALES=(en-US ko)
NOW=2027-03-12T09:41
BUILD=1
while (( $# )); do
  case $1 in
    --locales) LOCALES=(${=2}); shift 2 ;;
    --now) NOW=$2; shift 2 ;;
    --no-build) BUILD=0; shift ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done
LOCPY=$ROOT/tools/appstore-shots/locales.py
[[ $LOCALES == all ]] && LOCALES=($(python3 -I "$LOCPY" list))

# Event title typed in the editor, per app language: one the icon guesser recognises (IconGuesser: EN + KO
# keywords; other languages use a word it knows that reads naturally there).
typeset -A TITLE=(
  en-US "Dinner with Mina" en-GB "Dinner with Mina" ko "미나랑 저녁 약속"
  ja "Zoom ミーティング" zh-Hans "Zoom 会议" zh-Hant "Zoom 會議"
  es-MX "Yoga con Mina" es-ES "Yoga con Mina" fr "Yoga avec Mina" de "Yoga mit Mina"
  pt-BR "Yoga com Mina" it "Yoga con Mina"
)

if (( BUILD )); then
  echo "== build-for-testing"
  (cd "$ROOT" && xcodegen generate --quiet)
  xcodebuild build-for-testing -project "$ROOT/Cal.xcodeproj" -scheme Cal -configuration Debug \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$DD" -quiet
fi

RUNTIME=$(xcrun simctl list runtimes -j | python3 -I -c '
import json,sys
rs=[r for r in json.load(sys.stdin)["runtimes"] if r["platform"]=="iOS" and r["isAvailable"]
    and "iPhone 17 Pro Max" in {d["name"] for d in r.get("supportedDeviceTypes",[])}]
print(sorted(rs,key=lambda r:[int(x) for x in r["version"].split(".")])[-1]["identifier"])')

UDID=""; REC=0
cleanup() {
  (( REC )) && kill $REC 2>/dev/null; REC=0
  pkill -INT -f "simctl io $UDID recordVideo" 2>/dev/null || true
  if [[ -n $UDID ]]; then xcrun simctl shutdown "$UDID" 2>/dev/null || true; xcrun simctl delete "$UDID" 2>/dev/null || true; UDID=""; fi
}
trap cleanup EXIT INT TERM

UDID=$(xcrun simctl create "Cal Preview" "iPhone 17 Pro Max" "$RUNTIME")
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b >/dev/null
# No QuickPath ("slide to type") intro over the keyboard on this fresh simulator.
xcrun simctl spawn "$UDID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
xcrun simctl spawn "$UDID" defaults write com.apple.Preferences DidShowContinuousPathIntroduction -bool true
xcrun simctl status_bar "$UDID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --operatorName "" --batteryState charged --batteryLevel 100

now() { python3 -I -c 'import time; print(f"{time.time():.3f}")'; }

# Clip server: the UI test drops req-<clip>.start / .stop files in $dir; this starts / stops one recordVideo per
# clip and answers with ack-<clip>.start / .stop. t0/t1 files hold the wall times, so preview_edit.py can hold
# the last frame to the clip's real length (recordVideo writes a frame only when the screen changes).
serve() {
  local dir=$1 req name
  while true; do
    for req in $dir/req-*.start(N); do
      name=${${req:t}#req-}; name=${name%.start}
      xcrun simctl io "$UDID" recordVideo --codec h264 --force "$dir/$name.mov" 2>"$dir/$name.log" &
      echo $! >"$dir/$name.pid"
      for _ in {1..200}; do grep -q "Recording started" "$dir/$name.log" 2>/dev/null && break; sleep 0.025; done
      sleep 0.25
      now >"$dir/$name.t0"; rm -f "$req"; touch "$dir/ack-$name.start"
    done
    for req in $dir/req-*.stop(N); do
      name=${${req:t}#req-}; name=${name%.stop}
      now >"$dir/$name.t1"
      kill -INT $(<"$dir/$name.pid") 2>/dev/null
      while kill -0 $(<"$dir/$name.pid") 2>/dev/null; do sleep 0.05; done
      rm -f "$req" "$dir/$name.pid"; touch "$dir/ack-$name.stop"
    done
    sleep 0.03
  done
}

failed=0
for loc in $LOCALES; do
  eval "$(python3 -I "$LOCPY" env "$loc")"
  dir=$RAW/$loc; rm -rf "$dir"; mkdir -p "$dir"
  echo "== $loc ($APPLE_LANG, $APPLE_LOCALE)"
  serve "$dir" &
  REC=$!
  log=$ROOT/.build/preview-$loc.log
  rm -rf "$ROOT/.build/preview-$loc.xcresult"   # left by an interrupted run, xcodebuild refuses to overwrite it
  if ! TEST_RUNNER_SHOT_DIR=$dir TEST_RUNNER_SHOT_APPLE_LANG=$APPLE_LANG TEST_RUNNER_SHOT_APPLE_LOCALE=$APPLE_LOCALE \
      TEST_RUNNER_SHOT_LABELS=$LABELS TEST_RUNNER_SHOT_NOW=$NOW TEST_RUNNER_PREVIEW_TITLE=${TITLE[$loc]} \
      xcodebuild test-without-building -project "$ROOT/Cal.xcodeproj" -scheme Cal -configuration Debug \
      -destination "id=$UDID" -derivedDataPath "$DD" -only-testing:CalUITests/AppPreviewFlow \
      -resultBundlePath "$ROOT/.build/preview-$loc.xcresult" >"$log" 2>&1; then
    echo "   test failed — see $log"; failed=1
  fi
  kill $REC 2>/dev/null; wait $REC 2>/dev/null || true; REC=0
  for p in $dir/*.pid(N); do kill -INT $(<$p) 2>/dev/null; done
  rm -rf "$ROOT/.build/preview-$loc.xcresult" $dir/req-*(N) $dir/ack-*(N)
  n=$(ls $dir/*.t1(N) | wc -l | tr -d ' ')
  echo "   $n/6 clips"
  (( n == 6 )) || failed=1
done
exit $failed
