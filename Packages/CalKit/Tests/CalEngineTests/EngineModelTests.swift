import Foundation
import Testing
import CalCore
@testable import CalEngine

// Tests for the screen models CalEngine adds (TodayModel, CalendarModel, TasksScreen, the editor's
// prompt / save flow, the Settings page models), named after the QA items they guard
// (docs/qa-report.md: TC-*, E-*, D-11 … D-28). View-only items (TC-5 row height, E-4 chip fill,
// E-9 EditorHost, D-23/D-24/D-26/D-27/D-28 drawing) stay in the feature tests.

// MARK: - Today

@MainActor
@Suite struct TodayModelTests {
    let clock = Clock.preview
    var today: Date { clock.today }

    /// TC-1: ticking an overdue task on Today keeps it under "From earlier", struck through, with an
    /// Undo toast that reopens it.
    @Test func tc1TickedOverdueTaskStaysWithUndo() throws {
        let store = InMemoryStore(clock: clock)
        let model = TodayModel()
        model.startSession(day: today, now: clock.now())
        let task = try #require(store.overdueTasks(today: today).first)
        var toasts: [Toast] = []
        model.toggle(task, today: today, store: store, clock: clock, effects: .immediate { toasts.append($0) })

        let screen = model.screen(now: clock.now(), store: store, clock: clock, prefs: .preview)
        let row = try #require(screen.tasks?.late.first { $0.task.id == task.id })
        #expect(row.task.isDone)
        #expect(row.isLate)
        let toast = try #require(toasts.first)
        #expect(toast.fullText == Toast(TodayCopy(clock: clock).doneToast, subject: task.title).fullText)

        toast.action?()
        #expect(store.task(id: task.id)?.isDone == false)
    }

    /// TC-1: ticking a task due today shows no toast (only overdue ones vanish from the store's lists).
    @Test func tickingTodayTaskHasNoToast() throws {
        let store = InMemoryStore(clock: clock)
        let model = TodayModel()
        let task = try #require(store.tasks(on: today).first { !$0.isDone })
        var toasts: [Toast] = []
        model.toggle(task, today: today, store: store, clock: clock, effects: .immediate { toasts.append($0) })
        #expect(toasts.isEmpty)
        #expect(store.task(id: task.id)?.isDone == true)
    }

    /// "Move all to today" moves every open overdue task, with one Undo.
    @Test func moveAllLateToToday() throws {
        let store = InMemoryStore(clock: clock)
        let model = TodayModel()
        let late = store.overdueTasks(today: today).filter { !$0.isDone }
        try #require(!late.isEmpty)
        var toasts: [Toast] = []
        model.moveLateToToday(today: today, store: store, clock: clock, effects: .immediate { toasts.append($0) })
        #expect(store.overdueTasks(today: today).filter { !$0.isDone }.isEmpty)
        #expect(late.allSatisfy { store.task(id: $0.id)?.dueDay == today })
        try #require(toasts.count == 1)
        toasts[0].action?()
        #expect(late.allSatisfy { store.task(id: $0.id)?.dueDay == $0.dueDay })
    }

    /// TC-4: the headline counts all-day events too.
    @Test func tc4HeadlineCountsAllDay() {
        let store = InMemoryStore(clock: clock)
        let birthday = CalEvent(title: "Birthday", start: today, end: clock.day(today, plus: 1), isAllDay: true,
                                categoryID: CalCategory.homeID)
        let headline = TodayHeadline(day: today, now: clock.now(), forecast: nil, dayEvents: [birthday], dayTasks: [],
                                     clock: clock, copy: TodayCopy(clock: clock))
        #expect(headline.events.count == 1)
        _ = store
    }

    /// TC-2: schedule chips and timeline items are keyed per occurrence.
    @Test func tc2ScheduleKeysAreUnique() {
        let store = InMemoryStore(clock: clock)
        let screen = TodayModel().screen(now: clock.now(), store: store, clock: clock, prefs: .preview)
        let ids = screen.schedule.chips.map(\.id) + (screen.schedule.timeline?.items.map(\.id) ?? [])
        #expect(Set(ids).count == ids.count)
    }

    /// The card folds past three rows until expanded.
    @Test func cardFoldsUntilExpanded() {
        let tasks = (0..<5).map { CalTask(title: "T\($0)", dueDay: today, categoryID: CalCategory.homeID) }
        let copy = TodayCopy(clock: clock)
        let folded = TodayTasksCard(late: [], today: tasks, todayDate: today, isExpanded: false, copy: copy)
        #expect(folded.extra == 2)
        #expect(folded.today.filter(\.isFolded).count == 2)
        let open = TodayTasksCard(late: [], today: tasks, todayDate: today, isExpanded: true, copy: copy)
        #expect(open.today.allSatisfy { !$0.isFolded })
        #expect(open.moreTitle == copy.showLess)
        let model = TodayModel()
        #expect(model.toggleExpanded())
        #expect(!model.toggleExpanded())
    }
}

// MARK: - Calendar

@MainActor
@Suite struct CalendarModelTests {
    let clock = Clock.preview
    var today: Date { clock.today }

    @Test func selectInMonthSlidesOtherMonthPages() {
        let model = CalendarModel()
        let tomorrow = clock.day(today, plus: 1)
        if clock.isInMonth(tomorrow, clock.startOfMonth(today)) {
            #expect(model.select(tomorrow, selection: today, clock: clock) == .select(tomorrow))
        }
        let far = clock.day(today, plus: 60)
        let move = model.select(far, selection: today, clock: clock)
        guard case .page(let month, let day, let direction)? = move else { Issue.record("expected a page"); return }
        #expect(month == clock.startOfMonth(far))
        #expect(day == clock.startOfDay(far))
        #expect(direction == 1)
        #expect(model.select(today, selection: today, clock: clock) == nil)
    }

    @Test func pagingSelectsTodayOrTheFirst() {
        let model = CalendarModel()
        let next = model.page(1, selection: today, clock: clock)
        model.apply(next)
        let first = clock.month(clock.startOfMonth(today), plus: 1)
        #expect(CalendarModel.selection(after: next) == first)
        #expect(model.month(selection: first, clock: clock) == first)
        let back = model.page(-1, selection: first, clock: clock)
        #expect(CalendarModel.selection(after: back) == today)
        #expect(model.announcement(for: back, clock: clock) == clock.monthTitle(clock.startOfMonth(today)).spoken)
    }

    @Test func pickerOpensOnShownYearAndTodayCloses() {
        let model = CalendarModel()
        #expect(model.setPicker(true, selection: today, clock: clock))
        #expect(model.isPickerOpen)
        #expect(model.pickerYear == clock.calendar.component(.year, from: today))
        #expect(!model.setPicker(true, selection: today, clock: clock))
        _ = model.goToday(selection: today, clock: clock)
        #expect(!model.isPickerOpen)
        _ = model.setPicker(true, selection: today, clock: clock)
        let year = clock.calendar.component(.year, from: today) + 1
        let move = model.pick(year: year, month: 3, selection: today, clock: clock)
        #expect(!model.isPickerOpen)
        guard case .page(let month, _, _)? = move else { Issue.record("expected a page"); return }
        #expect(clock.calendar.component(.year, from: month) == year)
        #expect(clock.calendar.component(.month, from: month) == 3)
    }

    @Test func midnightMovesTheSelectionWithToday() {
        let model = CalendarModel()
        #expect(model.dayMayHaveChanged(selection: today, clock: clock) == nil)
        #expect(model.drawnToday == today)
        let later = Clock.fixed(at: clock.day(today, plus: 1).addingTimeInterval(3600), prefs: .preview,
                                timeZone: clock.calendar.timeZone)
        let move = model.dayMayHaveChanged(selection: today, clock: later)
        #expect(move.map(CalendarModel.selection(after:)) == later.today)
    }

    @Test func monthPickerYears() {
        let picker = MonthPickerModel(shownMonth: clock.startOfMonth(today), year: 2026, clock: clock)
        #expect(picker.months.count == 12)
        #expect(picker.months.filter(\.isOn).count <= 1)
        #expect(MonthPickerModel.step(MonthPickerModel.years.upperBound, by: 1) == MonthPickerModel.years.upperBound)
        #expect(MonthPickerModel.step(2026, by: -1) == 2025)
    }

    /// TC-2 / TC-3: agenda rows key per occurrence and show dates for multi-day events.
    @Test func agendaRowsKeyPerOccurrence() {
        let id = UUID()
        let a = CalEvent(id: id, title: "Shift", start: clock.date(on: today, minutes: 60), end: clock.date(on: today, minutes: 120),
                         categoryID: CalCategory.workID)
        var b = a
        b.start = clock.date(on: today, minutes: 22 * 60)
        b.end = clock.date(on: clock.day(today, plus: 1), minutes: 120)
        let cat = InMemoryStore(clock: clock).category(for: CalCategory.workID)
        let rows = [a, b].map { AgendaEventRow(event: $0, category: cat, clock: clock) }
        #expect(Set(rows.map(\.id)).count == 2)
        #expect(rows[1].meta == clock.format.eventRange(b))
    }
}

// MARK: - Tasks

@MainActor
@Suite struct TasksScreenTests {
    let clock = Clock.preview
    var today: Date { clock.today }
    func ctx(_ store: InMemoryStore, _ toasts: ToastLog) -> TasksScreenModel.Context {
        .init(store: store, clock: clock, effects: .immediate { toasts.items.append($0) })
    }

    /// D-11: the headline counts exactly the today rows (done ones included) the list shows.
    @Test func d11HeadlineMatchesRows() throws {
        let store = InMemoryStore(clock: clock)
        let model = TasksScreenModel()
        let late = try #require(store.overdueTasks(today: today).first)
        model.toggleDone(late, in: ctx(store, ToastLog()))
        model.settleAll()
        let screen = model.screen(store: store, clock: clock, firstName: nil)
        let shownCounted = screen.list.todayDone + screen.list.todayToGo
        let rows = screen.sections.filter { $0.group == .today || $0.group == .overdue }.flatMap(\.rows).map(\.task.id)
        #expect(shownCounted.allSatisfy { rows.contains($0.id) })
        #expect(screen.headline.doneText != nil)
    }

    /// D-13: "Pick a date…" moves a Someday task to today (the sheet starts on today).
    @Test func d13SomedayToToday() throws {
        let store = InMemoryStore(clock: clock)
        let model = TasksScreenModel()
        let someday = try #require(store.tasks.first { $0.dueDay == nil })
        model.pickDate(someday)
        #expect(model.datePickTask?.id == someday.id)
        let toasts = ToastLog()
        model.picked(today, for: someday, in: ctx(store, toasts))
        #expect(model.datePickTask == nil)
        #expect(store.task(id: someday.id)?.dueDay == today)
        #expect(toasts.items.count == 1)
    }

    /// D-22: the sections follow the clock's day (the view redraws on significant time changes).
    @Test func d22SectionsRollOverWithTheDay() throws {
        let store = InMemoryStore(clock: clock)
        let model = TasksScreenModel()
        let tomorrowIDs = Set(model.screen(store: store, clock: clock, firstName: nil)
            .sections.first { $0.group == .tomorrow }?.rows.map(\.id) ?? [])
        try #require(!tomorrowIDs.isEmpty)
        let next = Clock.fixed(at: clock.day(today, plus: 1).addingTimeInterval(9 * 3600), prefs: .preview,
                               timeZone: clock.calendar.timeZone)
        let todayIDs = Set(model.screen(store: store, clock: next, firstName: nil)
            .sections.first { $0.group == .today }?.rows.map(\.id) ?? [])
        #expect(tomorrowIDs.isSubset(of: todayIDs))
    }

    @Test func rowsSayWhatTheRowShows() throws {
        let store = InMemoryStore(clock: clock)
        let screen = TasksScreenModel().screen(store: store, clock: clock, firstName: "Noor")
        let late = try #require(screen.sections.first { $0.group == .overdue })
        #expect(late.isLate)
        #expect(late.rows.allSatisfy { $0.task.isDone || $0.isLate })
        let tomorrow = try #require(screen.sections.first { $0.group == .tomorrow })
        #expect(tomorrow.rows.allSatisfy { !$0.canMoveToTomorrow })
        #expect(tomorrow.detail == TasksScreenModel.shortDay(clock.day(today, plus: 1), clock: clock))
        let row = try #require(late.rows.first)
        #expect(row.bodyLabel.hasPrefix(row.task.title + ", "))
        #expect(row.bodyLabel.contains(row.categoryName))
    }

    @Test func swipeAndFilterIntents() throws {
        let store = InMemoryStore(clock: clock)
        let model = TasksScreenModel()
        let a = try #require(store.tasks.first), b = try #require(store.tasks.last)
        model.setOpen(.trailing, for: a.id)
        let screen = model.screen(store: store, clock: clock, firstName: nil)
        let rows = screen.sections.flatMap(\.rows)
        #expect(rows.first { $0.id == a.id }?.openEdge == .trailing)
        #expect(rows.filter { $0.id != a.id }.allSatisfy { $0.otherRowOpen })
        #expect(model.closesOtherRow(nil, for: b.id))
        #expect(!model.closesOtherRow(nil, for: a.id))
        #expect(model.edit(a) == .edit(a.itemID))
        #expect(model.openSwipe == nil)
        #expect(!model.closeSwipe())

        model.setOpen(.leading, for: a.id)
        model.setFilter(CalCategory.workID, effects: .immediate())
        #expect(model.filter == CalCategory.workID)
        #expect(model.openSwipe == nil)
        model.categoriesChanged([CalCategory.homeID])
        #expect(model.filter == nil)
    }

    @Test func emptyStateNamesTheFilter() {
        let store = InMemoryStore(clock: clock)
        let none = TasksScreenModel.emptyState(filter: nil, store: store, clock: clock)
        let work = TasksScreenModel.emptyState(filter: CalCategory.workID, store: store, clock: clock)
        #expect(none != work)
        #expect(work.title.contains(store.category(for: CalCategory.workID).localizedName(locale: clock.locale)))
    }
}

// MARK: - Editor

@MainActor
@Suite(.serialized) struct EditorFlowTests {
    /// E-1: converting one occurrence asks the scope, with the convert copy and three scopes + Cancel.
    @Test func e1ConvertPromptContent() throws {
        let store = SeriesSpyStore()
        let e = Fixture.event("Team sync", in: store)
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        m.draft.convert(to: .task, clock: Fixture.clock, prefs: .preview)
        var finished: [Toast?] = []
        m.save(notifications: .none) { finished.append($0) }
        #expect(finished.isEmpty)
        let content = try #require(m.promptContent)
        #expect(content.title == L.repeatConvertTitle)
        #expect(content.buttons.map(\.action) == [.scope(.thisEvent), .scope(.futureEvents), .scope(.allEvents), .cancel])
        m.choose(.scope(.thisEvent), notifications: .none) { finished.append($0) }
        #expect(finished.count == 1)
        #expect(store.scopedDeletes == [.thisEvent])
    }

    /// A new repeat rule can't apply to one occurrence: no "This event only".
    @Test func ruleChangeHidesThisEventOnly() throws {
        let store = SeriesSpyStore()
        let e = Fixture.event("Team sync", in: store)
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        m.draft.setRepeat(.daily)
        m.save(notifications: .none) { _ in }
        let content = try #require(m.promptContent)
        #expect(content.message == L.repeatRuleBody)
        #expect(!content.buttons.contains { $0.action == .scope(.thisEvent) })
        #expect(content.buttons.first?.emphasis == .first)
        #expect(m.choose(.cancel, notifications: .none) { _ in } == false)
        #expect(m.prompt == nil)
    }

    @Test func discardPrompt() throws {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        m.draft.setTitle("Lunch")
        #expect(m.requestClose() == .ask)
        let content = try #require(m.promptContent)
        #expect(content.buttons.map(\.action) == [.keepEditing, .discard])
        #expect(content.buttons[1].isDestructive)
        #expect(content.message == L.discardBody("Lunch"))
        #expect(m.choose(.discard, notifications: .none) { _ in })
    }

    /// E-6: the first save that schedules an alert asks for permission, then writes and finishes.
    @Test func e6PermissionBeforeWrite() async throws {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil), store: store)
        m.draft.setTitle("Lunch")
        m.notificationStatus = .notDetermined
        var asked = 0
        let notifications = EditorNotifications(status: { .notDetermined }, request: { asked += 1; return .allowed })
        var finished: [Toast?] = []
        m.save(notifications: notifications) { finished.append($0) }
        #expect(m.isAskingPermission)
        #expect(finished.isEmpty)
        m.save(notifications: notifications) { finished.append($0) } // a second tap waits
        for _ in 0..<50 where finished.isEmpty { await Task.yield() }
        #expect(asked == 1)
        #expect(finished.count == 1)
        #expect(m.notificationStatus == .allowed)
        #expect(store.events(on: Fixture.today).contains { $0.title == "Lunch" })
    }

    @Test func saveWithoutPermissionNeedFinishesAtOnce() {
        let m = Fixture.model(.new(kind: .task, day: nil, time: nil))
        m.draft.setTitle("Read")
        var finished = 0
        m.save(notifications: .none) { _ in finished += 1 }
        #expect(finished == 1)
    }

    /// E-3: notifications off → the alert panel warns (not for a task without a time).
    @Test func e3NotificationsOffNote() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        m.notificationStatus = .denied
        #expect(m.showsNotificationsOff)
        let t = Fixture.model(.new(kind: .task, day: Fixture.today, time: nil))
        t.notificationStatus = .denied
        #expect(!t.showsNotificationsOff)
    }

    @Test func refreshReadsStatus() async {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        await m.refreshNotifications(EditorNotifications(status: { .denied }, request: { .denied }))
        #expect(m.notificationStatus == .denied)
    }

    /// E-8: the wheel offers the real minute when it's off the 5-minute grid.
    @Test func e8MinuteWheel() {
        #expect(EditorTimeWheel.minuteValues(for: 30) == Array(stride(from: 0, to: 60, by: 5)))
        let off = EditorTimeWheel.minuteValues(for: 58)
        #expect(off.count == 13)
        #expect(off.contains(58))
        #expect(off == off.sorted())
    }

    @Test func monthBeadsCapAtThree() {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil), store: store)
        let days = (0..<7).map { Fixture.day($0) }
        let events = m.monthEvents(days)
        #expect(events.values.allSatisfy { (1...3).contains($0.count) && $0.allSatisfy { !$0.isAllDay } })
    }
}

// MARK: - Settings

@MainActor
@Suite struct SettingsModelTests {
    let clock = Clock.preview

    /// D-12: names are capped while typing and spaces collapse on commit.
    @Test func d12NameLimitAndCommit() {
        let prefs = PrefsStore(.preview)
        #expect(SettingsHomeModel.nameLimit == 24)
        SettingsHomeModel.commitName("  Noor   Haddad ", prefsStore: prefs)
        #expect(prefs.prefs.name == "Noor Haddad")
    }

    /// The four welcome steps in order; Skip on all but the last; moves record their direction.
    @Test func onboardingSteps() {
        #expect(OnboardingStep.allCases == [.intro, .views, .calendars, .finish])
        #expect(OnboardingStep.intro.next == .views)
        #expect(OnboardingStep.finish.next == nil)
        #expect(OnboardingStep.intro.previous == nil)
        #expect(OnboardingStep.allCases.filter(\.showsSkip) == [.intro, .views, .calendars])
        let model = OnboardingModel()
        #expect(model.step == .intro)
        model.go(to: .calendars)
        #expect(model.step == .calendars && model.forward)
        model.aim(at: .views)
        #expect(!model.forward && model.step == .calendars, "aim only sets the direction")
        model.go(to: .views)
        #expect(model.step == .views && !model.forward)
    }

    /// "Connect calendars" asks once; the answer turns the buttons into Continue.
    @Test func onboardingConnectCalendars() async {
        let model = OnboardingModel(step: .calendars)
        #expect(model.calendars == .idle && !model.calendars.isAnswered)
        await model.connectCalendars(.preview(access: .notDetermined))
        #expect(model.calendars == .connected && model.calendars.isAnswered)

        var denied = SettingsServices.preview(access: .notDetermined)
        denied.requestCalendarAccess = { .denied }
        let refused = OnboardingModel(step: .calendars)
        await refused.connectCalendars(denied)
        #expect(refused.calendars == .denied)
        await refused.connectCalendars(.preview(access: .notDetermined))
        #expect(refused.calendars == .denied, "asked once only")

        let again = OnboardingModel()
        await again.appear(.preview(access: .fullAccess))
        #expect(again.calendars == .connected, "already connected (welcome screen after Delete account)")

        let en = Clock.preview.copy
        #expect(OnboardingModel.calendarsResult(.idle, count: 3, copy: en) == nil)
        #expect(OnboardingModel.calendarsResult(.connected, count: 3, copy: en) == "3 calendars connected.")
        #expect(OnboardingModel.calendarsResult(.connected, count: 1, copy: en) == "1 calendar connected.")
        #expect(OnboardingModel.calendarsResult(.connected, count: 0, copy: en) == "Calendars connected.")
        #expect(OnboardingModel.calendarsResult(.denied, count: 0, copy: en) == "You can turn this on in Settings any time.")
        #expect(OnboardingModel.calendarsResult(.connected, count: 3, copy: Clock.previewKorean.copy) == "캘린더 3개를 연결했어요.")
    }

    /// The notifications switch is Settings › Notifications: off until iOS allows, asks when turned on.
    @Test func onboardingNotificationsSwitch() async {
        let prefs = PrefsStore(.preview)
        prefs.prefs.notifications = true
        let model = OnboardingModel(step: .finish)
        #expect(!model.notificationsOn(prefs.prefs), "reads off until iOS allows")
        await model.appear(.preview(notifications: true))
        #expect(model.notificationsOn(prefs.prefs))
        model.setNotifications(false, prefsStore: prefs, services: .preview(notifications: true))
        #expect(!prefs.prefs.notifications && !model.notificationsOn(prefs.prefs))
        let clock = Clock.preview
        #expect(model.notificationsSubtitle(prefs.prefs, clock: clock) == SettingsHomeModel().notificationsSubtitle(prefs.prefs, clock: clock))
    }

    /// D-18 / D-19: the Apple step only claims iCloud when it's on; KO keeps "Apple로" together.
    @Test func d18d19AppleStepBody() {
        #expect(OnboardingModel.usesICloud(.upToDate))
        #expect(!OnboardingModel.usesICloud(.off))
        #expect(!OnboardingModel.usesICloud(.storageUnavailable))
        let en = Clock.preview.copy, ko = Clock.previewKorean.copy
        #expect(OnboardingModel.appleStepBody(en, iCloud: true).contains("iCloud either way"))
        #expect(OnboardingModel.appleStepBody(en, iCloud: false).contains("stay on this iPhone"))
        #expect(OnboardingModel.appleStepBody(ko, iCloud: false).contains("Apple\u{2060}로"))
    }

    @Test func homeStateAndLabels() async {
        let prefs = PrefsStore(.preview)
        let model = SettingsHomeModel(notificationsDenied: false, showsDiagnostics: false)
        await model.checkNotifications(.preview(notifications: false))
        #expect(model.notificationsDenied)
        // Settings › Notifications on (the default) but refused: the notice and the subtitle say so.
        #expect(model.showsNotificationsNotice(prefs.prefs))
        #expect(!model.notificationsOn(prefs.prefs))
        #expect(model.notificationsSubtitle(prefs.prefs, clock: clock) == "Notifications are off for Cal.")
        prefs.prefs.notifications = false
        #expect(!model.showsNotificationsNotice(prefs.prefs))
        #expect(model.notificationsSubtitle(prefs.prefs, clock: clock) == "Today’s plan every morning at 7:30, plus your alerts")
        // Turning it on asks iOS; allowed → on.
        model.setNotifications(true, prefsStore: prefs, services: .preview(notifications: true))
        #expect(prefs.prefs.notifications)
        for _ in 0..<100 where !model.notificationsOn(prefs.prefs) { await Task.yield() }
        #expect(model.notificationsOn(prefs.prefs))
        model.revealDiagnostics()
        #expect(model.showsDiagnostics)

        let line = SettingsHomeModel.headline(firstName: "Noor", copy: clock.copy)
        #expect(line.title == "Settings.")
        #expect(line.detail == "Make it yours, Noor.")
        #expect(SettingsHomeModel.categoriesLabel(1, copy: clock.copy) == "1 category")
        #expect(SettingsHomeModel.weekStartLabel(nil, clock: clock) == "Automatic")
        #expect(SettingsHomeModel.weekStartLabel(2, clock: clock) == "Monday")
        #expect(SettingsHomeModel.hourLabel(true, copy: Clock.previewKorean.copy) == "24시간제")
        #expect(SettingsHomeModel.calendarsSummary(.preview(access: .denied), copy: clock.copy) == "No access")
        #expect(SettingsHomeModel.calendarsSummary(.preview(locale: clock.locale), copy: clock.copy).hasPrefix("Home, Family"))
    }

    @Test func diagnosticsExport() async throws {
        let model = SettingsHomeModel(showsDiagnostics: true)
        let url = URL(fileURLWithPath: "/tmp/diag.txt")
        model.exportDiagnostics(ExportDiagnosticsAction { url })
        #expect(model.isExporting)
        for _ in 0..<50 where model.exportedFile == nil { await Task.yield() }
        #expect(model.exportedFile?.url == url)
        #expect(!model.isExporting)
    }

    @Test func calendarsPageStates() {
        #expect(CalendarsPageModel.content(for: .fullAccess) == .list)
        #expect(CalendarsPageModel.content(for: .notDetermined) == .ask)
        #expect(CalendarsPageModel.content(for: .denied) == .openSettings(.denied))
        #expect(CalendarsPageModel.content(for: .writeOnly) == .openSettings(.writeOnly))
        #expect(CalendarsPageModel.content(for: .restricted) == .restricted)
        let calendars = SettingsCalendar.samples
        #expect(CalendarsPageModel.sources(calendars) == ["iCloud", "Work", "Other"])
        #expect(CalendarsPageModel.destinations(calendars).allSatisfy { !$0.isReadOnly })
        #expect(SettingsCalendar.samples[0].rgb != nil)
    }

    @Test func syncRowWords() {
        let copy = clock.copy
        for status in [SyncStatus.off, .restricted, .paused, .offline, .storageFull, .needsSignIn, .restartNeeded, .storageUnavailable] {
            #expect(SyncCopy.explanation(status, copy) != nil)
        }
        #expect(SyncCopy.explanation(.upToDate, copy) == nil)
        #expect(SyncCopy.isProblem(.storageFull))
        #expect(!SyncCopy.isProblem(.offline))
    }

    /// D-25 (engine side): Delete account resets the prefs and hands the farewell to the welcome screen.
    @Test func d25DeleteResetsPrefsAndSaysGoodbye() async throws {
        let prefs = PrefsStore(.preview)
        prefs.prefs.name = "Noor"
        let account = AccountStore(storage: MemoryAccountStorage(), credentialState: { _ in .authorized })
        let model = DeleteAccountModel()
        var deleted = false
        model.delete(services: .preview(), prefsStore: prefs, account: account, clock: clock,
                     showToast: ShowToastAction { _ in }, onDeleted: { deleted = true })
        #expect(model.isDeleting)
        for _ in 0..<50 where !deleted { await Task.yield() }
        #expect(deleted)
        #expect(prefs.prefs.name == Prefs().name)
        #expect(account.farewellMessage == DeleteAccountModel.farewell(.deleted, copy: clock.copy))
        #expect(DeleteAccountModel.iCloudNote(.upToDate, copy: clock.copy) == nil)
        #expect(DeleteAccountModel.iCloudNote(.offline, copy: clock.copy) != nil)
    }

    @Test func categoryPageRules() throws {
        let store = InMemoryStore(clock: clock)
        let editing = CategoryEditing(store: store, clock: clock)
        let ids = editing.categories.map(\.id)
        let moved = try #require(CategoryEditing.moving(ids[0], by: 1, in: ids))
        #expect(moved[1] == ids[0] && moved[0] == ids[1])
        #expect(CategoryEditing.moving(ids[0], by: -1, in: ids) == nil)
        #expect(editing.displayed(order: [ids[1]]).map(\.id).first == ids[1])

        let used = try #require(editing.categories.first { editing.itemCount(in: $0.id) > 0 })
        let prompt = editing.deletePrompt(used)
        #expect(prompt.choices.count == editing.categories.count - 1)
        #expect(prompt.message != nil)
        var toasts: [Toast] = []
        let target = prompt.choices[0].target
        #expect(editing.deleteWithUndo(used, moveItemsTo: target, effects: .immediate { toasts.append($0) }))
        #expect(store.category(id: used.id) == nil)
        toasts.first?.action?()
        #expect(store.category(id: used.id) != nil)
        #expect(CategoryEditing.colorName(.blue, copy: Clock.previewKorean.copy) == "파랑")
    }
}

/// The UI smoke flow (create → edit → delete → Undo) through the engine's intents.
@MainActor
@Suite struct EditorRoundTripTests {
    @Test(arguments: [ItemKind.event, .task])
    func createEditDeleteUndo(kind: ItemKind) throws {
        let store = InMemoryStore.preview()
        let new = Fixture.model(.new(kind: kind, day: Fixture.today, time: nil), store: store)
        new.draft.setTitle("Smoke")
        var toasts: [Toast?] = []
        new.save(notifications: .none) { toasts.append($0) }
        let id: ItemID = kind == .event
            ? .event(try #require(store.events(on: Fixture.today).first { $0.title == "Smoke" }).id)
            : .task(try #require(store.tasks.first { $0.title == "Smoke" }).id)

        let edit = Fixture.model(.edit(id), store: store)
        edit.draft.setTitle("Smoke edited")
        edit.save(notifications: .none) { toasts.append($0) }

        let del = Fixture.model(.edit(id), store: store)
        var deleteToast: Toast?
        del.delete { deleteToast = $0 }
        let toast = try #require(deleteToast)
        func exists() -> Bool {
            kind == .event ? store.events(on: Fixture.today).contains { $0.title == "Smoke edited" }
                           : store.tasks.contains { $0.title == "Smoke edited" }
        }
        #expect(!exists())
        toast.action?()
        #expect(exists())
    }
}
