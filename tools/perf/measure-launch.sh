#!/bin/zsh
# Measures Cal's launch on one headless simulator.
#   tools/perf/measure-launch.sh <sim-udid> <path/to/Cal.app> [warm-runs=8] [cold-runs=3]
# Cold = first launch after the simulator boots; warm = relaunch after terminate.
# Each launch passes a unique `-launchRun <token>` and waits up to 15 s for the app's own
# "launch-ms run=<token> …" line (App/LaunchMetrics.swift), so a late, missing or crashed launch is
# never counted with an earlier launch's numbers. Prints one line per launch:
#   <prime|cold|warm> init=… firstFrame=… dataReady=… contentFrame=…   (ms since process start)
#   <kind> MISSING …                                                     (no line: the run failed)
# The last line, "probe", launches with -useSampleData: store=live there means it was ignored.
# Exits 1 when any launch is missing. Leaves the simulator shut down.
set -u
U=$1; APP=$2; WARM=${3:-8}; COLD=${4:-3}
BID=com.laflabs.cal
missing=0
q() { xcrun simctl spawn $U log show --last 2m --style compact \
        --predicate 'subsystem == "com.laflabs.cal" AND category == "launch"' 2>/dev/null \
      | grep -o "launch-ms run=$1 .*" | tail -1; }
run() {
  local kind=$1 token="$RANDOM$RANDOM$SECONDS" line=""; shift
  xcrun simctl launch $U $BID -measureLaunch -launchRun $token "$@" >/dev/null
  for _ in {1..15}; do
    sleep 1
    line=$(q $token)
    [[ -n $line ]] && break
  done
  if [[ -n $line ]]; then echo "$kind ${line#launch-ms run=$token }"
  else echo "$kind MISSING (run $token)"; missing=$((missing + 1)); fi
  xcrun simctl terminate $U $BID 2>/dev/null; sleep 1
}
xcrun simctl boot $U 2>/dev/null; xcrun simctl bootstatus $U -b >/dev/null
xcrun simctl install $U $APP
xcrun simctl spawn $U defaults write $BID settings.hasOnboarded -bool YES
run prime
for i in $(seq 1 $COLD); do
  xcrun simctl shutdown $U; xcrun simctl boot $U; xcrun simctl bootstatus $U -b >/dev/null; sleep 5
  run cold
done
for i in $(seq 1 $WARM); do run warm; done
# RL-12: a Release build must ignore the capture-only arguments; this line must say store=live.
run probe -useSampleData -uiAppearance light -screenshotNow 09:41
xcrun simctl shutdown $U
(( missing == 0 ))
