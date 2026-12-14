#!/bin/zsh
# Cal CI, one command, local:  tools/ci.sh [--skip-ui] [--skip-perf] [--keep-logs]
#
#   0. tool tests          tools/ci/test_gates.py (this script's own gates and options)
#   1. xcodegen            project from project.yml
#   2. debug build         app + unit + UI tests (build-for-testing, Debug, simulator)
#   3. release archive     Release, device, CODE_SIGNING_ALLOWED=NO (what App Store Connect gets).
#                          Fails on compiler warnings (listed).
#   4. unit tests          every CalKit package test target; every bundle must run tests
#   5. app tests           CalAppTests (App/ logic), hosted in the Debug app
#   6. UI smoke            CalUITests › Smoke{English,Korean}{Dark,Light}; the exact test count must run
#   7. launch perf         Release simulator build; medians of the first frame and of the first frame
#                          with content, cold and warm, vs tools/perf/launch-baseline.txt (+30 %);
#                          release-args: the Release build ignores -useSampleData and friends
#
# --keep-logs moves the previous run's logs to .build/ci-<stamp>/ instead of deleting them.
# Uses ONE headless simulator it creates ("Cal CI") and deletes at the end, whatever happens; Ctrl-C
# stops the run (exit 130). Logs: .build/ci/<step>.log. Exit code 0 only if every step passed.
# CI_FAKE=1 replaces every step with a short sleep (no simulator, no Xcode): tools/ci/test_gates.py.
set -uo pipefail

ROOT=${0:A:h:h}
cd "$ROOT"
DD=$ROOT/.build/dd-ci
LOGS=${CI_LOGS:-$ROOT/.build/ci}
FAKE=${CI_FAKE:-0}
SKIP_UI=0 SKIP_PERF=0 KEEP_LOGS=0
for a in "$@"; do
  case $a in
    --skip-ui) SKIP_UI=1 ;;
    --skip-perf) SKIP_PERF=1 ;;
    --keep-logs) KEEP_LOGS=1 ;;
    *) echo "unknown option $a" >&2; exit 2 ;;
  esac
done
if (( KEEP_LOGS )) && [[ -d $LOGS && -n $(ls -A "$LOGS") ]]; then mv "$LOGS" "$LOGS-$(date +%Y%m%d-%H%M%S)"
else rm -rf "$LOGS"; fi
mkdir -p "$LOGS"

typeset -a NAMES RESULTS
record() { NAMES+=("$1"); RESULTS+=("$2"); printf "  %-16s %-4s %5ss  %s\n" "$1" "$2" "$3" "${4:-}"; }

# run <name> <log> <command…>: runs the command into the log; sets RC and DUR.
run() {
  local name=$1 log=$2; shift 2
  local t0=$SECONDS
  if (( FAKE )); then
    if [[ $name == ${CI_FAKE_FAIL:-} ]]; then false; else sleep 1; fi >"$LOGS/$log" 2>&1
  else
    "$@" >"$LOGS/$log" 2>&1
  fi
  RC=$?; DUR=$((SECONDS - t0))
}
# step <name> <log> <command…>: run + record. Returns the command's status.
step() {
  local name=$1 log=$2
  run "$@"
  if (( RC == 0 )); then record "$name" PASS $DUR; else record "$name" FAIL $DUR "→ ${LOGS#$ROOT/}/$log"; fi
  return $RC
}
# gate <name> <gates.py args…>: a pass/fail check on a step's output, recorded as its own line.
gate() {
  local name=$1; shift
  (( FAKE )) && { record "$name" PASS 0; return 0; }
  local out rc
  out=$(python3 -I tools/ci/gates.py "$@" 2>&1); rc=$?
  record "$name" $([[ $rc == 0 ]] && echo PASS || echo FAIL) 0 "$(print -r -- "$out" | head -1)"
  print -r -- "$out" | tail -n +2 | sed 's/^/    /'
  return $rc
}
skip() { record "$1" FAIL 0 "skipped: $2"; }

UDID=""
cleanup() {
  if [[ -n $UDID ]]; then
    xcrun simctl shutdown "$UDID" >/dev/null 2>&1
    xcrun simctl delete "$UDID" >/dev/null 2>&1
    UDID=""
  fi
}
trap cleanup EXIT
trap 'cleanup; echo; echo "CI: interrupted"; exit 130' INT
trap 'cleanup; exit 143' TERM

if (( FAKE )); then
  echo "Cal CI — fake run"
else
  # The runtime the launch baseline was measured on ("iOS 26.5" in its header) when installed, so the
  # perf gate compares like with like; else the newest. Device-only runtimes (no iPhone 17 Pro) are skipped.
  BASE_OS=$(grep -oE 'iOS [0-9.]+' tools/perf/launch-baseline.txt | head -1 | cut -d' ' -f2)
  RUNTIME=$(xcrun simctl list runtimes -j | python3 -I -c '
import json,sys
base=sys.argv[1]
rs=[r for r in json.load(sys.stdin)["runtimes"] if r["platform"]=="iOS" and r["isAvailable"]
    and any(d["name"]=="iPhone 17 Pro" for d in r.get("supportedDeviceTypes",[]))]
same=[r for r in rs if r["version"]==base]
print(sorted(same or rs,key=lambda r:[int(x) for x in r["version"].split(".")])[-1]["identifier"])' "$BASE_OS")
  echo "Cal CI — $(date '+%Y-%m-%d %H:%M') — runtime ${RUNTIME##*.}"
  UDID=$(xcrun simctl create "Cal CI" "iPhone 17 Pro" "$RUNTIME") || { echo "could not create a simulator"; exit 1; }
  xcrun simctl boot "$UDID" && xcrun simctl bootstatus "$UDID" -b >/dev/null
fi

XB=(xcodebuild -project Cal.xcodeproj -scheme Cal -derivedDataPath "$DD")
ARCHIVE=$LOGS/Cal.xcarchive

# 0–3: tool tests, project, builds
step tool-tests tool-tests.log python3 -I tools/ci/test_gates.py
step xcodegen xcodegen.log xcodegen generate
step debug-build debug-build.log "${XB[@]}" -configuration Debug -destination 'generic/platform=iOS Simulator' build-for-testing
DEBUG_OK=$RC
if step release-archive release-archive.log "${XB[@]}" -configuration Release -destination 'generic/platform=iOS' \
     -archivePath "$ARCHIVE" CODE_SIGNING_ALLOWED=NO archive; then
  gate release-warn warnings "$LOGS/release-archive.log"
fi

# 4: package unit tests (all targets of the CalKit package)
step unit-tests unit-tests.log zsh -c "cd Packages/CalKit && xcodebuild test -scheme CalKit-Package \
  -destination 'id=$UDID' -derivedDataPath '$DD'"
bundles=$(find Packages/CalKit/Tests -mindepth 1 -maxdepth 1 -type d -exec sh -c 'ls "$1"/*.swift >/dev/null 2>&1' _ {} \; -print | wc -l | tr -d ' ')
gate unit-count unit "$LOGS/unit-tests.log" "$bundles"

# 5: app unit tests (needs the debug build)
if (( DEBUG_OK == 0 )); then
  step app-tests app-tests.log "${XB[@]}" -configuration Debug -destination "id=$UDID" test-without-building -only-testing:CalAppTests \
    && gate app-count unit "$LOGS/app-tests.log" 1
else skip app-tests "debug build failed"; fi

# 6: UI smoke (needs the debug build: test-without-building would run stale products)
if (( ! SKIP_UI )); then
  if (( DEBUG_OK == 0 )); then
    suites=(SmokeEnglishDark SmokeEnglishLight SmokeKoreanDark SmokeKoreanLight)
    only=(); for s in $suites; do only+=(-only-testing:CalUITests/$s); done
    step ui-smoke ui-smoke.log "${XB[@]}" -configuration Debug -destination "id=$UDID" test-without-building $only
    expected=$(( $(grep -cE '^    func test' UITests/SmokeTests.swift) * ${#suites} ))
    gate ui-count ui "$LOGS/ui-smoke.log" "$expected"
  else skip ui-smoke "debug build failed"; fi
fi

# 7: launch perf (Release simulator build)
if (( ! SKIP_PERF )); then
  if step perf-build perf-build.log "${XB[@]}" -configuration Release -destination 'generic/platform=iOS Simulator' build; then
    APP=$DD/Build/Products/Release-iphonesimulator/Cal.app
    step launch-runs launch.log tools/perf/measure-launch.sh "$UDID" "$APP" 8 3
    gate launch-perf launch "$LOGS/launch.log" tools/perf/launch-baseline.txt 3 8
    # RL-12: the Release build launched with -useSampleData still opened the live store.
    gate release-args release-args "$LOGS/launch.log"
    (( FAKE )) || xcrun simctl boot "$UDID" >/dev/null 2>&1   # measure-launch leaves it shut down
  fi
fi

cleanup
echo
fails=0
for i in {1..${#NAMES}}; do [[ ${RESULTS[$i]} == PASS ]] || fails=$((fails + 1)); done
if (( fails == 0 )); then echo "CI: ALL ${#NAMES} STEPS PASSED"; exit 0
else echo "CI: $fails of ${#NAMES} STEPS FAILED"; exit 1; fi
