# Foundation hand-over — CalCore + CalDesign public API (2026-12-07)

Status: app `Cal` builds for iPhone 17 sim and launches; all 8 package schemes build with no warnings;
`CalKit-Package` tests pass (CalCore 28, CalDesign 5, one smoke test per other target).
Source of truth is the code in `Packages/CalKit/Sources/{CalCore,CalDesign}`; this is the map.

## How to build / where things go
- Package: `Packages/CalKit`, tools 6.2, iOS 26, `defaultLocalization: "en"`.
  - CalCore, CalData: approachable concurrency, **not** main-actor by default (models are Sendable values).
  - CalDesign + Feature*: `.defaultIsolation(MainActor.self)` + approachable concurrency.
  - Upcoming features on all targets: `NonisolatedNonsendingByDefault`, `InferIsolatedConformances`.
- Each Feature* target has `Resources/Localizable.xcstrings` (en + ko). Look strings up with
  `String(localized: "…", bundle: .module)` / `Text("…", bundle: .module)`. Own your catalog; never edit another target's.
- App strings: `App/Localizable.xcstrings`. Product: bundle id `com.laflabs.cal`, iPhone only, portrait, dark.
- Info.plist has `NSCalendarsFullAccessUsageDescription` / `NSCalendarsWriteOnlyAccessUsageDescription`.
  Entitlements (iCloud CloudKit `iCloud.com.laflabs.cal`, Sign in with Apple) are wired but no team is set.
- Fonts: Wix Madefor NOT bundled yet (not downloaded). `CalFont` falls back to SF with the same sizes/weights.
  Drop static OTF/TTF + OFL.txt into `Sources/CalDesign/Resources/Fonts/` and it just works (`CalFonts.register()` runs at launch).
- Build a scheme: `xcodebuild -scheme <Target> -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/dd-<target> -quiet build`
  (from `Packages/CalKit`). App: `xcodebuild -project Cal.xcodeproj -scheme Cal -derivedDataPath .build/dd-app …`.

## App shell (App/, foundation + integration)
- **Data:** `CalApp` builds `CalDataStack(prefsStore:)` and injects `data.store` (LiveStore) as `\.calendarStore` and
  `data.store.clock` as `\.clock`; `scenePhase == .active` → `data.becameActive()`. Launch argument `-useSampleData`
  (off in the Cal scheme; tick it for screenshots) swaps in `InMemoryStore` around today, name "Noor", no CalData at all.
- **Sample mode titles:** `InMemoryStore(clock:sample:localizedSample:)`. The app passes `localizedSample: true`, so in a Korean
  locale the sample events/tasks get Korean titles (icons stay the English-title guesses). Default false (tests unchanged).
- **Gear:** lives in Today's scroll content (FeatureToday's TodayContent overlays it on the headline); the shell no longer floats it.
- **Errors:** LiveStore `onError` → toast (`StoreErrorBridge` in RootView).
- **Notifications:** `NotificationRouter` is the `UNUserNotificationCenter` delegate: banners in the foreground, taps on
  `userInfo["item"] = "event:<uuid>" | "task:<uuid>"` open the editor.
- **Entitlements/Info.plist:** iCloud CloudKit `iCloud.com.laflabs.cal`, KVS, `aps-environment`, SIWA; `UIBackgroundModes`
  remote-notification; calendar usage strings EN in project.yml, KO in `App/InfoPlist.xcstrings`.
- `RootView`: tabs Today/Calendar/Tasks under `GlassDock`; gear `CornerGlassButton` top-right on Today;
  Settings (`SettingsView(onClose:)` from FeatureSettings, its own back button) slides in over the tabs; `.toastHost()`;
  `.itemEditorSheet`. Root modifiers: `.environment(\.settingsServices, .live(data))` (App/SettingsServices+Live.swift;
  `.preview()` in sample mode), `.environment(account)` + `.onboarding(account)` (`AccountStore`), and
  `account.refreshCredentialState()` on launch and on every `scenePhase == .active`.
- Installs `\.openEditor`, `\.openSettings`, `\.showToast` (via toastHost). Injects `\.calendarStore` (InMemoryStore around
  the real today), `\.prefsStore`, `\.clock` (= `.live(prefs:)`).
- Scroll content gets `.safeAreaPadding(.bottom, 118 − safeBottom)` so it clears the island; the island sits 26 pt
  from the screen bottom. Screens start at the safe-area top (= 62 pt on iPhone 17 Pro, the prototype's top).
- Calendar's selected day lives in `RootView` (`@State selectedDay`) and is handed to the Calendar screen as a
  `Binding<Date>` (integrated: `CalendarView(selection:scrollToTop:)` from FeatureCalendar). FeatureCalendar's root view should take
  `selectedDay: Binding<Date>` so `\.showDay` and the + button (new items land on the selected day on that tab) stay in sync.
- Integrated: `TodayView(scrollToTop:)`, `CalendarView(selection:scrollToTop:)`, `.itemEditorSheet($editor, transition: editorZoom)`
  (attached inside `.toastHost` so editor toasts work), `TasksView`, `SettingsView(onClose:)`. No placeholders left.
  The + button opens `.new(kind: tasks tab ? .task : .event, day: Calendar tab ? selectedDay : today, time: nil)`.

## CalCore
### Models (all `Codable, Hashable, Sendable`)
```swift
enum CategoryColor: String, CaseIterable { case blue, coral, lilac, green, teal, pink, amber, slate }
  // unknown raw values decode as .blue; CategoryColor.decoding(_ raw: String?) does the same for stored strings
struct CategoryDeletion: Sendable { var category: CalCategory; var tasks: [CalTask]; var events: [CalEvent] }  // previous values
struct CalCategory: Identifiable { typealias ID = String
  var id: ID; var name: String; var colorToken: CategoryColor; var order: Int
  init(id: ID = UUID().uuidString, name:, colorToken:, order:)
  static let workID/personalID/homeID/healthID: ID   // "work", "personal", "home", "health"
  static let work, personal, home, health: CalCategory; static let defaults: [CalCategory]
  func localizedName(locale: Locale = .current) -> String   // KO for untouched built-ins
}
enum RecurrenceFrequency: String, CaseIterable { case daily, weekdays, weekly, biweekly, monthly }
enum RecurrenceEnd { case never, on(Date), afterOccurrences(Int) }
struct Recurrence { var frequency; var end; init(_ frequency:, end: = .never) }
enum ItemKind: String, CaseIterable { case event, task }
enum RecurrenceScope: String, CaseIterable { case thisEvent, futureEvents, allEvents }
enum ItemID { case event(UUID), task(UUID); var kind: ItemKind; var uuid: UUID }
struct CalEvent: Identifiable {
  var id: UUID; title: String; start: Date; end: Date (exclusive); isAllDay: Bool; categoryID: CalCategory.ID
  var iconName: String?; iconIsAuto: Bool; alertOffsets: [TimeInterval] (seconds before start; [] = none)
  var recurrence: Recurrence?; externalIdentifier: String? (EventKit); isReadOnly: Bool; doNotDisturb: Bool
  var itemID: ItemID; var duration: TimeInterval; var resolvedIconName: String  // picked icon or IconGuesser
}
struct CalTask: Identifiable {
  var id: UUID; title; dueDay: Date? (start of day; nil = Someday); dueTime: DateComponents? (hour/minute)
  var categoryID; isDone: Bool; doneAt: Date?; alertOffset: TimeInterval? (needs dueTime); order: Double
  var itemID: ItemID; var isSomeday: Bool; var dueMinutes: Int?; func dueDate(in: Calendar) -> Date?
}
```
### Store
```swift
@MainActor protocol CalendarStore: AnyObject, Observable {
  var categories: [CalCategory] { get }; var tasks: [CalTask] { get }  // all tasks
  func events(in: DateInterval) -> [CalEvent]; func events(on day: Date) -> [CalEvent]
  func tasks(on day: Date) -> [CalTask]; func overdueTasks(today: Date) -> [CalTask]; var somedayTasks: [CalTask] { get }
  func event(id: UUID) -> CalEvent?; func task(id: UUID) -> CalTask?   // event(id:) = series' FIRST occurrence
  func occurrence(id: UUID, start: Date) -> CalEvent?   // the tapped occurrence (own start/end); default: events(in: ±7 d),
                                                         // exact start, else same day. LiveStore has its own. Use it when
                                                         // EditorRequest.edit carries an occurrenceStart.
  @discardableResult func save(_: CalEvent) -> CalEvent?      // previous value; nil = was new (undo = delete)
  @discardableResult func save(_: CalTask) -> CalTask?
  @discardableResult func delete(_: CalEvent) -> CalEvent?    // deleted item (undo = save it)
  @discardableResult func delete(_: CalTask) -> CalTask?
  @discardableResult func toggleDone(_: CalTask) -> CalTask   // task before toggling (undo = save it)
  @discardableResult func save(_: CalCategory) -> CalCategory?; @discardableResult func delete(_: CalCategory) -> CalCategory?
  // Requirements with default implementations (defaults = whole series / one-by-one saves):
  @discardableResult func save(_: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent?   // previous series value
  @discardableResult func delete(_: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent?
  @discardableResult func moveOverdue(to today: Date) -> [CalTask]   // previous values (undo = save each)
  @discardableResult func undoLastSeriesEdit() -> Bool   // exact undo of the last scoped series edit; default false
  func itemCount(inCategory id: CalCategory.ID) -> Int   // default: tasks + events within ±2 years
  @discardableResult func deleteCategory(_: CalCategory, moveItemsTo target: CalCategory.ID) -> CategoryDeletion?
      // default: re-save items (±2 years) with target, then delete(category); nil if same/missing target or last category
}
extension CalendarStore { func category(id:) -> CalCategory?; func category(for: CalCategory.ID) -> CalCategory /*falls back*/; func eventsOrTasksExist(on:) -> Bool }
enum CalSort { static func events(_:_:) -> Bool; tasksInDay; tasksByDue   // ordering every store keeps
  tasksForDisplay }  // for task lists: open before done → due day (Someday last) → due time (untimed last) → order → title
@MainActor @Observable final class InMemoryStore: CalendarStore {
  nonisolated init(clock: Clock = .preview, sample: Bool = true)   // prototype data around clock.now()
  nonisolated init(categories:, events:, tasks:, calendar:)
  static func preview() -> InMemoryStore; nonisolated static let placeholder; var events: [CalEvent]; let calendar: Calendar
}
enum SampleData { static let timeZone /*UTC*/; static let previewNow /*Fri 23 Jan 2026 09:28*/; static func events(anchor:calendar:defaultAlert:daysBefore:daysAfter:); static func tasks(anchor:calendar:) }
```
Ordering: events all-day first, then start, then end. tasks(on:) by order. Recurrence is metadata in InMemoryStore (sample events are concrete per day); CalData must expand series in `events(in:)`.

### Clock, Prefs
```swift
struct Prefs { var name: String; weekStart: Int? (1=Sun…7=Sat, nil=locale); hour24: Bool? (nil=locale)
  var defaultLength: TimeInterval = 3600; defaultAlert: TimeInterval? = 900; morningSummary = true; haptics = true
  static let preview /*Noor, Monday, 24h*/; var firstName: String? }
@MainActor @Observable final class PrefsStore { var prefs: Prefs; var onChange: ((Prefs) -> Void)? /*CalData persists*/; nonisolated init(_:) ; nonisolated static let placeholder }
struct Clock: Sendable { var now: @Sendable () -> Date; var calendar: Calendar; var locale: Locale; var hour24: Bool
  init(now:prefs:locale:timeZone:); static func live(prefs:) ; static let preview, previewKorean; static func fixed(at:prefs:locale:timeZone:)
  var today; func startOfDay(_:); day(_:plus:); daysBetween(_:_:); isSameDay; dayInterval(_:); startOfWeek(_:); week(containing:) -> [Date]
  func startOfMonth; month(_:plus:); monthInterval; monthGrid(_:) -> [(day: Date, isInMonth: Bool)] (whole weeks)
  func orderedWeekdaySymbols(_ style: .veryShort/.short/.full) -> [String]; minutesIntoDay(_:); date(on:minutes:); nextHalfHour()
  var format: CalFormatter }
```
### Formatting (EN + KO) — `clock.format`
```swift
enum CalLanguage { case english, korean; init(_ locale:) }; enum CountNoun { case event, task }
enum Greeting { case stillUp, morning, afternoon, evening; init(minutes:) }
struct CalFormatter: Sendable { calendar; locale; hour24; language; init(clock:); init(calendar:locale:hour24:)
  time(_ date) "9:28" / "9:28 AM" / "오전 9:28"; time(minutes:); timeRange(_:_:) "9:00 – 9:45 AM" / "오전 9:00 – 9:45"
  durationShort "1h 30m"/"1시간 30분"; durationWords "2 hrs 30 min"
  relativeDayPhrase(_:today:) "today"/"tomorrow"/"yesterday"/"on Monday"/"on Fri, Jan 30" · "오늘"/"내일"/"월요일"/"1월 30일 (금)"
  relativeDayName "Today"/"Tomorrow"/"Friday"; weekdayName; weekdayShort; shortDate(_:today:) (year only if different)
  dayMonth "Jan 23"/"1월 23일"; monthName; monthShort; year; lateLabel(_:today:) "Yesterday"/"Jan 22"
  count(_:_:) "3 events"/"일정 3개"; greeting(_:name:) "Good morning, Noor." / "Noor님, 좋은 아침이에요."
  alertLabel(_:isTask:) "No alert"/"At start"/"At time"/"15 min before"/"1 hour before"/"1 day before" · KO }
```
Composite sentences ("You have … and … today.") are each feature's copy (their own xcstrings); these helpers give the pieces.

### IconGuesser
`static func guess(title: String, category: CalCategory.ID?) -> String` (prototype KEYS, EN + KO, first match wins, then category icon, then "cal");
`static let pickable: [String]` (51, picker order); `categoryIcons`; `fallbackIcon`; `rules`.

### Environment (import CalCore)
```swift
\.calendarStore: any CalendarStore   \.clock: Clock   \.prefsStore: PrefsStore
\.openEditor: OpenEditorAction  → openEditor(.new(kind: .task, day: d, time: DateComponents(hour: 9, minute: 0))) / openEditor(.edit(event.itemID))
\.showToast: ShowToastAction    → showToast(Toast("Deleted “X”", actionTitle: "Undo", categoryID: cat) { store.save(old) })
Toast(_ text, subject: String? = nil, actionTitle:, categoryID:, action:)
  // text holds Toast.subjectToken ("%@") where the subject (an item title) goes; the toast truncates ONLY the
  // subject, so the verb stays visible: Toast(String(localized: "Deleted “%@”"), subject: title, actionTitle: "Undo")
  // KO convention: ‘%@’ + polite ending (‘%@’ 삭제했어요 / 완료했어요 / ‘%@’를 내일로 옮겼어요).
  // toast.fullText = text with subject filled in (VoiceOver, tests).
CalFormatter.objectParticle(_:) / subjectParticle(_:) / directionParticle(_:)  // 을/를, 이/가, 으로/로 for a KO word
  // e.g. "‘%@’" + CalFormatter.objectParticle(title) + " 내일로 옮겼어요"  → ‘치과 예약’을 / ‘리스본 항공권 예매’를
\.openSettings: OpenSettingsAction → openSettings()
\.showDay: ShowDayAction           → showDay(day)   // switches to Calendar with `day` selected
enum EditorRequest: Hashable, Identifiable { case new(kind: ItemKind, day: Date?, time: DateComponents?); case edit(ItemID, occurrenceStart: Date? = nil) }
// occurrenceStart = the tapped occurrence's original start for recurring events (occurrences share the series id)
struct Toast: Identifiable, Sendable { text; actionTitle: String?; action: (@MainActor @Sendable () -> Void)?; categoryID; init(_ text:, actionTitle:, categoryID:, action:) }
```

## CalDesign
- `CalColor`: bg6, bg, bg3, bg2, bg4, bg5, text, text2, text3, textMuted, ink (#19191B), sun, blue, coral, green, lilac,
  teal #6FCFD0, pink #F29BC4, amber #F2BC6B, slate #A3A9B8, danger; `mix(_:_:over:)` (CSS color-mix).
  `CategoryColor.color`, `CalCategory.color`, `Color(hex:opacity:)`.
- `CalRadius`: card 28, sheet 48, chip 18, row 14. `CalMetrics`: gutter 20, circle 44, chipHeight 36, taskRow 52, eventRow 64,
  islandHeight 58, islandBottom 26, islandGap 12, scrollBottomInset 118, toastBottom 96, headlineTop 62.
- Type: `CalTextStyle` .headline (Display 28/36 semibold −0.022em) .title (20/26) .title2 (22/28) .body (16/22 medium) .bodyStrong (16/22 semibold)
  .callout (15/20) .meta (13/18 medium, tabular) .metaStrong (13/18 semibold). `view.calFont(.body)`; `CalFont.font(.text|.display, size:, weight:)`;
  **Dynamic Type:** each style has `relativeTo` (headline→.title, title→.title3, body→.body, meta→.footnote…); `calFont(_:)` and
  `SentenceHeadline` scale size + line height automatically. `style.scaled(for: dynamicTypeSize)` gives the scaled style when you
  use `.font` directly (`style.font` alone is the fixed design size). Chips and toasts grow (min heights); the island caps at .xLarge.
  Non-text metrics (rows, caps, icons): use `@ScaledMetric` locally.
  `CalFont.uiFont(...)`; `CalFonts.register()`, `CalFonts.hasBrandFonts`.
- Icons: `CalIcon(_ name: String | CalIcon.Name, size: = 22, stroke: = 1.6)` (fixed optical stroke in pt, round caps, uses foregroundStyle);
  `CalIcon.allNames` (68), `CalIcon.exists(_:)`, `CalIcon.Name` (chrome icons), `CalIconShape(_ name)` (stroked Shape, for trims).
- Beads: `Bead(color:length:thickness:)`, `RingBead(color:isFilled:diameter:lineWidth:)`, `BeadScale` .mini (5 tall, 5/9/14) .headline (10, 10/15/26) .agenda (10, 10/18/28)
  with `length(minutes:)` / `length(for: CalEvent)`; `BeadMark(id:color:kind: .bar(length:) | .ring(filled:))`, `BeadMark.event(_:color:scale:)`, `BeadMark.task(_:color:)`;
  `BeadRow(_ marks:, scale:)` (animated inserts/removals).
- `SentenceHeadline(_ tokens: [SentenceToken], style: = .headline)` (+ `custom:` builder for `.custom(id:)`).
  `SentenceToken`: `.words(String, SentenceTone = .primary)`, `.beads([BeadMark], BeadScale = .headline)`, `.icon(name, color, size: 27)`, `.custom(id:)`, `.lineBreak`, `.phrase([…])` (no wrap inside).
  `SentenceTone`: .primary, .muted (#7C7C83), .secondary (#9D9DA4). Wraps word by word, fixed 36 pt lines, beads 2 pt before / 9 pt after. VoiceOver reads only the words.
- `Card(padding: = 6/20/6/20) { … }` (VStack spacing 0 inside; no dividers), `.cardBackground(_:radius:)`.
- `Chip(_ title, icon:, dot:, isOn:, isMuted:, style: .filter | .prop | .solid)` — put inside a `Button`, `.buttonStyle(.calPress)`.
- `CircleButton(_ icon, style: .neutral | .go, label:, action:)` (44 pt; disabled → 45 %).
- `CategoryCap(icon:color:width: 40, height: 40, iconSize: 20, state: .idle | .done | .now(progress:))`.
- `TaskRing(color:isDone:)` (22 pt, animated check) and `TaskRingButton(color:isDone:title:action:)` (44 pt target).
- `CalPressStyle(scale:)` / `.calPress`; `CalSwitchStyle` / `.toggleStyle(.calSwitch)` (native switch, sun tint).
- `ScreenBackground(glow:)` (Today's sun glow), `BottomFade()` (104 pt).
- Glass: `GlassIsland(selection:items:onReselect:)`, `GlassIslandItem(id:icon:title:)`, `AddButton(label:action:)` (58 pt sun glass),
  `CornerGlassButton(_ icon, label:, action:)` (44 pt), `GlassDock(selection:items:addLabel:onAdd:onReselect:)` (island + add in one GlassEffectContainer).
- Toast: `view.toastHost(bottom: = 96)` installs `\.showToast`; `ToastView(_:dotColor:onAction:)`. One at a time, 4.8 s, VoiceOver announcement.
- Editor zoom transition: `\.editorTransitionNamespace: Namespace.ID?` (App injects its `@Namespace`),
  `view.editorTransitionSource(_ id:)` (no-op without a namespace), `EditorTransition.addSourceID` ("editor-add", already on the
  dock's + button) and `EditorTransition.sourceID(for: EditorRequest)`. Rows mark themselves with
  `.editorTransitionSource(EditorTransition.sourceID(for: request))` built from the SAME request passed to openEditor
  (the id includes occurrenceStart); the sheet uses `.navigationTransition(.zoom(sourceID: EditorTransition.sourceID(for: request), in: ns))`.
- `CalHaptics.tap(enabled:)`, `.success(enabled:)` — pass `prefs.haptics`.
- Every primitive file has `#Preview`s (Icon set, Type, Beads, Sentence headline, Chips & buttons, Caps/rings/card, Glass dock, Toast).

## Known gaps / for the orchestrator
- Wix Madefor fonts not bundled (needs the user's OK to download the OFL files).
- No development team in project.yml; iCloud/SIWA entitlements will need one for device builds.
- AppIcon is an empty placeholder.
