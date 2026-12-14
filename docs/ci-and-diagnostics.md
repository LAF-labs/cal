# CI and on-device diagnostics

## `tools/ci.sh`

One command, run locally from the repo root:

```
tools/ci.sh                 # everything (≈ 35 min)
tools/ci.sh --skip-ui       # no UI smoke
tools/ci.sh --skip-perf     # no launch measurement
tools/ci.sh --keep-logs     # move the previous logs to .build/ci-<stamp>/ instead of deleting them
```

| Step | What it checks |
|---|---|
| tool-tests | `tools/ci/test_gates.py`: the gates below and the script's own options, Ctrl-C and skipping. It runs `ci.sh` with `CI_FAKE=1`, where every step is a short sleep. |
| xcodegen | `Cal.xcodeproj` regenerates from `project.yml`. |
| debug-build | App, CalAppTests and CalUITests build for the simulator (Debug, `build-for-testing`). |
| release-archive | Release archive for devices with `CODE_SIGNING_ALLOWED=NO` (what App Store Connect gets). |
| release-warn | Fails on any compiler warning in the archive and lists them. |
| unit-tests, unit-count | Every CalKit package test target (`CalKit-Package` scheme), including the perf tests with their own budgets. Every `Packages/CalKit/Tests/*` bundle must report, with at least one test, and none may fail. |
| app-tests, app-count | `CalAppTests` (App/ logic: notification links, launch options, notices), hosted in the Debug app. |
| ui-smoke, ui-count | `CalUITests` › `Smoke{English,Korean}{Dark,Light}`. Exactly (number of `func test…` in `SmokeTests.swift`) × 4 tests must pass. Skipped (FAIL) when the debug build failed, so stale products never pass. |
| perf-build, launch-runs, launch-perf | Release simulator build, then 3 cold and 8 warm launches (`tools/perf/measure-launch.sh`). Each launch must log its own line. The step fails when any of 4 medians is more than 30 % over `tools/perf/launch-baseline.txt`: first frame and first frame with content, each cold and warm. `release-args`: one more launch passes `-useSampleData -uiAppearance light -screenshotNow 09:41` and must still open the live store, which shows those arguments are compiled out of Release. |

- **Simulator:** the script creates one headless simulator ("Cal CI", iPhone 17 Pro, newest iOS runtime) and deletes it on exit, even after a failure. Ctrl-C stops the run, exit 130.
- **Files:** derived data goes to `.build/dd-ci` and logs to `.build/ci/<step>.log`. The pass/fail logic is in `tools/ci/gates.py`.
- **Exit code:** 0 only when every step passes.
- **Rebaselining** after an intended launch change: run `tools/perf/measure-launch.sh <sim> <Cal.app>` on a Release simulator build. Then copy the 4 medians into `launch-baseline.txt` and add a line to its history.

## UI tests and accessibility identifiers

- **Source.** Identifiers live in `Packages/CalKit/Sources/CalDesign/AccessibilityIDs.swift` (`CalA11yID`). The UI test target compiles the same file (`project.yml`), so tests and views can't drift.
- **Why.** Tests that use them don't depend on visible text, language or layout, so they survive the redesign as long as the control exists.
- **Have identifiers now:**
  - tabs, the + button, the toast message and its action (Undo is its own element, not merged into the pill)
  - Settings: close vs back, every row, Appearance, Delete account hold, version, Diagnostics
  - onboarding buttons
  - task ring and swipe actions
  - Pick a date (close, Someday, confirm)
- **Still by label, waiting on feature owners.** When an owner adds an identifier, add it to `CalA11yID` and switch the test.
  - Today: Settings corner button (`today.settings` is already defined), task/event rows.
  - Calendar: month header and picker controls, Next year.
  - Editor: title field, kind switch, Add/Save (✓), Close, Delete, chips (date/time/category/alert), Category and icon, Icon, the recurring scope buttons, Discard changes.
- **First save on a fresh simulator.** The notification prompt appears. The suite allows it with an interruption monitor and `answerSystemAlert()` after the first saves.

## On-device diagnostics (no third parties)

`App/Diagnostics.swift`:

- **MetricKit.** `MXMetricManagerSubscriber` starts after the first frame, off the main thread.
  - Daily metric payloads and diagnostic payloads (crash, hang, CPU and disk exceptions, app launch, hitches) are saved as JSON in `Application Support/Diagnostics/`.
  - The newest 40 are kept. Past diagnostics (such as the crash that ended the last run) are picked up at launch.
- **Logging.** `os.Logger`, subsystem `com.laflabs.cal`, categories `launch`, `sync`, `eventkit`, `notifications`, `diagnostics`. Privacy-safe: counts and durations only, never titles, names or ids.
- **Signposts.** `OSSignposter`, same subsystem and categories, visible in Instruments › os_signpost.
  - The App does `launch` (init → first frame with data) and `dataOpen` (`CalDataStack.make`).
  - CalData adds `storeOpen`, `reload` (sync), `ekRefresh` (eventkit) and `reschedule` (notifications); requested from data-settings.
- **Export.** Settings › About › **Export diagnostics** writes one text file: device and app facts, every saved payload, and this run's Cal log (`OSLogStore`, current process), then opens the share sheet.
  - Always visible in Debug builds.
  - In Release, long-press the version line at the bottom of Settings for 1.2 s.
  - Nothing is sent anywhere unless the user shares the file.
- **Privacy.** No data leaves the device and nothing personal is collected, so MetricKit adds nothing to the App Privacy answer (which lists only Coarse Location for the weather, `docs/appstore/app-review-answers.md` §1). MetricKit data is Apple's on-device aggregate, which the app only reads.
