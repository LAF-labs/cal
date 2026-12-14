#!/bin/zsh
# Creates Cal's record types in the CloudKit DEVELOPMENT environment of iCloud.com.laflabs.cal, so
# they can be deployed to Production in the CloudKit console before release.
#
#   tools/cloudkit/init-schema.sh prepare   create/boot the "Cal iCloud" simulator and open it, for the
#                                           owner to sign in to iCloud (Settings › Apple Account)
#   tools/cloudkit/init-schema.sh           build Debug (signed, -allowProvisioningUpdates), install on
#                                           "Cal iCloud", launch with -initCloudKitSchema, stream the log
#
# The run goes through tools/heavy.sh (one heavy job machine-wide). The app's DEBUG-only
# CloudKitSchemaRun builds an NSPersistentCloudKitContainer from the current SwiftData schema on a
# throwaway store, calls initializeCloudKitSchema and exits; it prints "CLOUDKIT_SCHEMA OK …" or
# "CLOUDKIT_SCHEMA FAILED …". The user's real store is never opened. Release builds don't contain it.
#
# The "Cal iCloud" simulator is never deleted (it holds the owner's iCloud sign-in); heavy.sh leaves
# it booted. Shut it down with: xcrun simctl shutdown "Cal iCloud"
set -u
ROOT=${0:A:h:h:h}
NAME="Cal iCloud"
DEVICE_TYPE="iPhone 17 Pro"
BUNDLE=com.laflabs.cal
DD=$ROOT/.build/dd-cloudkit
LOG=$ROOT/.build/cloudkit-schema.log

udid() { xcrun simctl list devices -j | python3 -I -c '
import json,sys
name=sys.argv[1]
for rt,devs in json.load(sys.stdin)["devices"].items():
    for d in devs:
        if d["name"]==name and d["isAvailable"]: print(d["udid"]); sys.exit()' "$NAME"; }

newest_runtime() { xcrun simctl list runtimes -j | python3 -I -c '
import json,sys
rs=[r for r in json.load(sys.stdin)["runtimes"] if r["platform"]=="iOS" and r["isAvailable"]
    and any(d["name"]==sys.argv[1] for d in r.get("supportedDeviceTypes",[]))]
print(sorted(rs,key=lambda r:[int(x) for x in r["version"].split(".")])[-1]["identifier"])' "$DEVICE_TYPE"; }

# The plist in a simulator binary's __TEXT,__entitlements section (otool prints little-endian words).
sim_entitlements() { otool -X -s __TEXT __entitlements "$1" | python3 -I -c '
import sys
out=bytearray()
for line in sys.stdin:
    for word in line.split()[1:]:
        out+=bytes.fromhex(word)[::-1]
sys.stdout.write(out.rstrip(b"\0").decode("utf-8","replace"))'; }

ensure_device() {
  local id=$(udid)
  if [[ -z $id ]]; then
    id=$(xcrun simctl create "$NAME" "$DEVICE_TYPE" "$(newest_runtime)") || { print -u2 "could not create $NAME"; exit 1; }
    print -u2 "created simulator $NAME ($id)"
  fi
  xcrun simctl boot "$id" 2>/dev/null
  xcrun simctl bootstatus "$id" -b >/dev/null
  print -r -- "$id"
}

case ${1:-run} in
  prepare)
    id=$(ensure_device)
    open -a Simulator --args -CurrentDeviceUDID "$id"
    print "Simulator \"$NAME\" ($id) is booted and open."
    print "Sign in to iCloud there: Settings › Sign in to your iPhone (Apple Account). Then run: tools/cloudkit/init-schema.sh"
    ;;
  run)
    # Re-enter through the machine-wide lock.
    [[ ${CAL_HEAVY_INNER:-} == 1 ]] || exec env CAL_HEAVY_INNER=1 "$ROOT/tools/heavy.sh" "$0" run
    cd "$ROOT"
    id=$(ensure_device)
    print "== building Debug for $NAME ($id)"
    xcodegen generate -q
    xcodebuild -project Cal.xcodeproj -scheme Cal -configuration Debug -destination "id=$id" \
      -derivedDataPath "$DD" -allowProvisioningUpdates -quiet build 2>&1 | grep -E "error|warning: .*(provision|sign)"
    APP=$DD/Build/Products/Debug-iphonesimulator/Cal.app
    [[ -d $APP ]] || { print -u2 "build failed: $APP missing"; exit 1; }
    # Simulator builds carry their entitlements in the binary's __TEXT,__entitlements section.
    if ! sim_entitlements "$APP/Cal" | grep -q "<string>iCloud.com.laflabs.cal</string>"; then
      print -u2 "the built app has no iCloud.com.laflabs.cal entitlement (signing?); CloudKit would refuse it"; exit 1
    fi
    xcrun simctl install "$id" "$APP"
    print "== launching with -initCloudKitSchema (log: $LOG)"
    # os_log mirrored to the console; CoreData's CloudKit mirroring at debug level 1.
    SIMCTL_CHILD_OS_ACTIVITY_DT_MODE=1 \
      xcrun simctl launch --console-pty --terminate-running-process "$id" "$BUNDLE" \
      -initCloudKitSchema -com.apple.CoreData.CloudKitDebug 1 2>&1 | tee "$LOG"
    result=$(grep -m1 "CLOUDKIT_SCHEMA" "$LOG")
    print
    if [[ $result == *"CLOUDKIT_SCHEMA OK"* ]]; then
      print "$result"
      print "Next: CloudKit console › iCloud.com.laflabs.cal › Development › Record Types (CD_Event, CD_TaskItem, …),"
      print "then Deploy Schema Changes… to Production."
      exit 0
    else
      print -u2 "${result:-CLOUDKIT_SCHEMA no result line (did the app crash?)}"
      if grep -q "CKAccountStatusNoAccount" "$LOG"; then
        print -u2 "No iCloud account on \"$NAME\". Run: tools/cloudkit/init-schema.sh prepare, sign in, then run this again."
      elif grep -qE "Not Authenticated|CKAccountStatusRestricted|CKAccountStatusTemporarilyUnavailable" "$LOG"; then
        print -u2 "iCloud on \"$NAME\" isn't ready (finish the sign-in, accept iCloud terms, wait a minute), then run this again."
      else
        print -u2 "See $LOG for CloudKit's error."
      fi
      exit 1
    fi
    ;;
  *) print -u2 "usage: $0 [prepare|run]"; exit 2 ;;
esac
