# Calendar & Tasks — iOS build plan (v1)

Status (2026-12-08): v1 built and integrated; light mode in CalDesign/Tasks/Settings; now in the launch-readiness round (sessions: today-calendar, editor, release, data-settings). Korean screenshots: `docs/screens/ko/`.

Shared contract for every session working on this app. Read it fully before you start.
Visual + behavioural reference (open it in a browser, click through it): `prototype/app.html` (the v2 prototype; copy of `/Users/kibum/Documents/cal/app.html`).
Screen-by-screen states are also drawn at https://claude.ai/artifact/BXnysUr8GEn1qZ97Way3Ru (20 artboards).
Pre-launch findings and rationale: `launch-review.html`.

## Product decisions (settled — don't reopen)

- iPhone only, iOS 26.0+, portrait. Must work at 375 pt (iPhone SE) and 402 pt.
- Dark + light (Settings › Display › Appearance: System / Light / Dark; see `docs/light-mode.md`). Native **Liquid Glass** (`.glassEffect`, `GlassEffectContainer`) for the tab island, + button, corner buttons, Calendar top bar and the item sheet.
- Data: app-owned store in **SwiftData**, synced with **iCloud (CloudKit private DB)**. External calendars via **EventKit, read + write**. Tasks live only in our store.
- Account: none. **Sign in with Apple was dropped for v1** (owner, 2026-12-14); sync is the user's own iCloud. Settings › **Delete all data** erases the device and iCloud copies.
- Free app. No paywall, no purchases.
- Languages: English + Korean (String Catalog `Localizable.xcstrings`). Follow the system locale for 12/24 h, week start, date formats.
- Design rules from the owner: **the detail sheet IS the edit sheet** (no edit button; title typed in place; chips and the time line open pickers); **date and time pickers are big and sit directly on the sheet** (no quick-pick pills, no card around them); keep things minimal; **no row dividers anywhere**; tasks rows 52 pt; generous bottom padding on sheets.

## Architecture

```
cal/
  project.yml                 XcodeGen spec for the app target (owner: foundation/orchestrator)
  App/                        app target: @main, root shell, wiring (owner: foundation, later integration)
  Packages/CalKit/
    Package.swift             (owner: engine session)
    Sources/
      CalCore/                models, store protocol, date math, sample data, environment actions (owner: foundation)
      CalDesign/              tokens, fonts, icons, primitives, glass tab bar, toast (owner: foundation)
      CalData/                SwiftData + CloudKit store, EventKit bridge, notifications, prefs persistence (owner: data)
      CalEngine/              presentation-agnostic screen models: Today, Calendar, Tasks, Editor, Settings
                              (no SwiftUI; see docs/engine-api.md) (owner: engine)
      FeatureToday/           Today screen views (owner: today)
      FeatureCalendar/        Calendar screen + month picker views (owner: calendar)
      FeatureTasks/           Tasks screen views (owner: tasks)
      FeatureEditor/          the new/edit item sheet + all pickers, views (owner: editor)
      FeatureSettings/        Settings, account, onboarding views (owner: settings)
    Tests/<Target>Tests/      Swift Testing, one folder per target, owned with the target
                              (CalEngineTests: the screens' logic, no UI host)
```

Dependency rule: CalEngine → CalCore (never SwiftUI, CalDesign or CalData). Feature* → CalEngine + CalDesign + CalCore. CalData → CalCore. Only `App/` imports CalData and the features together. Features never import each other; they talk through CalCore environment actions.

Logic vs. views: everything a screen decides — what it shows, its words, what a tap does, which toasts and undos it offers — lives in CalEngine as `@Observable @MainActor` models or pure value types. A feature target holds only the SwiftUI views (layout, motion, haptics, gestures, colours) and binds to the engine; a redesign replaces the views without touching behaviour. Each feature re-exports CalEngine (`@_exported import CalEngine`), so `App/` keeps importing only the features. The engine asks views for side effects through `EngineEffects` (motion kind, haptic kind, toast).

### CalCore contract (foundation writes it; others consume it; change only by asking the orchestrator)

- `CalCategory` (id, name, colorToken, order). Default four: work/blue, personal/coral, home/lilac, health/green.
- `CalEvent` (id, title, start: Date, end: Date, isAllDay, categoryID, iconName: String?, iconIsAuto, alertOffsets: [TimeInterval], recurrence: Recurrence?, externalIdentifier: String? (EventKit), isReadOnly, doNotDisturb).
- `CalTask` (id, title, dueDay: Date? (start of day; nil = Someday), dueTime: DateComponents? (hour/minute), categoryID, isDone, doneAt, alertOffset, order).
- `Recurrence` enum (daily, weekdays, weekly, biweekly, monthly) + end rule.
- `protocol CalendarStore: Observable` (main-actor): `categories`, `events(on day: Date)`, `events(in: DateInterval)`, `tasks(on:)`, `overdueTasks(today:)`, `somedayTasks`, `save(_:)`, `delete(_:)` for both kinds, `toggleDone(_:)`, `undo` support via returning the previous value. `InMemoryStore` with the prototype's sample data (Jan 2026, "today" = Fri 23 Jan 2026 09:28 in previews; real `Date()` in the app).
- `Clock` (injectable `now`, `calendar` respecting user prefs) and `Prefs` (name, weekStart, hour24 override, defaultLength, defaultAlert, morningSummary, haptics).
- Formatting helpers: `relativeDayPhrase`, `timeRange`, `durationShort`, sentence pluralisation (EN + KO).
- `IconGuesser.guess(title:category:) -> String` — keyword table from the prototype (`KEYS` in `prototype/app.html`), EN + KO.
- Environment actions: `\.openEditor` (`EditorRequest`: new(kind, day, time) / edit(itemID)), `\.showToast` (`Toast(text, actionTitle, action, categoryID)`), `\.openSettings`.

### CalDesign contract (foundation)

Tokens straight from the prototype CSS: bg-6 #0A0A0B, bg #18181A, bg-3 #212124, bg-2 #2C2C30, bg-4 #3B3B40, text #F4F3EF, text-2 #9D9DA4, text-3 #85858C, text-muted (headline grey) #7C7C83, sun #F5D36C, blue #80ABF7, coral #F3937F, green #7FD19E, lilac #B79DF3, danger #FF6B61. Radii: card 28, sheet 48, chip 18 (36 pt tall), circle 44. Type: Pretendard for every language (variable font, OFL; bundled; owner decision 2026-12-14, replaced Wix Madefor) with system fallback; headline 28/36 semibold −0.02em; body 16/22; meta 13/18 (tabular digits for times). Icons: the prototype's SVG sprite (`<symbol id="i-…">`) ported as SwiftUI `Shape`s or SVG assets with stroke 1.8 at 24 pt (keep optical stroke ~1.6 pt at every size). Primitives: `Bead`, `RingBead`, `BeadRow`, `SentenceHeadline` building blocks, `Chip`, `CircleButton`, `Card`, `CategoryCap` (icon in tinted circle), `TaskRing`, `Toast`, `GlassIsland` tab bar + `AddButton` (sun-tinted glass) + `CornerGlassButton`, `Switch` style (sun when on).

## Working rules for every session

1. Edit only the folder(s) your brief names. The original foundation/feature sessions are archived: if your brief doesn't give you CalCore/CalDesign/Package.swift/project.yml/App, don't edit them — tell the orchestrator in your final report what change you need.
2. Build only your target, with your own derived data, so sessions don't collide:
   `xcodebuild -scheme <Target> -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/dd-<target> -quiet build` (run from `Packages/CalKit`).
   Tests: `xcodebuild test -scheme CalKit-Package -only-testing:<Target>Tests …` or your own scheme.
3. Errors in files you don't own: ignore them (another session may be mid-edit); don't fix them.
4. Swift 6, strict concurrency, main-actor default for UI targets. `@Observable`, no Combine. SwiftUI previews against `InMemoryStore`.
5. Git: the repo is `github.com/LAF-labs/cal` (branch `main`). Sessions never commit, push or switch branches; the orchestrator commits. Don't run `xcodegen` (foundation/integration only).
6. Finish with: what you built, what's stubbed, build/test status, and anything you need from another target.
7. Simulators: at most ONE per session, driven headless with `xcrun simctl` (no Simulator.app windows; screenshots via `simctl io <id> screenshot`). Boot only when needed, `simctl shutdown` right after each check, `simctl delete` it when your work is done. Never touch the iPhone 17 Pro (another project).
8. **Swift 6 runtime isolation.**
   - **Why the flag exists:** iOS 26 SwiftUI sometimes builds `ForEach` items on its `com.apple.SwiftUI.AsyncRenderer` thread during animations, for example the Calendar day sentence under the glass bar. Swift 6 inserts a runtime main-actor check into those item closures, so the app traps with EXC_BREAKPOINT in `_swift_task_checkIsolatedSwift`.
   - **Where it's set:** `-Xfrontend -disable-dynamic-actor-isolation` is on the UI targets only: CalDesign, the Feature* targets and the App target (`project.yml`). CalCore, CalData and CalEngine keep the runtime checks. The flag removes only the runtime trap; compile-time Swift 6 checking is unchanged.
   - **Rule for view code:** a `ForEach` or `@ViewBuilder` item closure may read only value data captured when `body` runs. It must not read stores, `@Observable` models, singletons or anything else that is only safe on the main thread. Compute the data in `body`, then hand it to the items.
   - **Existing pattern:** CalDesign's `SentenceCell.make` and `BeadCell.make`, and FeatureCalendar's `DaySentenceRung.make`, are nonisolated functions over plain-data models. Keep them.
   - **When to remove it:** remove the flag once Apple builds view items on the main thread again. To check, drop the flag and run `CalUITests` › `testRecurringEditThisEventOnly`, which taps through Calendar days and reproduced the trap, plus `CalDesignTests` › `SentenceHeadlineIsolationTests`. The crash looked like `~/Library/Logs/DiagnosticReports/Cal-2026-12-08-213107.ips`.

9. Heavy work goes through the shared lock: run every build, test, `tools/ci.sh` and simulator capture as `tools/heavy.sh <command>`. Only one heavy job runs on the machine at a time; the rest wait in line. Name simulators `Cal …`; the lock shuts them down after each job. Delete yours when your work is done. Don't keep watchers or servers running after you need them.
