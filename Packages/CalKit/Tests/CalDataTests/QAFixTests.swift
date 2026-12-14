import Foundation
import SwiftData
import Testing
import UserNotifications
@testable import CalData
import CalCore

// Regression tests for the QA report's data items (docs/qa-report.md, D-1 … D-25).

private func freshDefaults() -> UserDefaults { UserDefaults(suiteName: "CalDataQA-\(UUID().uuidString)")! }

/// A fixed clock in `zone` (Mon 7 Dec 2026, 12:00 there).
private func clock(in zone: String) -> Clock {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: zone)!
    let now = c.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 12))!
    return Clock.fixed(at: now, timeZone: c.timeZone)
}

private func midnight(_ d: Int, month: Int = 12, in clock: Clock) -> Date {
    clock.calendar.date(from: DateComponents(year: 2026, month: month, day: d))!
}

private func time(_ d: Int, _ h: Int, month: Int = 12, in clock: Clock) -> Date {
    clock.calendar.date(from: DateComponents(year: 2026, month: month, day: d, hour: h))!
}

/// Counts reschedules and how many ran at once.
@MainActor private final class RescheduleProbe {
    var runs = 0, inFlight = 0, maxInFlight = 0
    func install(on store: LiveStore, duration: Duration) {
        store.rescheduleOverride = { [self] _ in
            runs += 1
            inFlight += 1
            maxInFlight = max(maxInFlight, inFlight)
            try? await Task.sleep(for: duration)
            inFlight -= 1
        }
    }
}

@MainActor
private func waitUntil(timeout: Duration = .seconds(60), _ condition: () -> Bool) async {
    let deadline = ContinuousClock.now + timeout
    while !condition(), ContinuousClock.now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
}

@MainActor
@Suite("QA fixes: series edits and undo")
struct QASeriesTests {
    /// Weekly on Mondays at 9:00, from Mon 19 Jan 2026.
    func weekly(_ store: LiveStore) -> CalEvent {
        let e = CalEvent(title: "Planning", start: at(19, 9), end: at(19, 10), categoryID: "work", recurrence: Recurrence(.weekly))
        store.save(e)
        return store.event(id: e.id)!
    }

    // D-1
    @Test func undoOfAllEventsMoveRestoresTheDay() {
        let store = makeStore()
        let series = weekly(store)
        var moved = series
        moved.start = at(27, 10)
        moved.end = at(27, 11)
        let previous = store.save(moved, scope: .allEvents, occurrenceStart: at(26, 9))
        #expect(cal.component(.weekday, from: store.event(id: series.id)!.start) == 3) // Tuesdays now
        #expect(store.lastSeriesUndo != nil)
        #expect(store.undoLastSeriesEdit())
        #expect(store.event(id: series.id)?.start == at(19, 9))
        #expect(store.events(on: day(26)).first?.start == at(26, 9))

        // Saving the returned previous value is the same undo.
        store.save(moved, scope: .allEvents, occurrenceStart: at(26, 9))
        store.save(previous!)
        #expect(store.event(id: series.id)?.start == at(19, 9))
    }

    // D-2
    @Test func undoOfDeleteKeepsEventInCalsStore() {
        let fake = FakeCalendarSource()
        let store = makeStore(external: fake)
        let series = weekly(store)
        _ = store.delete(series, scope: .thisEvent, occurrenceStart: at(26, 9))
        store.defaultCalendarID = "work-cal" // new events now go to EventKit
        let old = store.delete(store.event(id: series.id)!)!
        #expect(store.event(id: series.id) == nil)
        store.save(old)
        #expect(fake.items.isEmpty)
        #expect(store.appEvents.map(\.id) == [series.id])
        #expect(store.events(on: day(26)).isEmpty) // the excluded day stays excluded
        #expect(store.events(on: day(2, month: 2)).count == 1)
    }

    // D-3
    @Test func movingASeriesByDaysMovesItsExclusions() {
        let store = makeStore()
        let series = weekly(store)
        _ = store.delete(series, scope: .thisEvent, occurrenceStart: at(26, 9))
        var moved = store.event(id: series.id)!
        moved.start = at(20, 9)
        moved.end = at(20, 10)
        store.save(moved, scope: .allEvents, occurrenceStart: at(19, 9))
        #expect(store.events(on: day(27)).isEmpty) // Tue 27 is the moved exclusion
        #expect(store.events(on: day(3, month: 2)).count == 1)
        #expect(store.events(on: day(20)).count == 1)
    }
}

@MainActor
@Suite("QA fixes: floating days and time zones")
struct QATimeZoneTests {
    let seoul = clock(in: "Asia/Seoul")
    let london = clock(in: "Europe/London")

    // D-4
    @Test func dateOnlyValuesKeepTheirDayAfterFlyingWest() throws {
        let container = CalDataContainer.inMemory()
        let store = LiveStore(container: container, clock: seoul, defaults: freshDefaults())
        let task = CalTask(title: "Visa form", dueDay: midnight(8, in: seoul), categoryID: "home")
        let trip = CalEvent(title: "Trip", start: midnight(8, in: seoul), end: midnight(9, in: seoul), isAllDay: true, categoryID: "personal")
        // Mondays at 10:00 KST (01:00 in London, still Monday), until Mon 28 Dec; 14 Dec removed.
        let series = CalEvent(title: "Call", start: time(7, 10, in: seoul), end: time(7, 11, in: seoul), categoryID: "work",
                              recurrence: Recurrence(.weekly, end: .on(midnight(28, in: seoul))))
        store.save(task)
        store.save(trip)
        store.save(series)
        _ = store.delete(series, scope: .thisEvent, occurrenceStart: time(14, 10, in: seoul))

        store.clock = london
        #expect(store.task(id: task.id)?.dueDay == midnight(8, in: london))
        #expect(store.tasks(on: midnight(8, in: london)).map(\.id) == [task.id])
        #expect(store.overdueTasks(today: midnight(7, in: london)).isEmpty)
        let allDay = try #require(store.event(id: trip.id))
        #expect(allDay.start == midnight(8, in: london))
        #expect(allDay.end == midnight(9, in: london))
        #expect(store.events(on: midnight(9, in: london)).allSatisfy { $0.id != trip.id }) // one day, not two
        #expect(store.event(id: series.id)?.recurrence?.end == .on(midnight(28, in: london)))
        #expect(store.events(on: midnight(14, in: london)).isEmpty)
        #expect(store.events(on: midnight(21, in: london)).map(\.id) == [series.id])
        #expect(store.events(on: midnight(28, in: london)).map(\.id) == [series.id])

        // A device that opens the store in London reads the same days.
        let other = LiveStore(container: container, clock: london, defaults: freshDefaults())
        #expect(other.task(id: task.id)?.dueDay == midnight(8, in: london))
        #expect(other.event(id: trip.id)?.start == midnight(8, in: london))
    }

    // D-4: stores written before floating days are converted once, in the zone they were written in.
    @Test func migrationConvertsV1Rows() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "CalQA-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "Cal.store")
        let taskID = UUID(), eventID = UUID(), timedID = UUID()
        do {
            let schema = Schema(versionedSchema: CalSchemaV1.self)
            let v1 = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let ctx = ModelContext(v1)
            let t = CalSchemaV1.TaskItem(id: taskID)
            t.title = "Visa form"
            t.dueDay = midnight(8, in: seoul)
            let e = CalSchemaV1.Event(id: eventID)
            e.title = "Trip"
            e.isAllDay = true
            e.start = midnight(8, in: seoul)
            e.end = midnight(9, in: seoul)
            let timed = CalSchemaV1.Event(id: timedID)
            timed.title = "Call"
            timed.start = time(7, 10, in: seoul)
            timed.end = time(7, 11, in: seoul)
            timed.recurrenceFrequency = RecurrenceFrequency.weekly.rawValue
            timed.recurrenceEndDay = midnight(28, in: seoul)
            timed.excludedDays = [midnight(14, in: seoul)]
            ctx.insert(t)
            ctx.insert(e)
            ctx.insert(timed)
            try ctx.save()
        }
        CalMigrationPlan.legacyTimeZone = seoul.calendar.timeZone
        defer { CalMigrationPlan.legacyTimeZone = nil }
        let migrated = try CalDataContainer.make(.localOnly, url: url)
        let rows = try ModelContext(migrated).fetch(FetchDescriptor<TaskRecord>())
        #expect(rows.map(\.dayFormat) == [DayFormat.floating.rawValue])
        let store = LiveStore(container: migrated, clock: london, defaults: freshDefaults())
        #expect(store.task(id: taskID)?.dueDay == midnight(8, in: london))
        #expect(store.event(id: eventID)?.start == midnight(8, in: london))
        #expect(store.event(id: timedID)?.start == time(7, 10, in: seoul)) // timed: the instant is kept
        #expect(store.event(id: timedID)?.recurrence?.end == .on(midnight(28, in: london)))
        #expect(store.events(on: midnight(14, in: london)).isEmpty)
    }

    // D-5: event alerts are absolute; task alerts and summaries follow the wall clock.
    @Test func eventTriggersAreAbsolute() throws {
        let event = CalEvent(title: "Board", start: time(8, 10, in: seoul), end: time(8, 11, in: seoul), categoryID: "work", alertOffsets: [900])
        let task = CalTask(title: "Pills", dueDay: midnight(8, in: seoul), dueTime: DateComponents(hour: 20, minute: 0), categoryID: "home", alertOffset: 0)
        let plan = NotificationPlanner.plan(
            events: [event], tasks: [task], now: seoul.now(), clock: seoul, prefs: Prefs(morningSummary: false),
            eventsOn: { _ in [] }, tasksOn: { _ in [] }
        )
        let eventAlert = try #require(plan.first { $0.kind == .event })
        let taskAlert = try #require(plan.first { $0.kind == .task })
        let absolute = NotificationScheduler.trigger(for: eventAlert, calendar: seoul.calendar)
        #expect(absolute.dateComponents.timeZone != nil)
        // Fires at 09:45 KST wherever the phone is.
        var gmt = Calendar(identifier: .gregorian)
        gmt.timeZone = absolute.dateComponents.timeZone!
        #expect(gmt.date(from: absolute.dateComponents) == time(8, 9, in: seoul).addingTimeInterval(45 * 60))
        let floating = NotificationScheduler.trigger(for: taskAlert, calendar: seoul.calendar)
        #expect(floating.dateComponents.timeZone == nil)
        #expect(floating.dateComponents.hour == 20)
    }
}

@MainActor
@Suite("QA fixes: categories and Delete account")
struct QAAccountTests {
    func categoryRows(_ container: ModelContainer) -> [CategoryRecord] {
        (try? ModelContext(container).fetch(FetchDescriptor<CategoryRecord>())) ?? []
    }

    // D-6: two devices' seeds have the same date; neither deletes the other's.
    @Test func tiedDuplicatesAreKept() throws {
        let container = CalDataContainer.inMemory()
        let ctx = container.mainContext
        for _ in 0..<2 {
            let r = CategoryRecord(id: CalCategory.workID)
            r.apply(.work, now: .distantPast)
            ctx.insert(r)
        }
        try ctx.save()
        let store = LiveStore(container: container, clock: clock, defaults: freshDefaults())
        #expect(categoryRows(container).count { $0.id == CalCategory.workID } == 2)
        #expect(store.categories.count { $0.id == CalCategory.workID } == 1)
        // The first real change makes one newer; then the duplicate goes.
        var renamed = CalCategory.work
        renamed.name = "Studio"
        store.save(renamed)
        store.reload()
        #expect(categoryRows(container).count { $0.id == CalCategory.workID } == 1)
        #expect(store.categories.first { $0.id == CalCategory.workID }?.name == "Studio")
    }

    // D-7
    @Test func builtInsAreSeededOncePerAccount() {
        let kvs = FakeKVS()
        let first = CalDataContainer.inMemory()
        let a = LiveStore(container: first, clock: clock, defaults: freshDefaults(), accountFlags: kvs, syncsWithICloud: true)
        #expect(kvs.values[AccountFlagKey.categoriesSeeded] as? Bool == true)
        #expect(a.delete(CalCategory.health) != nil)
        #expect(kvs.values[AccountFlagKey.deletedBuiltIns] as? [String] == [CalCategory.healthID])

        // A new phone on the same account: nothing seeded before its import; the built-ins show.
        let second = CalDataContainer.inMemory()
        let b = LiveStore(container: second, clock: clock, defaults: freshDefaults(), accountFlags: kvs, syncsWithICloud: true)
        #expect(categoryRows(second).isEmpty)
        #expect(!b.categories.contains { $0.id == CalCategory.healthID })
        #expect(!b.categories.isEmpty)

        // Without iCloud (or a fresh account), the seed skips deleted built-ins.
        let local = CalDataContainer.inMemory()
        let c = LiveStore(container: local, clock: clock, defaults: freshDefaults(), accountFlags: kvs, syncsWithICloud: false)
        #expect(Set(categoryRows(local).map(\.id)) == [CalCategory.workID, CalCategory.personalID, CalCategory.homeID])
        #expect(!c.categories.contains { $0.id == CalCategory.healthID })

        // A device that seeded Health before the deletion reached it drops its untouched copy.
        let old = CalDataContainer.inMemory()
        _ = LiveStore(container: old, clock: clock, defaults: freshDefaults())
        let d = LiveStore(container: old, clock: clock, defaults: freshDefaults(), accountFlags: kvs, syncsWithICloud: true)
        #expect(!d.categories.contains { $0.id == CalCategory.healthID })

        // Undo of the delete brings it back for the account.
        a.save(CalCategory.health)
        #expect(kvs.values[AccountFlagKey.deletedBuiltIns] as? [String] == [])
    }

    // D-8 / D-9: the Delete account tombstone purges old records on every device and every read.
    @Test func tombstonePurgesRecordsFromBeforeTheDelete() throws {
        let kvs = FakeKVS()
        let container = CalDataContainer.inMemory()
        let before = LiveStore(container: container, clock: clock, defaults: freshDefaults())
        before.save(CalTask(title: "Old", dueDay: day(23), categoryID: "home"))
        before.save(CalEvent(title: "Old event", start: at(23, 12), end: at(23, 13), categoryID: "work"))
        before.save(CalCategory(id: "garden", name: "Garden", colorToken: .green, order: 9))

        kvs.set(clock.now().addingTimeInterval(60), forKey: AccountFlagKey.accountDeletedAt)
        let after = LiveStore(container: container, clock: clock, defaults: freshDefaults(), accountFlags: kvs)
        #expect(after.tasks.isEmpty)
        #expect(after.appEvents.isEmpty)
        #expect(!after.categories.contains { $0.id == "garden" })
        #expect(after.categories.contains { $0.id == CalCategory.workID }) // untouched seeds stay

        // An import that lands later with old records is purged too.
        let late = TaskRecord(id: UUID())
        late.apply(CalTask(title: "Late import", dueDay: day(23), categoryID: "home"), now: clock.now(), calendar: cal)
        let ctx = ModelContext(container)
        ctx.insert(late)
        try ctx.save()
        after.reload()
        #expect(after.tasks.isEmpty)
        // New work after the delete is kept.
        let fresh = CalDataContainer.inMemory()
        let laterClock = Clock.fixed(at: clock.now().addingTimeInterval(3_600), timeZone: cal.timeZone)
        let now = LiveStore(container: fresh, clock: laterClock, defaults: freshDefaults(), accountFlags: kvs)
        now.save(CalTask(title: "New", dueDay: day(23), categoryID: "home"))
        now.reload()
        #expect(now.tasks.map(\.title) == ["New"])
    }

    // D-16: Cal's extras for EventKit events follow the shared identifier across devices.
    @Test func externalMetaUsesSharedIdentifier() throws {
        let container = CalDataContainer.inMemory()
        let phone = FakeCalendarSource()
        phone.items = [ExternalEvent(identifier: "local-A", calendarID: "work-cal", title: "Sync", start: at(23, 15), end: at(23, 16),
                                     isAllDay: false, alertOffsets: [], recurrence: nil, sharedIdentifier: "shared-1")]
        let a = LiveStore(container: container, clock: clock, external: phone, defaults: freshDefaults())
        var e = try #require(a.events(on: day(23)).first { $0.title == "Sync" })
        e.categoryID = CalCategory.healthID
        a.save(e)
        let keys = try ModelContext(container).fetch(FetchDescriptor<ExternalMetaRecord>()).map(\.externalIdentifier)
        #expect(keys == ["shared-1"])

        // A restored phone: a new local id, the same shared id.
        let restored = FakeCalendarSource()
        restored.items = [ExternalEvent(identifier: "local-B", calendarID: "work-cal", title: "Sync", start: at(23, 15), end: at(23, 16),
                                        isAllDay: false, alertOffsets: [], recurrence: nil, sharedIdentifier: "shared-1")]
        let b = LiveStore(container: container, clock: clock, external: restored, defaults: freshDefaults())
        #expect(b.events(on: day(23)).first { $0.title == "Sync" }?.categoryID == CalCategory.healthID)
        #expect(b.itemCount(inCategory: CalCategory.healthID) == 1)
    }

    @Test func legacyMetaIsRekeyedOnSave() throws {
        let container = CalDataContainer.inMemory()
        let legacy = ExternalMetaRecord(externalIdentifier: "local-A")
        ExternalMetaValue(categoryID: CalCategory.homeID, iconName: nil, iconIsAuto: true, doNotDisturb: false).apply(to: legacy, now: at(20, 9))
        container.mainContext.insert(legacy)
        try container.mainContext.save()
        let phone = FakeCalendarSource()
        phone.items = [ExternalEvent(identifier: "local-A", calendarID: "work-cal", title: "Sync", start: at(23, 15), end: at(23, 16),
                                     isAllDay: false, alertOffsets: [], recurrence: nil, sharedIdentifier: "shared-1")]
        let store = LiveStore(container: container, clock: clock, external: phone, defaults: freshDefaults())
        var e = try #require(store.events(on: day(23)).first)
        #expect(e.categoryID == CalCategory.homeID) // still read under the old key
        e.doNotDisturb = true
        store.save(e)
        let rows = try ModelContext(container).fetch(FetchDescriptor<ExternalMetaRecord>())
        #expect(rows.map(\.externalIdentifier) == ["shared-1"])
        #expect(store.events(on: day(23)).first?.categoryID == CalCategory.homeID)
        #expect(store.events(on: day(23)).first?.doNotDisturb == true)
    }

    // D-25: resetting prefs writes nothing to iCloud.
    @Test func defaultPrefsAreNotWrittenToICloud() {
        let kvs = FakeKVS()
        let store = PrefsStore(Prefs(name: "Noor", weekStart: 2))
        let sync = PrefsPersistence(store: store, defaults: freshDefaults(), cloud: kvs)
        sync.start()
        store.prefs.hour24 = true
        #expect(!kvs.values.isEmpty)
        sync.eraseAll()
        #expect(kvs.values.isEmpty)
        store.prefs = Prefs() // what Settings did after Delete account
        #expect(kvs.values.isEmpty)
        store.prefs.name = "Mina"
        #expect(Set(kvs.values.keys) == ["prefs.name"])
    }
}

@MainActor
@Suite("QA fixes: notifications and reloads")
struct QANotificationTests {
    // D-10: one reschedule at a time; requests during a run cause exactly one more.
    @Test func reschedulesAreSerialized() async {
        let store = makeStore()
        let probe = RescheduleProbe()
        probe.install(on: store, duration: .milliseconds(400))
        store.refreshNotifications(mayAsk: false)
        await waitUntil { probe.inFlight == 1 }
        for _ in 0..<3 { store.refreshNotifications(mayAsk: false) }
        await waitUntil { probe.runs == 2 && probe.inFlight == 0 }
        try? await Task.sleep(for: .milliseconds(400))
        #expect(probe.maxInFlight == 1)
        #expect(probe.runs == 2)
    }

    // D-15: nothing is scheduled after Delete account until the user acts again.
    @Test func deleteAccountPausesNotifications() async throws {
        let defaults = freshDefaults()
        let store = LiveStore(container: CalDataContainer.inMemory(), clock: clock, defaults: defaults)
        let probe = RescheduleProbe()
        probe.install(on: store, duration: .zero)
        try store.deleteAllData()
        #expect(store.notificationsPaused)
        store.reload()
        store.prefsDidChange(Prefs()) // Delete account's own prefs reset: the baseline
        try? await Task.sleep(for: .milliseconds(400))
        #expect(probe.runs == 0)
        // Survives relaunch.
        #expect(LiveStore(container: CalDataContainer.inMemory(), clock: clock, defaults: defaults).notificationsPaused)

        // A changed setting resumes.
        store.prefsDidChange(Prefs(name: "Noor"))
        #expect(!store.notificationsPaused)
        await waitUntil { probe.runs == 1 }
        #expect(probe.runs == 1)

        // So does a local write.
        store.pauseNotifications()
        store.save(CalTask(title: "New", dueDay: day(23), categoryID: "home"))
        #expect(!store.notificationsPaused)
        #expect(defaults.object(forKey: LiveStore.Keys.notificationsPaused) == nil)
    }

    // D-14: another context's save (a CloudKit import) is read in the background and adopted.
    @Test func backgroundReloadAdoptsImports() async throws {
        let store = makeStore()
        let r = TaskRecord(id: UUID())
        r.apply(CalTask(title: "From iPad", dueDay: day(23), categoryID: "home"), now: at(23, 9), calendar: cal)
        let ctx = ModelContext(store.container)
        ctx.insert(r)
        try ctx.save()
        store.refreshFromStore()
        #expect(store.tasks.isEmpty) // not read on the main actor right away
        await waitUntil { !store.tasks.isEmpty }
        #expect(store.tasks.map(\.title) == ["From iPad"])
    }
}
