# CalEngine API

CalEngine holds what each screen decides, without drawing anything: what the screen shows, its words, what a tap does, and which toasts and undos it offers. Views in `Feature*` bind to it.

- **Dependencies.** CalEngine depends on CalCore only. It never imports SwiftUI, CalDesign or CalData.
- **Concurrency.** Models are `@Observable` classes and are main-actor isolated by default (`uiTarget` settings).
- **Outputs** are value types (structs and enums), so a redesigned view can read them freely.
- **Exports.** Every feature re-exports it (`@_exported import CalEngine`), so `App/` and the feature tests see these types without a new import.

**The rule for a redesign.** Replace any SwiftUI view freely, but keep binding to the outputs and calling the intents listed here.

- **Engine (behaviour):** state, copy, intents, store writes, toasts, undo.
- **View (design):**
  - layout, fonts, colours
  - motion curves
  - haptics playback
  - gesture geometry (swipe distances, drag-to-reorder maths)
  - bead fitting, and the Calendar `DaySentence` style ladder

## Shared

| Type | What it is |
|---|---|
| `EngineEffects` | How a model asks for side effects. A view builds one from its environment. Tests use `.immediate(toasts:)`. |
| `EngineMotion` | `.toggle`, `.move`, `.reorder`. The view maps each kind to its own animation. |
| `EngineHaptic` | `.tap`, `.success`. The view plays it when the person has haptics on. |
| `Copy` / `clock.copy` | EN + KO by `clock.locale`. Called as `copy("English", "한국어")`. |
| `CalFormatter.eventRange(_:)` | Shared by Today and Calendar: "9:00 – 9:45 AM", with dates for multi-day events (TC-3). |
| `CalEvent.occurrenceKey` | A per-occurrence identity, so `ForEach` ids stay unique (TC-2). |

`EngineEffects` carries three members:
- `animate(motion, body)`
- `haptic(kind)`
- `showToast`

**Strings.** The editor catalog is `Resources/Localizable.xcstrings`, read through `L`. Tasks has its own table, `Resources/Tasks.xcstrings` (`table: "Tasks"`), read through `TasksCopy`. Today, Calendar and Settings write their copy inline, following `clock.locale`.

## Today (`FeatureToday` › `TodayContent`)

`TodayModel` is created with `TodayModel(expanded:)` and lives as `@State` in the view.

**State**
- `isExpanded`: the tasks card is open.
- `kept`: tasks ticked or moved this session. They stay on the card, struck through, until the day ends (TC-1).
- `selectedDay`: the week-strip day the headline is about (nil = today); cleared by a new day.

**Output:** `screen(now:store:clock:prefs:weather:) -> TodayScreen`, a value struct:
- `today`, `selectedDay`, `nowMinute`, `dayMinutes`, `copy`
- `headline: TodayHeadline` for the selected day: weather plus the number of events, no name, no tasks
  (rules and phrase bank: docs/weather-copy.md), which has:
  - `forecast: DayForecast?` (from `TodayWeather.context(for:now:clock:)`, a `WeatherContext` with the day
    before's high and first-snow flag). No events: `TodayCopy.weatherFull` ("오후에 비 소식이 있어요. 우산 챙기세요. /
    최고 7° · 최저 3°"); with events: `weatherShort` + line break + `eventsLine` ("오후에 비 소식이 있어요. / ▬ 일정 2개
    있어요.", 3+ "▬ 일정 4개, 바쁜 하루예요."); without a forecast `scheduleLine` ("오늘은 ▬ 일정 2개 있어요.")
  - `icon`: `.weather(WeatherWord)`, or `.sun` / `.moon` on today's schedule line, nil for other days
  - `events`, `openTasks`; `groups` for bead slots, `countPiece(_:)`, `spoken`, `showsWeatherCredit`
  - `maxMarks = 6`. All-day events count (TC-4).
- `week: [TodayWeekDay]`, one per day: `day`, `weekdayShort`, `number`, `isToday`, `isPast`, `isSelected`, `events`, `spokenLabel`.
- `weatherCredit: WeatherCredit?`: the Apple Weather mark URLs and legal link, while the headline shows weather.
- `schedule: TodaySchedule`:
  - `chips` for all-day and multi-day events, each with `spokenLabel` and `hint`
  - `timeline: TimelineLayout?`, which has:
    - lanes, with a "+N" overflow past three lanes (TC-6)
    - capped heights for long events (TC-3)
    - `EventPhase`
  - `emptyText`
- `tasks: TodayTasksCard?`:
  - `late` / `today` rows. Each row has `isLate`, `timeLabel`, `ringLabel`, `spokenLabel` and `isFolded`.
  - `showsMoveAll`, `showsTodayLabel`, `extra`, `moreTitle`, `moreValue`
  - `visibleLimit = 3`

`TodayEventText(item:nowMinute:copy:)` gives the per-capsule words: `phase`, `meta`, `spoken`, `hint`, `isShort`.

**Intents**

| Intent | What it does |
|---|---|
| `startSession(day:now:calendar:)` | Call on appear and on day change. A new calendar date starts a fresh card; a time-zone change on the same date doesn't (EL-18). |
| `toggle(_:today:store:clock:effects:)` | Ticks a task with `.toggle` motion and a tap haptic. An overdue task also gets a Done toast with Undo (TC-1). |
| `moveLateToToday(today:store:clock:effects:)` | Moves the open overdue tasks to today (date only), with one Undo. |
| `toggleExpanded() -> Bool` | Opens or closes the card and returns the new state. |
| `tapDay(_:today:calendar:)` | Week strip: picks the day (in any week) for the headline. A tap on the picked day changes nothing; the strip never opens Calendar (owner, 2026-12-15). |
| `showWeek(_:)` | The strip paged to another week (`weekOffset`, weeks from this week, clamped to `weekRange`). The picked day stays picked. `TodayWeekDay.week(offset:…)` builds any page's seven days; `TodayWeekDay.weekLabel` names it for VoiceOver ("This week", else its dates). |
| `backToToday()` | Today tab re-selected: this week, today picked. A new day (`startSession`) does the same. |

**Weather** (`Today/TodayWeather.swift`): `DayForecast` (calendar date, `Sky`, high/low °C, precipitation chance and
type) and its `word: WeatherWord` (`clear` 맑아요 · `cloudy` 흐려요 · `rain` 비 와요 · `snow` 눈 와요 · `cold` 추워요 ·
`hot` 더워요): snow, then rain when the chance is ≥ 40 %, then cold (high ≤ 3 °C or low ≤ −6 °C) or hot (high ≥ 30 °C),
then the sky. Relative day words: 오늘/내일/모레/N일 (M월 N일 past a week); today/tomorrow/on Sunday/on Feb 1.
`TodayWeather` (`@Observable`, one per app, `\.todayWeather` in FeatureToday) reads `ForecastSource.permission()`
(`LocationPermission` notAsked/allowed/denied) and, when allowed, starts from `ForecastSource.saved()`
and `refresh(now:clock:)` fetches in the background when the snapshot is from another day, older than an hour or
missing (10 min back-off after a failure or a "no"; a "no" drops the saved forecast). Snapshots older than 12 h
aren't shown. `ForecastSource` is implemented by `CalWeather.LiveForecastSource` (WeatherKit + When-In-Use
location, rounded to ~1 km, never saved) and by `FixedForecastSource` (tests, previews, `-useSampleData`;
`-mockLocation notAsked|denied`). `fetch()` never prompts (throws `.notAsked`); only `requestLocation(now:clock:)`
does, from Today's one-time button (`TodayScreen.asksForLocation`, also needs `Prefs.showWeather`) or Settings ›
Weather (`SettingsServices.locationPermission` / `requestLocation`, `WeatherSettings`). `checkPermission()` runs
on return to the app. `Prefs.temperatureUnit` → `Clock.fahrenheit` → `TodayCopy.degrees`.

`TodayActions` (`lateTasks`, `isOverdue`, `moveToToday`, `restore`) holds the rules behind the card, as pure functions. `lateTasks(today:kept:in:calendar:)` also keeps every overdue task ticked off *today* (by `doneAt`), so the struck-through rows survive the model being recreated (EL-4); the screen uses it, and today's ticked tasks stay by the same rule.

## Calendar (`FeatureCalendar` › `CalendarView`, `MonthGrid`, `DayAgendaView`, `CalendarBar`, `MonthPicker`)

`CalendarModel` is created with `CalendarModel(pickerOpen:)` and lives as `@State`. The selected day stays the view's binding, so Today's week strip can set it.

**State:** `shownMonth`, `isPickerOpen`, `pickerYear`, and `drawnToday` (read it in `body` so the ring follows midnight).

**Queries:** `month(selection:clock:)`, `isTodaySelected(_:clock:)`.

**Intents** return a `CalendarMove?`, either `.select(day)` or `.page(month:select:direction:)`. The view runs it: the disc slides within a month, and a page swaps the grid. A view must call `model.apply(move)` for a page, then set the selection.

| Intent | What it does |
|---|---|
| `select(_:selection:clock:)` | Selects a day; another month pages there first. |
| `step(days:selection:clock:)` | Arrow keys. |
| `page(_:selection:clock:)` | Next or previous month. Selects today if it's in that month, else the 1st. Stays on the month at the ends of `MonthPickerModel.years`. |
| `canPage(_:selection:clock:)` | Whether paging that way stays within `MonthPickerModel.years` (EL-15c). |
| `announcement(for:clock:)` | The VoiceOver month title after a page. |
| `goToday(selection:clock:)` | Closes the picker and goes to today. |
| `pick(year:month:selection:clock:)` | Pages to the picked month and closes the picker. |
| `setPicker(_:selection:clock:) -> Bool` | Opening shows the year on screen. |
| `selectionChanged(to:clock:)` | The selection was set from outside. |
| `dayMayHaveChanged(selection:clock:)` | Call on appear and on significant time change. |
| `CalendarModel.selection(after:)` | The day a move selects. |

**Outputs**

| Type | What it gives |
|---|---|
| `MonthData(month:clock:store:)` | The month's events and tasks per grid cell from one store query. Also `agenda(for:)`, `busyDays`, and `dayCells(selection:clock:) -> [CalendarDayCell]`. |
| `CalendarDayCell` | `day`, `number`, `isInMonth`, `isToday`, `isPast`, `isSelected`, `events` (for beads), `spokenLabel`, `spokenValue`. |
| `DayAgenda(day:store:)` | All-day, multi-day and timed events, plus the day's tasks; `busy`, `pending`. |
| `DaySentencePlan(agenda:clock:)` | The selected day's sentence parts: `dayLine`, `emptyLine`, `events` + `eventsText`, `andWord`, `pendingTasks` + `tasksText`. The view picks the type style that fits. |
| `AgendaEventRow(event:category:clock:)` | `id` (per occurrence), `meta`, `spokenLabel`, `hint`, `request`. |
| `AgendaTaskRow(task:day:category:clock:)` | `time`, `isLate`, `ringLabel`, `spokenLabel`, `hint`, `request`. Its toggle is `AgendaTaskRow.toggle(_:store:clock:effects:)`; ticking an overdue task gives the Done toast with Undo (EL-15a). |
| `MonthTitle` / `clock.monthTitle(_:)` | `primary`, `secondary`, `yearFirst`, `spoken`. |
| `MonthPickerModel(shownMonth:year:clock:)` | 12 `Month` cells (`name`, `isOn`, `isNow`, `spoken`), `yearText`, `canGoBack`, `canGoForward`, `years = 1900...2300`, `step(_:by:)`. |
| `CalendarCopy` / `DayLoad` | The words of the day sentence (EN particles, KO 은/는). |

## Tasks (`FeatureTasks` › `TasksView`, `TasksContent`, `TaskRow`, `DatePickSheet`)

`TasksScreenModel` is created with `TasksScreenModel(filter:openSwipe:)` and lives as `@State`.

**State**
- `filter`: a category id, or nil for All.
- `openSwipe`: `OpenSwipe(id, edge: .leading / .trailing)`.
- `datePickTask`: the task whose sheet is up.
- `settling`: a ticked row keeps its place for `settleDelay` (0.8 s), then sinks.

**Output:** `screen(store:clock:firstName:) -> TasksScreen`, a value struct:
- `list: TaskList`: the sections, plus `todayDone` / `todayToGo` for the headline beads (D-11).
- `headline: TasksHeadlineCopy`: `greeting`, `doneText`, `toGoText`, `spoken`.
- `sections: [Section]`. Each has `group: TaskGroup`, `title`, `detail` (the short day or the count), `isLate` and `rows`. Each row has:
  - `task`, `categoryName`
  - `dueLabel`, `isLate`
  - `canMoveToTomorrow`
  - `openEdge`, `otherRowOpen`
  - `ringLabel`, `bodyLabel`
- `empty: EmptyState?`: `title`, `detail`, naming the filter.

Pure helpers: `TaskList.make(...)`, `TasksScreenModel.dueLabel / sectionDetail / shortDay / emptyState`, `ToastCopy.fill`.

**Writes** go through `Context(store:clock:effects:)`. They use `.reorder` motion, and each one gives an Undo toast:

| Intent | What it does |
|---|---|
| `toggleDone` | Ticks or unticks the task. |
| `moveToTomorrow` | Moves the task to tomorrow. |
| `move(_:to:)` | Moves the task to a day, or to Someday with nil. |
| `duplicate` | Copies the task. |
| `delete` | Deletes the task. |

**Screen intents**

| Intent | What it does |
|---|---|
| `setFilter(_:effects:)` | Closes the swipe and regroups. |
| `categoriesChanged(_:)` | Drops a filter whose category was deleted. |
| `edit(_:) -> EditorRequest` | Closes the swipe. Pass the result to `\.openEditor`. |
| `pickDate(_:)` | Raises the "Pick a date…" sheet. |
| `picked(_:for:in:)` | Closes the sheet and moves the task (D-13). The sheet confirms "today" for a Someday task. |
| `closesOtherRow(_:for:)`, `setOpen(_:for:)`, `closeSwipe()` | Swipe state. |
| `clearSettle`, `settleAll` | Settling. |

`TasksCopy` gives the screen's fixed words: chips, menu, swipe and accessibility labels, and `moveTitle(_:)`.

**D-22.** The sections follow `clock.today`. The view redraws on `significantTimeChangeNotification`.

## Editor (`FeatureEditor` › `EditorSheet`, `PresentedEditor`, `ConfirmPanel`, panels)

`EditorModel(request:store:clock:prefs:)` is one open sheet.

**Draft:** `draft: EditorDraft`, a pure state machine:
- `setTitle`, `setStart`, `setEnd`, `setAllDay`, `setHasTime`, `toggleNoDate`, `setDay`
- `setCategory`, `setIcon`, `setAutoIcon`
- `convert(to:)` to switch kind
- `setRepeat`, `setRepeatEnd`, `toggleDone`
- `makeEvent`, `makeTask`
- `source: EventSource?`: the stored event as the sheet opened it. `makeEvent` starts from it and takes from the sheet only what changed (time, title, alerts, repeat) plus category and icon, so details Cal doesn't edit (location, notes, URL, time zone, availability, attendees, a repeat it can't express) and the exact stored times survive (EL-1). `recurrenceIsReadOnly`, `repeats`, `keepingOnlyCalFields()`.
- `timedAlert`: the alert put back when All-day is turned off again (EL-12).

**Draft views:** `form` doesn't track the title, and `title` is just the title.

**Flags**
- `isDirty`, `canSave`, `isReadOnly`, `isEditing`, `isRecurring`, `isMissing`
- `isRecurring` is also true for a series whose rule Cal can't express (`recurrenceIsReadOnly`): it gets the scope prompts (EL-2). `canEditRepeat` is false for it; the repeat chip reads "Custom repeat".
- A read-only calendar's event can change only its category and icon (Cal's own metadata, never EventKit): `canOpen(_:)` says which chips open, and `canSave` turns on once one of them changed (EL-1).
- Invitations (`CalEvent.isInvitation`: an EventKit event organized by someone else): `isInvitation`, and `isLocked` (= `isReadOnly || isInvitation`). On an invitation, only the alerts, category and icon change: `canOpen` allows `.alert` and `.category`, and `EditorDraft.keepingEditableFields()` puts the organizer's fields back before the dirty check and the write. The store would refuse those fields with `DataError.invitationReadOnly`. Delete asks first: `Prompt.invitationDelete` for a single event; a series gets the scope prompt with the invitation copy. Removing an invitation may tell the organizer you declined. Its header shows "Invitation" in place of the Event/Task switch.
- `stillExists()`: checked by every write. An item deleted elsewhere sets `isMissing`, writes nothing and closes with "This item no longer exists" (EL-10).
- `isFinished`, `isAskingPermission`

**Panels:** `panel` (`.date/.time/.category/.alert/.recurrence`), `timeField`, `shownMonth`, `isIconSheetOpen`, and the intents `toggle(_:)`, `closePanelSoon(_:)`, `showMonth(_:)`.

**Words**
- `sheetLabel`, `saveLabel` (no when line under the title: the date and time chips carry them, owner 2026-12-14)
- `dateChip`, `timeChip`, `alertChip`, `repeatChip`
- `alertOptions` / `alertOptionLabel`, `repeatOptions` / `repeatOptionLabel`
- `alertNote`
- `showsTimeChip`, `showsAlertChip`, `showsRepeatChip`
- `showsNotificationsOff` (E-3)
- `dayTrack` (the well's mini timeline: `TrackBar`s + range; nil for tasks and all-day events; the hint sentence was removed, owner 2026-12-14)
- `L` (the sheet's strings in the clock's language)

**Prompts**
- `prompt` (`.discard`, `.repeatSave`, `.repeatDelete`, `.repeatConvert`).
- `promptContent: EditorPromptContent?` gives the title, message and buttons. Each button has:
  - `action`: `.keepEditing`, `.discard`, `.scope(RecurrenceScope)` or `.cancel`
  - `emphasis`: `.first`, `.raised` or `.quiet`
  - `isDestructive`
- A rule change hides "This event only".
- Converting one occurrence to a task asks the scope (E-1).

**Intents.** These are the decisions; the sheet only dismisses.

| Intent | What it does |
|---|---|
| `requestClose() -> .close / .ask` | Asks before closing when there are changes. |
| `save(notifications:finish:)` | Asks the scope first for a repeating event. For the first save that schedules an alert, it waits for the notification prompt (E-6). `finish(toast)` closes the sheet. |
| `delete(finish:)` | Deletes, asking the scope first for a repeating event. |
| `choose(_:notifications:finish:) -> Bool` | A prompt button. Returns true when the sheet should close without writing (Discard). |
| `refreshNotifications(_:)` | Re-reads the notification permission. |
| `requestSave`, `requestDelete`, `commit(scope:)`, `remove(scope:)` | The underlying steps. They return toasts with exact series Undo: the Undo saves back exactly the value its own write returned, which the store restores by identity (EL-3). A failed edit returns no toast. |

**Panel data**
- `monthEvents(_:)`: up to three timed events per day, for the date panel's beads.
- `EditorTimeWheel.minuteValues(for:)`: the real minute is kept when it's off the 5-minute grid (E-8).
- `EditorDraft.allDayAlert`: the all-day alert is 9:00 the day before (E-5).

**Other types**
- `EditorNotifications` provides `.live` and `.none`. Its environment entry stays in FeatureEditor. A save that schedules an alert before the status was read (`.unknown`) reads it first, then asks (EL-16); `readsStatus` is false for `.none`.
- `IconCatalog` provides the icon groups, spoken names and search.

## Settings (`FeatureSettings` › `SettingsHome`, `CalendarsPage`, `CategoriesPage`, `OnboardingView`, `DeleteAccountPage`)

**Services and their enums**

`SettingsServices` holds the data-layer hooks the App injects; its environment entry stays in the feature:
- `syncStatus: SyncStatus`
- `calendarAccess: CalendarPermission`
- `calendars`, `hiddenCalendarIDs`, `setCalendarHidden`
- `defaultCalendarID` / `setDefaultCalendarID`, and `supportsDefaultCalendar`
- `notificationsAllowed` / `requestNotifications`
- `performAccountDeletion() -> AccountDeletionOutcome`
- `.placeholder` and `.preview(...)`

The enums:
- `SyncStatus`: off, restricted, syncing, upToDate, paused, offline, storageFull, needsSignIn, restartNeeded, storageUnavailable.
- `CalendarPermission`: notDetermined, fullAccess, writeOnly, denied, restricted.

**Other types**

| Type | What it is |
|---|---|
| `SettingsCalendar` | Carries `rgb`. The view turns it into a `Color`. |
| `SyncCopy` | `label`, `isProblem`, `explanation` for each `SyncStatus`. |
| `SettingsRoute` | The routes for the sub-pages. |
| `SettingsLinks` | The site URLs. |
| `SharedFile` | A file for the share sheet. |
| `OnboardingStore` | Whether onboarding is done (`settings.hasOnboarded` in UserDefaults) and the farewell message after Delete all data. Storage is `OnboardingStorage`: `MemoryOnboardingStorage` or UserDefaults. No Sign in with Apple (dropped for v1, 2026-12-14). |

**`SettingsHomeModel`**
- **State:** `notificationsDenied`, `showsDiagnostics`, `isExporting`, `exportedFile`.
- **Option lists:** `alertOptions`, `weekStartOptions`, `lengthOptions`.
- **Labels:**
  - `headline(firstName:copy:)`, `categoriesLabel`
  - `weekdayName`, `weekStartLabel`, `appearanceLabel`, `hourLabel`
  - `summarySubtitle`, `calendarsSummary`
  - `version`
- **Notice:** `showsNotificationsNotice(_:)`.
- **Intents:** `checkNotifications`, `setMorningSummary` (asks permission when turned on), `exportDiagnostics`, `revealDiagnostics`.
- **Name:** `commitName`, `cleanName` and `nameLimit = 24` (D-12); the engine caps every name it writes, onboarding's too (EL-11).

**`CalendarsPageModel`**
- `content(for:)` returns `.list`, `.ask`, `.openSettings(permission)` or `.restricted`.
- `sources`, `destinations`, `requestAccess`, `isAsking` (a second tap while asking does nothing, EL-14).

**`CategoryEditing(store:clock:)`**
- Limits: `limit`, `canAdd`, `canDelete`, `freeColors`.
- Writes: `add` / `addNew`, `rename`, `recolor`, `reorder`.
- Ordering: `displayed(order:)`, `moving(_:by:in:)`.
- Delete: `itemCount`, `deletePrompt(_:) -> CategoryDeletePrompt`, and `deleteWithUndo(_:moveItemsTo:effects:)`, which uses `delete` and `restore` underneath.
- `colorName`.

**`OnboardingModel`**
- **State:** `step: OnboardingStep` (intro, views, calendars, finish), `forward`, `calendars: OnboardingCalendars`.
- **Intents:** `aim(at:)` / `go(to:)`, `appear`, `connectCalendars`, `setNotifications(_:prefsStore:services:)`.
- **Copy:** `notificationsSubtitle`, `calendarsResult(_:count:copy:)`. No name step and no Sign in with Apple step (dropped for v1, 2026-12-14).

**`DeleteAccountModel`** (Settings › Delete all data; the type keeps its old name)
- `isDeleting`, `iCloudNote(_:copy:)`, `farewell(_:copy:)`.
- `delete(services:prefsStore:onboarding:clock:showToast:onDeleted:)` resets the prefs and onboarding (EL-15b) and hands the farewell to the welcome screen. A failure shows a toast and allows a retry.

## Tests

`Tests/CalEngineTests` runs the logic with no UI host. It takes 0.4 s on a simulator; use scheme `CalEngineTests-local`, or the package scheme.

`Tests/EngineIntegrationTests` (CalEngine + CalData) drives `EditorModel` through the real `LiveStore` into a span-aware fake EventKit (`SpanFakeCalendarSource`), in Seoul time: what the editor sends is what lands in the user's calendars (engine QA EL-1, EL-2, EL-3). `Tests/CalEngineTests/EngineQAFixTests.swift` has one regression test per EL-* item.

QA coverage, by ID:

| ID | Where it's tested |
|---|---|
| TC-1 | `TodayModelTests`, `TodayQATests` |
| TC-2 | Occurrence keys and agenda rows |
| TC-3 | Timeline and `eventRange` |
| TC-4 | The headline |
| TC-6 | Lanes and overflow |
| E-1 | `EditorQATests`, `EditorFlowTests` (also E-3, E-5 to E-8) |
| D-11 | `TasksTests`, `TasksScreenTests` (also D-13, D-22) |
| D-12 | `SettingsModelTests` (also D-18, D-19 and the engine side of D-25) |
| EL-1 to EL-3 | `EngineIntegrationTests` (editor → LiveStore → fake EventKit), `EngineQAFixTests`, `SeriesUndoTests` |
| Invitations (DS follow-up) | `EngineIntegrationTests` › `invitation…`, `deletingAnInvitation…`, `deletingARepeatingInvitation…` |
| EL-4 to EL-18 | `EngineQAFixTests` (EL-7's SwiftUI half by trace) |

View-only items stay in the feature tests:
- TC-5: row height
- E-4: chip fill
- E-9: `EditorHost`
- D-23, D-24, D-26, D-27, D-28: drawing

Data-layer items are tested in CalCore and CalData: D-1 to D-10, D-14 to D-17, D-20 and D-21.
