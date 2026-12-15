# Launch audit: localization (EN + KO)

Scope: the String Catalogs and user-facing literals of every target. Checked against the source on
2026-12-08. Paths are relative to `Packages/CalKit/Sources/` unless they start with `App/`.

Status words:
- **Fix**: wrong today; a user can see it.
- **Check**: likely wrong; needs a decision or a Korean reader.
- **Note**: no user impact today.

## Already fixed (data + settings session)

| Where | What |
|---|---|
| `CalCore/CalFormatter.swift` `directionParticle` | It checked for a final ㄹ before trimming punctuation, so "2월 1일 (일)" got 으로; it now gets 로. Digits 1, 7, 8 and a final Latin "l" now take 로 ("Room 1로", "Hotel로"). |
| `CalCore/CalFormatter.swift` `particle(after:)` | The Latin-word heuristic is fixed. Final m/n/l/ng/g/k/p/b is a batchim; final r is a vowel. "Dinner를", "Team meeting을", "Book을". Tests are in `CalCoreTests/FormatterTests.swift` (`KoreanParticleTests`). |
| `FeatureSettings/SettingsView.swift` | Category count a11y now uses a Korean counter ("카테고리 N개"). The Calendars row summary covers write-only ("추가만 가능") and restricted ("제한됨"). |
| `FeatureSettings/CategoriesPage.swift` | The delete dialog had a singular/plural bug; it now says "1 item uses it." |
| `FeatureSettings/AboutPages.swift` | Font names use `Text(verbatim:)`, so they are no longer stray localizable keys. |
| FeatureTasks catalog | All 44 keys have KO, none are stale, and none are missing. Nothing to change. |

## Still open, by target

### CalCore
1. **Done.** `localizedName(locale:)` no longer has a `.current` default.
2. **Done.** English alerts use the duration words: "1 hr before", "2 hrs before", "10 min before". `FormatterTests` `englishUnitsMatchAcrossDurationsAndAlerts` covers it.

### CalDesign
1. **Check.** `CalDesign/Controls.swift:298` `TaskRingButton` sets `.accessibilityValue(Text(verbatim: "✓"))`. VoiceOver reads "check mark", not a state, and `.isSelected` already says "selected". Drop the value, or pass in a localized "Done" / "완료".
2. **Note.** `CalDesign/ToastHost.swift:151` is a preview-only KO sample that uses "을(를)". Change it to "‘%@’을 내일로 옮겼어요".

### FeatureToday
1. **Done.** ~~Fix.~~ Now "완료 취소: " + title, as in Calendar and the Editor. `FeatureToday/TodayCopy.swift:117` KO says "미완료로 표시: ", but Calendar and the Editor say "완료 취소". Use "완료 취소: " + title.
2. **Done.** ~~Fix.~~ "종일" everywhere (Calendar changed to match). `FeatureToday/TodayCopy.swift:100` says `allDay` "종일", but Calendar says "하루 종일" (see FeatureCalendar 3). Pick one; "종일" is suggested.
3. **Done.** ~~Fix.~~ `editHint` is replaced by `openEventHint` / `openTaskHint` ("Opens the event" / "일정을 열어요", "Opens the task" / "할 일을 열어요"). Read-only events keep `viewHint` ("자세히 보여 줘요"). `FeatureToday/TodayCopy.swift:122` uses `editHint` "Edit" / "편집" as the row hint (`ScheduleCard.swift:31,210`, `TasksCard.swift:112`). A hint should say what happens. Use "Opens the event" / "일정을 열어요" and "Opens the task" / "할 일을 열어요".
4. **Done.** ~~Check.~~ KO is now "캘린더에서 이날을 보여 줘요". `FeatureToday/TodayCopy.swift:124` `showInCalendarHint`: the EN is a sentence and the KO is a noun phrase. Use KO "캘린더에서 이날을 보여 줘요". (2026-12-15: the hint is gone with the tap-again-to-Calendar behavior; the week strip pages instead.)
5. **Done.** ~~Check.~~ The EN empty-day headlines now read: "No events today, / just ○ 4 tasks.", "No events today, / and every task is done.", "No events today, / and no tasks either."; also "You have ▬ 2 events / and every task is done.". `FeatureToday/TodayCopy.swift:60-73`: the EN headline rows "No events, / just every task done." read telegraphic.
6. **Note.** `FeatureToday/FeatureToday.swift:10` `FeatureTodayModule.title` uses the `.module` bundle (system language). Only tests use it.

### FeatureCalendar
1. **Done.** ~~Check.~~ Every Calendar string now comes from `CalendarCopy(locale: clock.locale)` (bar, picker, rotor, VoiceOver values, row hints, ring labels); `L` and every `Text(…, bundle: .module)` are gone. Original finding: the Calendar screen gets its language from three places:
   - `CalendarCopy` follows `clock.locale`.
   - `Text("…", bundle: .module)` follows the environment `\.locale`: `CalendarBar.swift:40-108`, `MonthGrid.swift:81`, `DayAgendaView.swift:188,235`.
   - `L.string` follows the bundle language: `MonthGrid.swift:197` "Nothing planned", `DayAgendaView.swift:193` "All day", `DayAgendaView.swift:256-257` "Mark done/not done: %@".

   In the app all three agree. In KO previews and in KO snapshots on an EN simulator they mix. Move these strings into `CalendarCopy`, or pick the bundle from `clock.locale` the way the Editor's `L.use` does.
2. **Done.** ~~Fix.~~ Now `Text(verbatim:)`. `FeatureCalendar/CalendarBar.swift:39` `.accessibilityLabel(Text(title.yearFirst ? "\(…) \(…)" : …))` creates a stray "%@ %@" key in the main bundle. Use `Text(verbatim:)`.
3. **Done.** ~~Fix.~~ `CalendarCopy.allDay` is "종일"; the catalog key is removed. The catalog key `All day` is "하루 종일", and `CalendarCopy.swift:66` also says "하루 종일". Today and the Editor say "종일".
4. **Done.** ~~Fix.~~ Now `CalendarCopy` "일정을 열어요" / "할 일을 열어요" (read-only events: "자세히 보여 줘요"), and the month button hint is "월 선택 창을 열어요" / "Opens the month picker". The catalog keys `Opens the event` → "일정을 엽니다" and `Opens the task` → "할 일을 엽니다" use 합니다체. The app speaks 해요체: use "일정을 열어요" and "할 일을 열어요".
5. **Done.** ~~Note.~~ The catalog now holds only the tab title `Calendar` (`extractionState: manual`), so an Xcode sync has nothing to add. Catalog entries had no `extractionState`. An Xcode sync will add it, plus the "%@ %@" key from item 2.

### FeatureEditor
1. **Done.** `Lands in today’s list at %@.` → "오늘 %@ 할 일로 들어가요."; `Lands in today’s list.` → "오늘 할 일 목록에 들어가요." (16-edit-task recaptured, dark + light).
2. **Done.** `Saved to Someday…` → "‘언젠가’ 목록에 저장돼요. 날짜는 나중에 정해도 돼요."; Someday toasts use their own keys: "언젠가 목록에 추가했어요" / "언젠가 목록으로 옮겼어요" (`EditorModel.addedText/movedText`). Unused `Someday` key removed.
3. **Done.** `Panels.swift` date grid: the day number is `Text(verbatim:)`, and the spoken label uses `Date.FormatStyle(locale: clock.locale, calendar: clock.calendar, timeZone: clock.calendar.timeZone)`.
4. **Done.** `FeatureEditorModule.title` reads "New item" from the module bundle via `L` (follows `clock.locale`): "새 항목" in KO.
5. **Done (via CalCore).** "Moved to %@" (`EditorCopy.swift:118-120`) no longer says "(일)으로".

### App
1. **Fix.** `App/Localizable.xcstrings` has 6 keys no Swift file uses: `Settings`, `Back`, `Close`, `New event`, `New task`, `Edit item`. Only `Today`, `Calendar`, `Tasks` and `New` are used (`RootView.swift:24-26,77`). Delete the 6.
2. **Check.** `App/RootView.swift:22-28,77` takes tab titles from the main bundle while pages follow `clock.locale`. They agree unless `Clock` gets a different locale, as `RootView`'s preview does.
3. **Clean.** `App/InfoPlist.xcstrings` has EN + KO for the calendar usage text, display name and bundle name.

## Counts

| Target | Open | Fixed here |
|---|---|---|
| CalCore | 0 | 4 |
| CalDesign | 2 | 0 |
| FeatureToday | 6 | 0 |
| FeatureCalendar | 5 | 0 |
| FeatureEditor | 4 | 1 (via CalCore) |
| App | 2 (+1 clean) | 0 |
| FeatureSettings | 0 | 4 |
| FeatureTasks | 0 | 0 (already clean) |

---

# Release audit

Release session, 2026-12-08. Scope: every Swift file in `App/` and `Packages/CalKit/Sources/`. Method: grep for
`try!`, `as!`, postfix `!`, `fatalError` / `precondition`, blocking calls (`sleep`, semaphores, `.sync`, synchronous
file or network reads), stored closures and `NotificationCenter` block observers; then each hit read in context.
Owner column: who should change it (this session owns App/ and CalDesign/ and fixed what's there).

## Fixed here (App, CalDesign)

| Where | What |
|---|---|
| `App/CalApp.swift` | `UNUserNotificationCenter.delegate` was set in the first view's `onAppear`, i.e. after launch finished. A tap on an alert that cold-launches Cal could be delivered before the delegate existed and get lost. It is now set in `CalApp.init`. |
| `CalDesign/Controls.swift` `CardBackground` | Dark mode drew a `.shadow` whose colour is `.clear`, an offscreen blur pass per card per frame while scrolling. Dark now skips the blur (radius 0). |
| `CalDesign/ToastHost.swift` | The shadow was on the whole composited toast (text + button re-blurred each frame of the slide-in), on top of an `.ultraThinMaterial` that a 90 % opaque fill hid anyway. Now a solid pill with the shadow on its shape only: one blur, no backdrop pass, same look. |
| `CalDesign/Controls.swift` `TaskRingButton` | Localization audit CalDesign 1: dropped the "✓" accessibility value (read as "check mark"); label + Selected trait carry the state. |
| `CalDesign/ToastHost.swift` preview | Localization audit CalDesign 2: "을(를)" sample replaced. |
| `App/Localizable.xcstrings` | Localization audit App 1: removed the 6 unused keys. |

## Crash risks — none reachable found

- **`try!`**: `CalCore/IconGuesser.swift:91` compiles constant regex literals (a bad pattern would crash on first
  use; covered by CalCore tests running the guesser). `CalData/Container.swift:68,73` opens an in-memory store as the
  last resort; it can only fail on a schema error that would already break the disk store. Owner CalCore / CalData:
  fine to keep; optionally `try?` + `compactMap` in IconGuesser.
- **`fatalError`**: only `init(coder:)` of two code-only `UIView`s (`App/CalApp.swift` WindowAppearance.Probe,
  `FeatureSettings/SettingsView.swift:620`); never called (no storyboards/nibs).
- **`as!`**: none.
- **Postfix `!` on `Calendar.date(byAdding:…)`, `date(from:)`, `date(bySettingHour:…)`, `range(of:in:for:)`**:
  `CalCore/Clock.swift:161,192,196,208,243`, `CalCore/CalFormatter.swift:62`, `CalCore/InMemoryStore.swift:57`,
  `FeatureTasks/TaskList.swift:52`, `CalData/EventKitBridge.swift:275,321`, `CalData/SeriesEditing.swift:74,79,120`,
  `CalData/Notifications.swift:43,74`, `CalData/LiveStore.swift:205,427,473`, `CalData/RecurrenceExpander.swift:72`.
  These return nil only for dates outside the calendar's range; Cal's dates come from pickers and `Date()`. Low risk,
  no change required. If a target wants belt and braces: a `Calendar` helper that falls back to adding seconds.
- **Guarded unwraps** (checked just before): `CalDesign/CalIcon.swift:152,167`, `FeatureToday/TimelineLayout.swift:94,115`,
  `FeatureSettings/CategoriesPage.swift:60,65`, `CalData/LiveStore.swift:273`, `CalData/Container.swift:34,36`,
  `CalData/EventKitBridge.swift:344` (sRGB always exists). `CalCore/SampleData.swift` unwraps are sample/preview data only.

## Main-thread blocking

- No `sleep`, semaphores, `DispatchQueue.main.sync` or synchronous network anywhere. Delays are `Task.sleep`.
- `FeatureSettings/AboutPages.swift:52` reads the 4 KB OFL text synchronously on first open of Licences: negligible.
- **Launch path (CalData) — done 2026-12-08.** All four suggestions are in:
  1. `CalDataStack.beginOpening()` starts in `CalApp.init` and runs on a background thread: the ubiquity token, the
     `ModelContainer`, the first store read (`LiveStore.snapshot`) and EventKit's first `authorizationStatus`.
     `CalDataStack.make(prefs:opening:)` then wires everything up on the main actor. `LiveData` attaches it as soon as
     it's ready. The sync `CalDataStack(prefsStore:)` still exists for tests and previews.
  2. `PrefsPersistence.start()` no longer calls `synchronize()`; `didChangeExternallyNotification` brings later values.
  3. The ubiquity token is read once at launch (`makeBest(hasICloudAccount:)`, `SyncMonitor(initiallyAvailable:)`).
  4. `EventKitSource` makes its `EKEventStore` on first use; reads check access first, so without access none is made.
  The app shows the launch background until the store is attached (pages, dock and onboarding wait for it). If that
  takes over 150 ms, the dock appears without taps. A notification tap that launched the app waits for the store.

## Retain cycles and observers — none found

Every `NotificationCenter` block observer and stored callback captures `[weak self]`
(`CalData/SyncMonitor.swift:133,139`, `EventKitBridge.swift:131`, `LiveStore.swift:107,109`,
`PrefsPersistence.swift:68,73`, `CalData.swift:58`, `FeatureSettings/Account.swift:33`) and is removed in an
`isolated deinit`. `App/RootView.swift` `StoreErrorBridge` sets `store.onError` capturing only the toast action and
locale. `MainActor.assumeIsolated` is used only inside `queue: .main` observers (correct). The continuation in
`Account.appleCredentialState` resumes exactly once on every path. One-shot `Task { … self … }` closures complete,
so their strong captures don't leak.

## Found by the UI smoke suite (UITests/SmokeTests.swift)

| Owner | Issue | Repro |
|---|---|---|
| FeatureTasks | **Fixed 2026-12-08.** The swipe-action buttons (Done, Tomorrow, Delete) now carry their label on the `Button`, and the revealed actions are no longer hidden from VoiceOver. The smoke test now finds them as `buttons`. | Tasks › drag a row left ~40 % › with VoiceOver, focus the revealed buttons (or see the hierarchy in the test's failure dump). |

## Launch timing (App)

`App/LaunchMetrics.swift` logs process start → first committed frame with `-measureLaunch`;
`tools/perf/measure-launch.sh <sim> <Cal.app>` runs cold (after boot) and warm launches. Simulator, iPhone 17 Pro,
iOS 26.5, Release, onboarded empty store, medians:

| | process start → `CalApp.init` | init (fonts + data stack) | → first frame | **total** |
|---|---|---|---|---|
| Cold, before | 229 | 235 | 163 | **627 ms** |
| Cold, after | 224 | 223 | 173 | **620 ms** |
| Warm, before | 225 | 70 | 155 | **453 ms** |
| Warm, after | 210 | 70 | 155 | **437 ms** |

The App-side changes move these within noise: launch time is in the system's process start (~210–230 ms on the
simulator, smaller on device), the CalData stack (above) and SwiftUI building the first screen (~150 ms). A
background font/icon pre-warm was tried and removed (no measurable gain). Instruments (`xctrace`) could not finish a
recording on this simulator, so the breakdown comes from in-app timers.

**After the async data stack (2026-12-08).** Same simulator and script, Release, onboarded empty store. Medians,
measured back to back against a build of the previous code. "Content" is the first frame that shows a page with data.

| | main-thread init | first frame | content |
|---|---|---|---|
| Cold, before | 217 | 584 | 584 |
| Cold, after | 21 | **341** | **513** |
| Warm, before | 65 | 430 | 430 |
| Warm, after | 19 | 418 | 418 (same frame) |

Cold: the first pixel arrives 243 ms sooner and content 71 ms sooner. Warm: the store is ready before the first
frame, so content comes in the first frame. The win grows with the store's size, because the first read of a large
store (~150 ms at 5,000 events) no longer runs on the main thread.

**Pretendard (2026-12-14): launch-perf waived by the owner.** In the 12/14 `tools/ci.sh` run, every other step
passed. The launch-perf gate failed on medians of cold first 587 ms (baseline 359), cold content 907 (535), warm
first 494 (427) and warm content 503 (428). That run was on a heavily loaded Mac: load averages fell from ~115 to
~6 during the job. Registering the fonts (`init` → `fonts` in App/LaunchMetrics) took 8–30 ms per launch, a small
part of the gap. Most of the time is before `init` (process start: 210–660 ms on that machine). The owner said to
stop the launch-speed work («속도는 이제 그만해도 돼»), so it was not measured again on a quiet machine, and the
baseline in tools/perf/launch-baseline.txt is unchanged.

## UI smoke suite results

`UITests/SmokeTests.swift` (target `CalUITests`, in the Cal scheme): 8 flows — onboarding skip; create, edit,
delete + Undo for an event and for a task; editing one occurrence of a repeating event (scope prompt); the icon
sheet; every Settings page; the month picker; task swipe (Tomorrow + Undo, swipe-to-done + Undo) and the context
menu — each run in English and Korean, light and dark. 2026-12-08: **32 / 32 passed**, no crash (each test also
asserts the app is still in the foreground at the end). Run:

```bash
xcodebuild test -project Cal.xcodeproj -scheme Cal -destination 'platform=iOS Simulator,name=<one simulator>' -only-testing:CalUITests
```
