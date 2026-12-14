#!/bin/zsh
# tools/sizes/uitest.sh — runs CalUITests › DeviceSizeTests on the smallest and the largest iPhone
# (iPhone SE 3rd gen, then iPhone 17 Pro Max; iOS 26.5), ONE simulator at a time, each deleted after.
# The project is generated into .build/sizes-proj (Cal.xcodeproj is left alone). Exit 0 only if both pass.
set -u
ROOT=${0:A:h:h:h}
cd $ROOT
PROJ=$ROOT/.build/sizes-proj
DD=$ROOT/.build/dd-sizes-ui
RT=com.apple.CoreSimulator.SimRuntime.iOS-26-5
mkdir -p $PROJ
xcodegen generate -q --spec project.yml --project $PROJ --project-root $ROOT || exit 1
# Build settings with plain relative paths (entitlements, Info.plist) resolve against the project's folder: point them home.
sed -i '' -E "s#(CODE_SIGN_ENTITLEMENTS|INFOPLIST_FILE) = App/#\\1 = $ROOT/App/#" $PROJ/Cal.xcodeproj/project.pbxproj
xcodebuild -project $PROJ/Cal.xcodeproj -scheme Cal -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath $DD build-for-testing -quiet 2>&1 | grep -E "error:" ; [[ ${pipestatus[1]} == 0 ]] || { echo "build failed"; exit 1; }
rc=0
for TYPE in "iPhone SE (3rd generation)" "iPhone 17 Pro Max"; do
  UDID=$(xcrun simctl create "Cal Sizes UI" "$TYPE" $RT) || exit 1
  xcrun simctl boot $UDID && xcrun simctl bootstatus $UDID -b >/dev/null
  echo "== $TYPE"
  xcodebuild -project $PROJ/Cal.xcodeproj -scheme Cal -configuration Debug -destination "id=$UDID" -derivedDataPath $DD \
    test-without-building -only-testing:CalUITests/DeviceSizeTests 2>&1 \
    | grep -E "error:|Test Case.*(passed|failed)|Executed" | sort -u
  [[ ${pipestatus[1]} == 0 ]] || rc=1
  xcrun simctl shutdown $UDID >/dev/null 2>&1; xcrun simctl delete $UDID
done
exit $rc
