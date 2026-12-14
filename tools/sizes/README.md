# Device-size check (tools/sizes)

Walks the 26 screen states of `docs/screens/ko/` (+ `25-editor-keyboard` and `21b-onboarding-keyboard`,
the editor and onboarding with the on-screen keyboard up) on one iPhone size, and flags layout red flags.

1. Build the Debug app once: `xcodebuild -project Cal.xcodeproj -scheme Cal -configuration Debug
   -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/dd-sizes build`
2. `tools/sizes/sweep.sh "<simctl device type>" <out_root> ko-dark en-dark ko-light ko-dark-xxxl ko-dark-ax3 en-dark-h24`
   creates ONE simulator "Cal Sizes" (iOS 26.5), installs the app, runs each combo into `<out_root>/<combo>/`,
   then shuts it down and deletes it (BUILD_PLAN rule 7). Combo = language-appearance[-xxxl|-ax3|-h24]
   (largest standard Dynamic Type, AX3, forced 24-hour clock).
3. `python3 -I tools/sizes/audit.py <out_root>/*` lists elements sticking out of the window, overlapping
   texts/controls and tiny buttons, from the element trees saved next to each PNG. Leads, not a gate.
4. `swiftc -O tools/sizes/montage.swift -o tools/sizes/.montage` then
   `tools/sizes/.montage sheet.png 700 7 <pngs…>` makes one contact sheet to eyeball a whole run.

Sizes iOS 26 runs on (simctl type → points): iPhone SE (3rd generation) 375×667 (home button) ·
iPhone 13 mini 375×812 · iPhone 13 390×844 (notch) · iPhone 16 393×852 (Dynamic Island) ·
iPhone 17 Pro 402×874 · iPhone 11 414×896 · iPhone Air 420×912 · iPhone 14 Plus 428×926 ·
iPhone 16 Plus 430×932 · iPhone 17 Pro Max 440×956.

The regression UI test that runs in CI-style on the smallest and largest phone is
`UITests/DeviceSizeTests.swift` (see its header for how to run it on both).
