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

One test only: `TESTS=test8DeleteOnly tools/sizes/sweep.sh …` (Shots/Sizes test name; `REBUILD=1` after editing
the harness). The 24-hour combo passes `-AppleLocale <ko_KR|en_US>@hours=h23` (`-AppleICUForce24HourTime` does nothing).

The regression UI test for the smallest and largest phone is `UITests/DeviceSizeTests.swift`:
`tools/sizes/uitest.sh` builds it from a project generated into `.build/sizes-proj` (Cal.xcodeproj is left alone)
and runs it on iPhone SE (3rd generation), then iPhone 17 Pro Max, one simulator at a time.

The canvas page "기기 크기별 점검" is built from these runs by `tools/canvas/make_sizes_spec.py` + `build_sizes.py`.

Week strip (2026-12-15): `tools/heavy.sh tools/sizes/week.sh <out_root> <app_derived_data> [dark|light|ax3…]` runs
`Tests/WeekShots.swift` (pick tomorrow, tap it again, swipe to next week, pick a day, swipe back, re-select Today) on
iPhone SE (3rd gen) then iPhone 17 Pro Max, recording the screen to `run.mp4` beside the PNGs. `REGEN=1` after adding
a test file (regenerates SizeShots.xcodeproj). The canvas page "주간 스트립 캐러셀" was built from these runs.
