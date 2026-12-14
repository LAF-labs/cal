import Foundation
import Testing
import SwiftData
@testable import CalData
import CalCore

@MainActor
@Suite("LiveStore")
struct LiveStoreTests {
    @Test func seedsDefaultCategories() {
        let store = makeStore()
        #expect(store.categories.map(\.id) == ["work", "personal", "home", "health"])
    }

    @Test func persistsAcrossStoreInstances() {
        let container = CalDataContainer.inMemory()
        let a = LiveStore(container: container, clock: clock)
        let task = CalTask(title: "Call Grandma", dueDay: at(23, 15), categoryID: "personal")
        a.save(task)
        a.save(CalEvent(title: "Lunch", start: at(23, 12), end: at(23, 13), categoryID: "personal", alertOffsets: [900]))
        let b = LiveStore(container: container, clock: clock)
        #expect(b.tasks.map(\.title) == ["Call Grandma"])
        #expect(b.tasks.first?.dueDay == day(23)) // normalised to start of day
        #expect(b.events(on: day(23)).map(\.title) == ["Lunch"])
        #expect(b.events(on: day(23)).first?.alertOffsets == [900])
    }

    @Test func duplicateCategoriesFromSyncAreMerged() throws {
        let container = CalDataContainer.inMemory()
        _ = LiveStore(container: container, clock: clock)
        // Another device's seed arrives through CloudKit, plus the user's rename from it.
        let ctx = container.mainContext
        let renamed = CategoryRecord(id: "work")
        renamed.apply(CalCategory(id: "work", name: "Studio", colorToken: .blue, order: 0), now: at(20, 9))
        ctx.insert(renamed)
        try ctx.save()
        let store = LiveStore(container: container, clock: clock)
        #expect(store.categories.count == 4)
        #expect(store.category(id: "work")?.name == "Studio")
    }

    // MARK: Undo-friendly mutations

    @Test func saveReturnsPreviousValue() {
        let store = makeStore()
        var task = CalTask(title: "Draft", dueDay: day(23), categoryID: "work")
        #expect(store.save(task) == nil)
        let saved = store.task(id: task.id)!
        task = saved
        task.title = "Final"
        let previous = store.save(task)
        #expect(previous?.title == "Draft")
        store.save(previous!) // undo
        #expect(store.task(id: task.id)?.title == "Draft")
    }

    @Test func deleteReturnsItemAndUndoRestoresIt() {
        let store = makeStore()
        let event = CalEvent(title: "Dentist", start: at(24, 10), end: at(24, 11), categoryID: "health")
        store.save(event)
        let deleted = store.delete(event)
        #expect(deleted == event)
        #expect(store.events(on: day(24)).isEmpty)
        store.save(deleted!)
        #expect(store.events(on: day(24)) == [event])
    }

    @Test func toggleDoneStampsAndUndoes() {
        let store = makeStore()
        let task = CalTask(title: "Stretch", dueDay: day(23), categoryID: "health", order: 1)
        store.save(task)
        let before = store.toggleDone(task)
        #expect(before.isDone == false)
        #expect(store.task(id: task.id)?.isDone == true)
        #expect(store.task(id: task.id)?.doneAt == clock.now())
        store.save(before)
        #expect(store.task(id: task.id)?.isDone == false)
        #expect(store.task(id: task.id)?.doneAt == nil)
    }

    @Test func newTasksGoToTheEnd() {
        let store = makeStore()
        store.save(CalTask(title: "A", dueDay: day(23), categoryID: "work"))
        store.save(CalTask(title: "B", dueDay: day(23), categoryID: "work"))
        #expect(store.tasks(on: day(23)).map(\.title) == ["A", "B"])
    }

    // MARK: Overdue rollover

    @Test func overdueRolloverAndUndo() {
        let store = makeStore()
        let late1 = CalTask(title: "Send invoice", dueDay: day(21), categoryID: "work", order: 1)
        let late2 = CalTask(title: "Book dentist", dueDay: day(22), dueTime: DateComponents(hour: 18, minute: 0), categoryID: "health", order: 2)
        let doneLate = CalTask(title: "Old done", dueDay: day(20), categoryID: "home", isDone: true, order: 3)
        let todays = CalTask(title: "Today", dueDay: day(23), categoryID: "home", order: 7)
        let someday = CalTask(title: "Someday", categoryID: "home", order: 4)
        [late1, late2, doneLate, todays, someday].forEach { store.save($0) }

        #expect(store.overdueTasks(today: day(23)).map(\.title) == ["Send invoice", "Book dentist"])

        let snapshot = store.moveOverdue(to: clock.today)
        #expect(snapshot.map(\.title) == ["Send invoice", "Book dentist"])
        #expect(store.overdueTasks(today: day(23)).isEmpty)
        // Moved after today's existing tasks, keeping their time; done and someday untouched.
        #expect(store.tasks(on: day(23)).map(\.title) == ["Today", "Send invoice", "Book dentist"])
        #expect(store.task(id: late2.id)?.dueTime?.hour == 18)
        #expect(store.task(id: doneLate.id)?.dueDay == day(20))
        #expect(store.task(id: someday.id)?.dueDay == nil)

        store.restore(snapshot)
        #expect(store.overdueTasks(today: day(23)).map(\.title) == ["Send invoice", "Book dentist"])
    }

    // MARK: Sorting

    @Test func eventsAllDayFirstThenByTime() {
        let store = makeStore()
        store.save(CalEvent(title: "Lunch", start: at(23, 12), end: at(23, 13), categoryID: "personal"))
        store.save(CalEvent(title: "Standup", start: at(23, 9), end: at(23, 9, 15), categoryID: "work"))
        store.save(CalEvent(title: "Birthday", start: day(23), end: day(24), isAllDay: true, categoryID: "home"))
        #expect(store.events(on: day(23)).map(\.title) == ["Birthday", "Standup", "Lunch"])
    }

    @Test func displayOrderSinksDoneAndPutsTimedFirst() {
        let tasks = [
            CalTask(title: "Untimed", dueDay: day(23), categoryID: "work", order: 1),
            CalTask(title: "Done timed", dueDay: day(23), dueTime: DateComponents(hour: 8, minute: 0), categoryID: "work", isDone: true, order: 2),
            CalTask(title: "Evening", dueDay: day(23), dueTime: DateComponents(hour: 18, minute: 0), categoryID: "work", order: 3),
            CalTask(title: "Morning", dueDay: day(23), dueTime: DateComponents(hour: 10, minute: 0), categoryID: "work", order: 4),
            CalTask(title: "Yesterday", dueDay: day(22), categoryID: "work", order: 5),
        ]
        #expect(tasks.sorted(by: CalSort.tasksForDisplay).map(\.title) == ["Yesterday", "Morning", "Evening", "Untimed", "Done timed"])
    }

    // MARK: Categories

    @Test func deletingACategoryMovesItsItems() {
        let store = makeStore()
        let task = CalTask(title: "Water plants", dueDay: day(23), categoryID: "home")
        let event = CalEvent(title: "Plumber", start: at(23, 14), end: at(23, 15), categoryID: "home")
        store.save(task)
        store.save(event)
        let result = store.deleteCategory(store.category(id: "home")!, moveItemsTo: "work")
        #expect(result?.category.id == "home")
        #expect(store.categories.map(\.id) == ["work", "personal", "health"])
        #expect(store.task(id: task.id)?.categoryID == "work")
        #expect(store.event(id: event.id)?.categoryID == "work")
        #expect(result?.tasks.map(\.id) == [task.id])
    }

    // MARK: Recurring app events

    @Test func seriesExpandAndScopedEditsUndo() {
        let store = makeStore()
        let standup = CalEvent(title: "Standup", start: at(19, 9), end: at(19, 9, 15), categoryID: "work", recurrence: Recurrence(.weekdays))
        store.save(standup)
        #expect(store.events(on: day(24)).isEmpty) // Saturday
        #expect(store.events(on: day(26)).first?.start == at(26, 9))
        #expect(store.events(on: day(26)).first?.id == standup.id)

        // Move only Friday's.
        var friday = store.events(on: day(23)).first!
        friday.start = at(23, 11)
        friday.end = at(23, 11, 15)
        let previous = store.save(friday, scope: .thisEvent, occurrenceStart: at(23, 9))
        var stamped = standup
        stamped.timeZoneID = cal.timeZone.identifier // a timed series keeps the zone it was made in (DS-2)
        #expect(previous == stamped)
        #expect(store.events(on: day(23)).map(\.start) == [at(23, 11)])
        #expect(store.events(on: day(23)).first?.id != standup.id)
        #expect(store.events(on: day(22)).map(\.start) == [at(22, 9)])

        #expect(store.undoLastSeriesEdit())
        #expect(store.events(on: day(23)).map(\.start) == [at(23, 9)])
        #expect(store.events(on: day(23)).map(\.id) == [standup.id])

        // Delete this and following.
        store.delete(store.events(on: day(22)).first!, scope: .futureEvents, occurrenceStart: at(22, 9))
        #expect(store.events(on: day(21)).count == 1)
        #expect(store.events(on: day(22)).isEmpty)
        #expect(store.events(on: day(27)).isEmpty)
    }

    @Test func plainSaveOfAnOccurrenceKeepsSeriesDays() {
        let store = makeStore()
        let yoga = CalEvent(title: "Yoga", start: at(20, 18), end: at(20, 19), categoryID: "health", recurrence: Recurrence(.weekly))
        store.save(yoga)
        var occ = store.events(on: day(27)).first!
        occ.start = at(27, 19)
        occ.end = at(27, 20)
        store.save(occ)
        #expect(store.event(id: yoga.id)?.start == at(20, 19))
        #expect(store.events(on: day(3, month: 2)).first?.start == at(3, 19, month: 2))
    }
}

@MainActor
@Suite("LiveStore + EventKit")
struct ExternalEventTests {
    func setup() -> (LiveStore, FakeCalendarSource) {
        let source = FakeCalendarSource()
        source.items = [
            ExternalEvent(identifier: "ek-1", calendarID: "work-cal", title: "Client call", start: at(23, 15), end: at(23, 16), alertOffsets: [600]),
            ExternalEvent(identifier: "ek-hol", calendarID: "holidays", title: "Holiday", start: day(26), end: day(27), isAllDay: true, isReadOnly: true),
            ExternalEvent(identifier: "ek-rec", calendarID: "work-cal", title: "1:1", start: at(19, 14), end: at(19, 14, 30), recurrence: Recurrence(.weekly)),
            ExternalEvent(identifier: "ek-rec", calendarID: "work-cal", title: "1:1", start: at(26, 14), end: at(26, 14, 30), recurrence: Recurrence(.weekly)),
        ]
        return (makeStore(external: source), source)
    }

    @Test func mergesExternalEventsWithAppEvents() {
        let (store, _) = setup()
        store.save(CalEvent(title: "Lunch", start: at(23, 12), end: at(23, 13), categoryID: "personal"))
        let today = store.events(on: day(23))
        #expect(today.map(\.title) == ["Lunch", "Client call"])
        let call = today[1]
        #expect(call.externalIdentifier == "ek-1")
        #expect(call.categoryID == "work") // blue calendar → blue category
        #expect(call.id == LiveStore.stableID(for: "ek-1"))
        #expect(store.event(id: call.id)?.title == "Client call")
        #expect(store.events(on: day(26)).first { $0.title == "Holiday" }?.isReadOnly == true)
    }

    @Test func hiddenCalendarsAreFilteredOut() {
        let (store, _) = setup()
        store.hiddenCalendarIDs = ["holidays"]
        #expect(store.events(on: day(26)).map(\.title) == ["1:1"])
    }

    @Test func noAccessMeansNoExternalEvents() {
        let source = FakeCalendarSource()
        source.access = .denied
        source.items = [ExternalEvent(identifier: "x", calendarID: "work-cal", title: "Hidden", start: at(23, 9), end: at(23, 10))]
        let store = makeStore(external: source)
        #expect(store.events(on: day(23)).isEmpty)
        #expect(store.calendarAccess == .denied)
    }

    @Test func editWritesThroughEventKit() {
        let (store, source) = setup()
        var call = store.events(on: day(23)).first { $0.title == "Client call" }!
        call.title = "Client call (moved)"
        call.start = at(23, 16)
        call.end = at(23, 17)
        let previous = store.save(call)
        #expect(previous?.title == "Client call")
        #expect(source.updates.count == 1)
        #expect(source.updates[0].span == .thisEvent)
        #expect(source.updates[0].update.alertOffsets == nil) // unchanged → untouched
        #expect(store.events(on: day(23)).first { $0.externalIdentifier == "ek-1" }?.title == "Client call (moved)")
    }

    @Test func recurringScopesMapToSpans() {
        let (store, source) = setup()
        var occ = store.events(on: day(26)).first { $0.title == "1:1" }!
        occ.title = "1:1 (this)"
        store.save(occ, scope: .thisEvent, occurrenceStart: at(26, 14))
        #expect(source.updates.last?.span == .thisEvent)
        #expect(source.updates.last?.occurrenceStart == at(26, 14))

        occ.title = "1:1 (future)"
        store.save(occ, scope: .futureEvents, occurrenceStart: at(26, 14))
        #expect(source.updates.last?.span == .futureEvents)
        #expect(source.updates.last?.occurrenceStart == at(26, 14))

        // All events: through the first occurrence, moved to the new time on the series' own day.
        occ.title = "1:1 (all)"
        occ.start = at(26, 15)
        occ.end = at(26, 15, 30)
        store.save(occ, scope: .allEvents, occurrenceStart: at(26, 14))
        #expect(source.updates.last?.span == .futureEvents)
        #expect(source.updates.last?.occurrenceStart == nil)
        #expect(source.updates.last?.update.start == at(19, 15))

        store.delete(occ, scope: .allEvents, occurrenceStart: at(26, 14))
        #expect(source.deletes.last?.span == .futureEvents)
        #expect(source.deletes.last?.occurrenceStart == nil)
    }

    @Test func readOnlyCalendarsRejectEditsButKeepAppChoices() {
        let (store, source) = setup()
        var errors: [DataError] = []
        store.onError = { errors.append($0) }
        var holiday = store.events(on: day(26)).first { $0.title == "Holiday" }!

        holiday.title = "Renamed"
        #expect(store.save(holiday) == nil)
        #expect(errors == [.readOnlyCalendar])
        #expect(source.updates.isEmpty)
        #expect(store.delete(holiday) == nil)
        #expect(source.deletes.isEmpty)

        // Category and icon are ours, so they work even on read-only calendars.
        holiday.title = "Holiday"
        holiday.categoryID = "personal"
        holiday.iconName = "gift"
        holiday.iconIsAuto = false
        #expect(store.save(holiday) != nil)
        let shown = store.events(on: day(26)).first { $0.title == "Holiday" }!
        #expect(shown.categoryID == "personal")
        #expect(shown.resolvedIconName == "gift")
    }

    @Test func eventKitFailureRollsBackAndReports() {
        let (store, source) = setup()
        var errors: [DataError] = []
        store.onError = { errors.append($0) }
        source.failNextWrite = true
        var call = store.events(on: day(23)).first { $0.title == "Client call" }!
        call.title = "Nope"
        #expect(store.save(call) == nil)
        #expect(errors == [.externalSaveFailed("boom")])
        #expect(store.lastError == .externalSaveFailed("boom"))
        #expect(store.events(on: day(23)).first { $0.externalIdentifier == "ek-1" }?.title == "Client call")
        store.clearError()
        #expect(store.lastError == nil)
    }

    @Test func externalChangesRefreshTheCache() {
        let (store, source) = setup()
        #expect(store.events(on: day(23)).count == 1)
        source.items.append(ExternalEvent(identifier: "ek-2", calendarID: "work-cal", title: "New", start: at(23, 17), end: at(23, 18)))
        #expect(store.events(on: day(23)).count == 1) // cached
        source.onChange?()
        #expect(store.events(on: day(23)).count == 2)
    }
}

@MainActor
@Suite("Settings support")
struct SettingsSupportTests {
    @Test func categoryDeletionWithChosenTarget() {
        let source = FakeCalendarSource()
        source.items = [ExternalEvent(identifier: "ek-1", calendarID: "work-cal", title: "Client call", start: at(23, 15), end: at(23, 16))]
        let store = makeStore(external: source)
        store.save(CalTask(title: "Water plants", dueDay: day(23), categoryID: "home"))
        store.save(CalTask(title: "Fix light", categoryID: "home"))
        // A series that started long ago still counts (outside any window).
        store.save(CalEvent(title: "Cleaning", start: at(20, 10, year: 2020), end: at(20, 11, year: 2020), categoryID: "home", recurrence: Recurrence(.weekly)))
        var call = store.events(on: day(23)).first { $0.externalIdentifier != nil }!
        call.categoryID = "home"
        store.save(call)
        #expect(store.itemCount(inCategory: "home") == 4) // 2 tasks + 1 series + 1 external choice
        #expect(store.itemCount(inCategory: "health") == 0)

        let home = store.category(id: "home")!
        #expect(store.deleteCategory(home, moveItemsTo: "home") == nil)
        #expect(store.deleteCategory(home, moveItemsTo: "nope") == nil)

        let result = store.deleteCategory(home, moveItemsTo: "health")!
        #expect(result.tasks.count == 2)
        #expect(result.events.map(\.title) == ["Cleaning", "Client call"])
        #expect(result.events.allSatisfy { $0.categoryID == "home" })
        #expect(store.itemCount(inCategory: "health") == 4)
        #expect(store.events(on: day(23)).first { $0.externalIdentifier != nil }?.categoryID == "health")
        #expect(store.tasks.allSatisfy { $0.categoryID == "health" })

        // Undo: category, then each task and event.
        store.save(result.category)
        result.tasks.forEach { store.save($0) }
        result.events.forEach { store.save($0) }
        #expect(store.itemCount(inCategory: "home") == 4)
        #expect(store.events(on: day(23)).first { $0.externalIdentifier != nil }?.categoryID == "home")

        // The last category can't go.
        for id in ["work", "personal", "home"] { store.delete(store.category(id: id)!) }
        #expect(store.categories.map(\.id) == ["health"])
        #expect(store.delete(store.category(id: "health")!) == nil)
    }

    @Test func unknownSyncedColourFallsBackToBlue() throws {
        let container = CalDataContainer.inMemory()
        let ctx = container.mainContext
        let r = CategoryRecord(id: "future")
        r.name = "Future"
        r.colorToken = "ultraviolet"
        r.order = 9
        ctx.insert(r)
        try ctx.save()
        let store = LiveStore(container: container, clock: clock)
        #expect(store.category(id: "future")?.colorToken == .blue)
        #expect(CalendarColorMatcher.category(forHex: "#F2BC6B", in: [CalCategory(id: "a", name: "A", colorToken: .amber, order: 0), .work]) == "a")
    }

    @Test func newEventsGoToTheDefaultCalendar() {
        let source = FakeCalendarSource()
        let store = makeStore(external: source)
        store.defaultCalendarID = "work-cal"
        let event = CalEvent(title: "Review", start: at(24, 10), end: at(24, 11), categoryID: "personal", alertOffsets: [900])
        #expect(store.save(event) == nil)
        #expect(store.appEvents.isEmpty)
        #expect(source.items.map(\.title) == ["Review"])
        #expect(source.items.first?.alertOffsets == [900])
        let shown = store.events(on: day(24)).first
        #expect(shown?.externalIdentifier == source.creates.last?.identifier)
        #expect(shown?.id == event.id, "the re-read event keeps the caller's id")
        #expect(shown?.categoryID == "personal") // our choice, not the calendar colour
        // Undo by the caller's id still finds it.
        #expect(store.delete(event) != nil)
        #expect(source.items.isEmpty)
    }

    @Test func defaultCalendarFallsBackToCal() {
        let source = FakeCalendarSource()
        let store = makeStore(external: source)
        let e1 = CalEvent(title: "A", start: at(24, 10), end: at(24, 11), categoryID: "work")
        store.defaultCalendarID = "holidays" // read-only
        store.save(e1)
        store.defaultCalendarID = "gone"
        let e2 = CalEvent(title: "B", start: at(24, 12), end: at(24, 13), categoryID: "work")
        store.save(e2)
        source.access = .writeOnly
        store.refreshExternal()
        store.defaultCalendarID = "work-cal"
        let e3 = CalEvent(title: "C", start: at(24, 14), end: at(24, 15), categoryID: "work")
        store.save(e3)
        #expect(source.items.isEmpty)
        #expect(store.appEvents.map(\.title) == ["A", "B", "C"])
    }

    @Test func defaultCalendarIsRemembered() {
        let defaults = UserDefaults(suiteName: "CalDataDefaultCal-\(UUID().uuidString)")!
        let container = CalDataContainer.inMemory()
        let a = LiveStore(container: container, clock: clock, defaults: defaults)
        a.defaultCalendarID = "work-cal"
        #expect(LiveStore(container: container, clock: clock, defaults: defaults).defaultCalendarID == "work-cal")
    }
}
