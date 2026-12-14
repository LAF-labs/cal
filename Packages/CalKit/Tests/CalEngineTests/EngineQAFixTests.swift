import Foundation
import Testing
import CalCore
@testable import CalEngine

/// Regression tests for the engine QA report's engine-logic table (`docs/engine-qa-report.md`,
/// EL-*). The store-level versions of EL-1, EL-2 and EL-3 (through `LiveStore` into a fake
/// EventKit) are in `EngineIntegrationTests`.
@MainActor
@Suite(.serialized) struct EngineQAFixTests {
    let clock = Fixture.clock
    let today = Fixture.today

    func store(_ events: [CalEvent] = [], tasks: [CalTask] = []) -> InMemoryStore {
        InMemoryStore(categories: CalCategory.defaults, events: events, tasks: tasks, calendar: clock.calendar, now: clock.now)
    }

    func rich(_ title: String = "Planning", readOnly: Bool = false, ruleReadOnly: Bool = false,
              recurrence: Recurrence? = nil, start: Date? = nil, minutes: Int = 60) -> CalEvent {
        let s = start ?? clock.date(on: today, minutes: 15 * 60)
        return CalEvent(title: title, start: s, end: s.addingTimeInterval(TimeInterval(minutes * 60)),
                        categoryID: CalCategory.personalID, alertOffsets: [600, 3600], recurrence: recurrence,
                        externalIdentifier: "ek-1", isReadOnly: readOnly,
                        location: "Room 4", place: EventPlace(title: "Room 4", latitude: 37.5, longitude: 127.0),
                        notes: "Bring the deck", url: URL(string: "https://example.com/meet"),
                        timeZoneID: "America/New_York", availability: .busy,
                        attendees: [EventParticipant(name: "Mina", email: "mina@example.com")],
                        // The user organizes it (an organizer who isn't the user makes it an invitation).
                        organizer: EventParticipant(name: "Jun", email: "jun@example.com", isCurrentUser: true),
                        recurrenceIsReadOnly: ruleReadOnly, isDetached: true)
    }

    func edit(_ e: CalEvent, in store: any CalendarStore) -> EditorModel {
        EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: clock, prefs: .preview)
    }

    // MARK: EL-1

    /// A category-only edit returns the stored event with only the category changed: details,
    /// flags, the exact times, title and alerts are the stored ones.
    @Test func el1CategoryOnlyEditKeepsEveryOtherField() throws {
        let e = rich()
        let s = store([e])
        let m = edit(e, in: s)
        m.draft.setCategory(CalCategory.workID)
        _ = m.requestSave()
        var expected = e
        expected.categoryID = CalCategory.workID
        #expect(s.event(id: e.id) == expected)
    }

    /// Times with seconds (EventKit allows them) aren't rounded to the sheet's minutes unless the
    /// time was edited; a title edit sends the stored title's exact whitespace back only if unchanged.
    @Test func el1UneditedPartsAreExact() throws {
        let start = clock.date(on: today, minutes: 15 * 60).addingTimeInterval(37)
        var e = rich(start: start)
        e.title = "Planning  (Q1)"
        let s = store([e])
        let m = edit(e, in: s)
        m.draft.setIcon("cup")
        _ = m.requestSave()
        let after = try #require(s.event(id: e.id))
        #expect(after.start == start && after.end == e.end)
        #expect(after.title == "Planning  (Q1)")
        #expect(after.alertOffsets == [600, 3600])
        #expect(after.iconName == "cup" && !after.iconIsAuto)
    }

    /// Edited parts do change, and still nothing else.
    @Test func el1EditedPartsChange() throws {
        let e = rich()
        let s = store([e])
        let m = edit(e, in: s)
        m.draft.setTitle("Planning v2")
        m.draft.setStart(16 * 60)
        m.draft.alert = 300
        _ = m.requestSave()
        let after = try #require(s.event(id: e.id))
        #expect(after.title == "Planning v2")
        #expect(after.start == clock.date(on: today, minutes: 16 * 60))
        #expect(after.alertOffsets == [300, 3600])
        #expect(after.location == e.location && after.place == e.place && after.notes == e.notes)
        #expect(after.url == e.url && after.timeZoneID == e.timeZoneID && after.availability == e.availability)
        #expect(after.attendees == e.attendees && after.organizer == e.organizer && after.isDetached)
        #expect(after.externalIdentifier == "ek-1")
    }

    /// A read-only calendar's event: the category (and icon) can change; the rest can't, even if a
    /// view sets it; no scope is asked for a series (Cal's extras are per series).
    @Test func el1ReadOnlyEventChangesOnlyCalFields() throws {
        let e = rich(readOnly: true, recurrence: Recurrence(.weekly))
        let s = store([e])
        let m = edit(e, in: s)
        #expect(!m.canSave)
        #expect(m.canOpen(.category) && !m.canOpen(.time) && !m.canOpen(.alert) && !m.canOpen(.recurrence))
        m.toggle(.time)
        #expect(m.panel == nil)
        m.toggle(.category)
        #expect(m.panel == .category)
        m.draft.setTitle("Something else")
        #expect(!m.canSave, "only Cal's extras count on a read-only event")
        m.draft.setCategory(CalCategory.homeID)
        #expect(m.canSave && m.isDirty)
        guard case .saved = m.requestSave() else { Issue.record("expected a save without a scope prompt"); return }
        var expected = e
        expected.categoryID = CalCategory.homeID
        #expect(s.event(id: e.id) == expected)
        #expect(m.requestDelete() == .nothing)
    }

    // MARK: EL-2

    @Test func el2RuleCalCantExpressIsStillASeries() throws {
        let e = rich(ruleReadOnly: true)
        let s = SeriesSpyStore()
        s.base.save(e)
        let m = edit(e, in: s)
        #expect(m.isRecurring)
        #expect(m.repeatChip == L.customRepeat)
        #expect(!m.canEditRepeat && !m.canOpen(.recurrence))

        #expect(m.requestDelete() == .askScope)
        #expect(m.prompt == .repeatDelete)
        _ = m.choose(.scope(.thisEvent), notifications: .none) { _ in }
        #expect(s.scopedDeletes == [.thisEvent])
    }

    @Test func el2EditsAskTheScopeAndKeepTheRule() throws {
        let e = rich(ruleReadOnly: true)
        let s = SeriesSpyStore()
        s.base.save(e)
        let m = edit(e, in: s)
        m.draft.setRepeat(.daily)
        m.draft.setRepeatEnd(.afterOccurrences(3), clock: clock)
        #expect(m.draft.recurrence == nil && !m.isDirty)
        m.draft.setTitle("Planning v2")
        #expect(m.requestSave() == .askScope)
        #expect(m.promptContent?.buttons.first?.action == .scope(.thisEvent))
        _ = m.commit(scope: .futureEvents)
        #expect(s.scopedSaves == [.futureEvents])
        let saved = try #require(s.base.event(id: e.id))
        #expect(saved.recurrence == nil && saved.recurrenceIsReadOnly)
    }

    @Test func el2ConvertAsksTheScope() {
        let e = rich(ruleReadOnly: true)
        let s = SeriesSpyStore()
        s.base.save(e)
        let m = edit(e, in: s)
        m.draft.convert(to: .task, clock: clock, prefs: .preview)
        #expect(m.requestSave() == .askScope)
        #expect(m.prompt == .repeatConvert)
        _ = m.commit(scope: .thisEvent)
        #expect(s.scopedDeletes == [.thisEvent])
    }

    // MARK: EL-4 / EL-18

    /// An overdue task ticked on Today stays under "From earlier" when the model is recreated
    /// (tab switch, Settings), and today's ticked tasks stay too.
    @Test func el4TickedRowsSurviveANewModel() throws {
        let late = CalTask(title: "Pay rent", dueDay: clock.day(today, plus: -2), categoryID: CalCategory.homeID)
        let mine = CalTask(title: "Call Grandma", dueDay: today, categoryID: CalCategory.personalID)
        let s = store(tasks: [late, mine])
        let first = TodayModel()
        first.startSession(day: today, now: clock.now(), calendar: clock.calendar)
        first.toggle(late, today: today, store: s, clock: clock, effects: .immediate())
        first.toggle(mine, today: today, store: s, clock: clock, effects: .immediate())

        let again = TodayModel()
        again.startSession(day: today, now: clock.now().addingTimeInterval(600), calendar: clock.calendar)
        let card = try #require(again.screen(now: clock.now().addingTimeInterval(600), store: s, clock: clock, prefs: .preview).tasks)
        #expect(card.late.map(\.task.id) == [late.id])
        #expect(card.late.first?.task.isDone == true)
        #expect(card.today.contains { $0.task.id == mine.id && $0.task.isDone })
    }

    /// A time-zone change on the same calendar day keeps the session (expanded card, ticked rows).
    @Test func el18ZoneChangeOnTheSameDayKeepsTheSession() {
        let model = TodayModel(expanded: true)
        model.startSession(day: today, now: clock.now(), calendar: clock.calendar)
        var la = Calendar(identifier: .gregorian)
        la.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        // The same date's midnight in LA is a different instant.
        let laToday = la.date(from: clock.calendar.dateComponents([.year, .month, .day], from: today))!
        #expect(laToday != today)
        model.startSession(day: laToday, now: clock.now(), calendar: la)
        #expect(model.isExpanded)
        // The next day is a new session.
        model.startSession(day: la.date(byAdding: .day, value: 1, to: laToday)!, now: clock.now(), calendar: la)
        #expect(!model.isExpanded)
    }

    // MARK: EL-5 / EL-12

    /// An all-day event synced with "On the day at 9 AM" (-9 h): the chip says so, and the alert
    /// panel shows it selected.
    @Test func el5SyncedAllDayAlertReadsAsATimeOfDay() {
        let e = CalEvent(title: "Anniversary", start: today, end: clock.day(today, plus: 1), isAllDay: true,
                         categoryID: CalCategory.personalID, alertOffsets: [-32_400])
        let m = edit(e, in: store([e]))
        #expect(m.alertChip == "On the day at 9:00")
        #expect(m.alertOptions.contains(-32_400))
        #expect(m.alertOptionLabel(-32_400) == "On the day at 9:00")
        // Turning All-day off doesn't leave an alert 9 h after the start.
        m.draft.setAllDay(false, prefs: .preview)
        #expect(m.draft.alert == Prefs.preview.defaultAlert)
    }

    @Test func el12AllDayRoundTripKeepsTheAlert() {
        let e = rich()
        let m = edit(e, in: store([e]))
        m.draft.alert = 1_800
        let before = m.draft.snapshot
        m.draft.setAllDay(true, prefs: .preview)
        #expect(m.draft.alert == EditorDraft.allDayAlert)
        m.draft.setAllDay(false, prefs: .preview)
        #expect(m.draft.alert == 1_800)
        #expect(m.draft.snapshot == before)
    }

    @Test func el12NoAlertStaysNone() {
        let e = rich()
        let m = edit(e, in: store([e]))
        m.draft.alert = nil
        m.draft.setAllDay(true, prefs: .preview)
        m.draft.setAllDay(false, prefs: .preview)
        #expect(m.draft.alert == nil)
    }

    // MARK: EL-6 / EL-7 / EL-17

    /// 10,000 tasks: the screen builds once; swipes and repeated body passes reuse the rows.
    @Test func el6TasksScreenReusesRowsAtScale() {
        let cal = clock.calendar
        let tasks = (0..<10_000).map { i in
            CalTask(title: "Task \(i)", dueDay: i % 10 == 0 ? nil : cal.date(byAdding: .day, value: i % 1_095 - 365, to: today),
                    dueTime: i % 4 == 0 ? DateComponents(hour: 9 + i % 8, minute: 0) : nil,
                    categoryID: CalCategory.defaults[i % CalCategory.defaults.count].id,
                    isDone: i % 3 == 0, order: Double(i))
        }
        let s = store(tasks: tasks)
        let model = TasksScreenModel()
        let first = model.screen(store: s, clock: clock, firstName: nil)
        let rowCount = first.sections.reduce(0) { $0 + $1.rows.count }
        #expect(rowCount > 5_000)
        let target = first.sections[0].rows[0].task.id
        var screen = first
        let elapsed = ContinuousClock().measure {
            for i in 0..<10 {
                model.setOpen(i % 2 == 0 ? .trailing : nil, for: target)
                screen = model.screen(store: s, clock: clock, firstName: nil)
            }
        }
        let ms = Double(elapsed.components.seconds) * 100 + Double(elapsed.components.attoseconds) / 1e16
        print("PERF tasks screen 10k reuse: \(String(format: "%.2f", ms)) ms")
        #expect(ms < 16, "a swipe at 10k tasks re-marks rows, it doesn't rebuild them")
        // The open row is marked; the words are those of a fresh build.
        model.setOpen(.leading, for: target)
        screen = model.screen(store: s, clock: clock, firstName: nil)
        #expect(screen.sections[0].rows[0].openEdge == .leading)
        #expect(screen.sections[0].rows.dropFirst().allSatisfy { $0.otherRowOpen && $0.openEdge == nil })
        for row in screen.sections.flatMap(\.rows).prefix(500) {
            let label = TasksScreenModel.dueLabel(row.task, clock: clock)
            #expect(row.dueLabel == label.text && row.isLate == label.isLate)
        }
    }

    /// The reused rows follow every input: a write, the day (EL-7: midnight), the locale.
    @Test func el6And7ScreenFollowsItsInputs() throws {
        let t = CalTask(title: "Water plants", dueDay: clock.day(today, plus: 1), categoryID: CalCategory.homeID)
        let s = store(tasks: [t])
        let model = TasksScreenModel()
        #expect(model.screen(store: s, clock: clock, firstName: nil).sections.map(\.group) == [.tomorrow])
        let tomorrow = Clock.fixed(at: clock.now().addingTimeInterval(86_400))
        #expect(model.screen(store: s, clock: tomorrow, firstName: nil).sections.map(\.group) == [.today])
        var moved = t
        moved.dueDay = nil
        s.save(moved)
        #expect(model.screen(store: s, clock: tomorrow, firstName: nil).sections.map(\.group) == [.someday])
    }

    @Test func el17DuplicatesKeepAStableOrder() throws {
        let a = CalTask(title: "Stretch", dueDay: today, categoryID: CalCategory.healthID, order: 1)
        let b = CalTask(title: "Read", dueDay: today, categoryID: CalCategory.personalID, order: 2)
        let s = store(tasks: [a, b])
        let model = TasksScreenModel()
        let ctx = TasksScreenModel.Context(store: s, clock: clock, effects: .immediate())
        model.duplicate(a, in: ctx)
        model.duplicate(a, in: ctx)
        let orders = s.tasks(on: today).map(\.order)
        #expect(Set(orders).count == 4, "every copy has its own place")
        #expect(s.tasks(on: today).map(\.title) == ["Stretch", "Stretch", "Stretch", "Read"])
    }

    // MARK: EL-8 / EL-9

    func timed(_ title: String, _ from: Int, _ to: Int) -> CalEvent {
        CalEvent(title: title, start: clock.date(on: today, minutes: from), end: clock.date(on: today, minutes: to),
                 categoryID: CalCategory.workID)
    }

    @Test func el8OnlyTheCrowdedHourCollapses() throws {
        let events = [timed("Long1", 8 * 60, 17 * 60), timed("Long2", 8 * 60 + 30, 17 * 60),
                      timed("B", 9 * 60, 10 * 60), timed("C", 9 * 60, 10 * 60), timed("E", 14 * 60, 15 * 60)]
        let layout = try #require(TimelineLayout(events: events, dayStart: today))
        let byTitle = Dictionary(uniqueKeysWithValues: layout.items.map { ($0.event.title, $0) })
        #expect(byTitle["E"]?.isCollapsed == false)
        #expect(byTitle["E"]?.lane == 2)
        #expect(byTitle["B"]?.isCollapsed == true && byTitle["C"]?.isCollapsed == true)
        #expect(layout.overflows.map(\.count) == [2])
        #expect(layout.overflows.first?.top == byTitle["B"]?.top)
    }

    @Test func el8TwoCrowdedHoursGetTwoMarkers() throws {
        let events = [timed("L1", 8 * 60, 18 * 60), timed("L2", 8 * 60, 18 * 60),
                      timed("A", 9 * 60, 10 * 60), timed("B", 9 * 60, 10 * 60),
                      timed("C", 15 * 60, 16 * 60), timed("D", 15 * 60, 16 * 60), timed("F", 15 * 60, 16 * 60)]
        let layout = try #require(TimelineLayout(events: events, dayStart: today))
        #expect(layout.overflows.map(\.count) == [2, 3])
        #expect(Set(layout.overflows.map(\.id)).count == 2)
    }

    @Test func el9IdsStayPutWhenAnEarlierEventIsAdded() throws {
        let later = [timed("Lunch", 12 * 60, 13 * 60), timed("Review", 15 * 60, 16 * 60)]
        let before = try #require(TimelineLayout(events: later, dayStart: today)).items.map(\.id)
        let after = try #require(TimelineLayout(events: [timed("Run", 7 * 60, 8 * 60)] + later, dayStart: today))
            .items.filter { $0.event.title != "Run" }.map(\.id)
        #expect(before == after)
        #expect(before == later.map(\.occurrenceKey))
    }

    // MARK: EL-10

    @Test func el10DeletedElsewhereWritesNothing() throws {
        let t = CalTask(title: "Read", dueDay: today, categoryID: CalCategory.personalID)
        let s = store(tasks: [t])
        let m = Fixture.model(.edit(t.itemID), store: s)
        m.draft.setTitle("Read a book")
        s.delete(t) // another device
        guard case let .saved(toast?) = m.requestSave() else { Issue.record("expected the gone toast"); return }
        #expect(toast.text == L.itemGone && toast.action == nil)
        #expect(m.isMissing)
        #expect(s.task(id: t.id) == nil, "not re-created")
        #expect(s.tasks.isEmpty)
    }

    @Test func el10DeleteOfAGoneEventWritesNothing() throws {
        let e = rich()
        let s = store([e])
        let m = edit(e, in: s)
        s.delete(e)
        guard case let .saved(toast?) = m.requestDelete() else { Issue.record("expected the gone toast"); return }
        #expect(toast.text == L.itemGone)
        #expect(m.isMissing)
    }

    /// A failed edit (the store returns nothing) shows no "Added" toast with a dead Undo.
    @Test func el10FailedEditShowsNoAddedToast() {
        let e = rich()
        let s = FailingSaveStore(base: store([e]))
        let m = edit(e, in: s)
        m.draft.setTitle("Planning v2")
        guard case let .saved(toast) = m.requestSave() else { Issue.record("expected a save"); return }
        #expect(toast == nil)
    }

    // MARK: EL-11

    @Test func el11NamesAreCappedByTheEngine() {
        let prefs = PrefsStore()
        SettingsHomeModel.commitName("Bartholomew Montgomery-Fitzwilliam III", prefsStore: prefs)
        #expect(prefs.prefs.name.count <= SettingsHomeModel.nameLimit)
        #expect(prefs.prefs.name == "Bartholomew Montgomery-F")

        let onboarding = OnboardingModel(name: String(repeating: "가", count: 40))
        onboarding.leave(to: .apple, prefsStore: prefs)
        #expect(prefs.prefs.name.count == SettingsHomeModel.nameLimit)

        let fresh = PrefsStore()
        SettingsHomeModel.adoptSignInName("Maximilianus-Alexandros Christophoros", prefsStore: fresh)
        #expect(fresh.prefs.name.count <= SettingsHomeModel.nameLimit)
        SettingsHomeModel.adoptSignInName("Noor", prefsStore: fresh)
        #expect(fresh.prefs.name.hasPrefix("Maximilianus"), "a saved name is kept")
    }

    // MARK: EL-13

    @Test func el13LongEventsNameTheirEndDay() {
        let e = timed("Offsite", 9 * 60, 2 * 1440 + 17 * 60)
        let m = edit(e, in: store([e]))
        #expect(m.timeChip == "9:00 – 17:00 (+2 days)")
        let overnight = timed("Night bus", 22 * 60, 1440 + 60)
        #expect(edit(overnight, in: store([overnight])).timeChip == "22:00 – 1:00 (+1 day)")
    }

    // MARK: EL-14

    @Test func el14DoubleTapAsksOnce() async {
        var asks = 0
        var services = SettingsServices.placeholder
        services.requestCalendarAccess = { asks += 1; await Task.yield(); return .fullAccess }
        let page = CalendarsPageModel()
        page.requestAccess(services)
        page.requestAccess(services)
        #expect(page.isAsking)
        for _ in 0..<50 where page.isAsking { await Task.yield() }
        #expect(asks == 1)
        #expect(!page.isAsking)
    }

    // MARK: EL-15

    /// (a) Ticking an overdue task in the Calendar agenda gives the Done toast with Undo.
    @Test func el15aAgendaTickOfALateTaskOffersUndo() throws {
        let late = CalTask(title: "Pay rent", dueDay: clock.day(today, plus: -1), categoryID: CalCategory.homeID)
        let s = store(tasks: [late])
        let log = ToastLog()
        AgendaTaskRow.toggle(late, store: s, clock: clock, effects: .immediate { log.items.append($0) })
        let toast = try #require(log.items.first)
        #expect(toast.actionTitle != nil)
        #expect(s.task(id: late.id)?.isDone == true)
        toast.action?()
        #expect(s.task(id: late.id)?.isDone == false)
        // Today's own tasks: no toast (as on Today).
        let mine = CalTask(title: "Read", dueDay: today, categoryID: CalCategory.personalID)
        s.save(mine)
        AgendaTaskRow.toggle(mine, store: s, clock: clock, effects: .immediate { log.items.append($0) })
        #expect(log.items.count == 1)
    }

    /// (b) Delete account resets the account in the engine, whatever view runs it.
    @Test func el15bDeleteAccountResetsTheAccount() async {
        let storage = MemoryAccountStorage()
        storage.appleUserID = "apple.user"
        storage.hasOnboarded = true
        let account = AccountStore(storage: storage) { _ in .authorized }
        var services = SettingsServices.placeholder
        services.deleteAllData = {}
        let model = DeleteAccountModel()
        var deleted = false
        model.delete(services: services, prefsStore: PrefsStore(), account: account, clock: clock,
                     showToast: ShowToastAction { _ in }, onDeleted: { deleted = true })
        for _ in 0..<50 where !deleted { await Task.yield() }
        #expect(deleted)
        #expect(!account.isSignedIn && !account.hasOnboarded)
        #expect(account.farewellMessage != nil)
    }

    /// (c) Paging stops at the picker's years.
    @Test func el15cPagingIsBounded() {
        let model = CalendarModel()
        var c = DateComponents(year: 2300, month: 12, day: 5)
        let last = clock.calendar.date(from: c)!
        #expect(!model.canPage(1, selection: last, clock: clock))
        #expect(model.canPage(-1, selection: last, clock: clock))
        let move = model.page(1, selection: last, clock: clock)
        #expect(CalendarModel.selection(after: move) <= last)
        c = DateComponents(year: 1900, month: 1, day: 5)
        #expect(!model.canPage(-1, selection: clock.calendar.date(from: c)!, clock: clock))
        let picker = MonthPickerModel(shownMonth: last, year: 2300, clock: clock)
        #expect(!picker.canGoForward && picker.canGoBack)
    }

    // MARK: EL-16

    /// A save right after the sheet opened (status not read yet): the status is read first, the
    /// prompt comes, then the write and the toast.
    @Test func el16UnreadStatusAsksBeforeTheWrite() async {
        let m = Fixture.model(.new(kind: .event, day: today, time: nil))
        m.draft.setTitle("Lunch")
        #expect(m.notificationStatus == .unknown)
        var order: [String] = []
        let notifications = EditorNotifications(
            status: { order.append("status"); return .notDetermined },
            request: { order.append("prompt"); return .allowed })
        var finished: [Toast?] = []
        m.save(notifications: notifications) { order.append("write"); finished.append($0) }
        #expect(finished.isEmpty)
        for _ in 0..<50 where finished.isEmpty { await Task.yield() }
        #expect(order == ["status", "prompt", "write"])
        #expect(m.store.events(on: today).contains { $0.title == "Lunch" })
    }

    /// Already allowed: read, no prompt, then the write.
    @Test func el16AllowedStatusDoesntPrompt() async {
        let m = Fixture.model(.new(kind: .event, day: today, time: nil))
        m.draft.setTitle("Lunch")
        var prompts = 0
        let notifications = EditorNotifications(status: { .allowed }, request: { prompts += 1; return .allowed })
        var finished = 0
        m.save(notifications: notifications) { _ in finished += 1 }
        for _ in 0..<50 where finished == 0 { await Task.yield() }
        #expect(finished == 1 && prompts == 0)
    }
}

/// An InMemoryStore whose event saves fail (return nil), as a store does when EventKit refuses.
@MainActor
@Observable
final class FailingSaveStore: CalendarStore {
    let base: InMemoryStore
    init(base: InMemoryStore) { self.base = base }
    var categories: [CalCategory] { base.categories }
    var tasks: [CalTask] { base.tasks }
    var somedayTasks: [CalTask] { base.somedayTasks }
    func events(in interval: DateInterval) -> [CalEvent] { base.events(in: interval) }
    func events(on day: Date) -> [CalEvent] { base.events(on: day) }
    func tasks(on day: Date) -> [CalTask] { base.tasks(on: day) }
    func overdueTasks(today: Date) -> [CalTask] { base.overdueTasks(today: today) }
    func event(id: UUID) -> CalEvent? { base.event(id: id) }
    func task(id: UUID) -> CalTask? { base.task(id: id) }
    func save(_ event: CalEvent) -> CalEvent? { nil }
    func save(_ task: CalTask) -> CalTask? { base.save(task) }
    func delete(_ event: CalEvent) -> CalEvent? { base.delete(event) }
    func delete(_ task: CalTask) -> CalTask? { base.delete(task) }
    func toggleDone(_ task: CalTask) -> CalTask { base.toggleDone(task) }
    func save(_ category: CalCategory) -> CalCategory? { base.save(category) }
    func delete(_ category: CalCategory) -> CalCategory? { base.delete(category) }
}
