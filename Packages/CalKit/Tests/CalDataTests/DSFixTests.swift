import Foundation
import SwiftData
import Testing
import EventKit
import UserNotifications
@testable import CalData
import CalCore

// Regression tests for the data-settings items of docs/engine-qa-report.md (DS-1 … DS-21).
// They run in real zones (Seoul, Los Angeles, New York, London), not UTC, where the floating
// day maths is an identity and hides these bugs.

private func freshDefaults() -> UserDefaults { UserDefaults(suiteName: "CalDataDS-\(UUID().uuidString)")! }

private func tempDirectory() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appending(path: "CalDataDS-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

/// A fixed clock in `zone`, at `y-m-d h:00` there.
private func zoned(_ zone: String, _ y: Int = 2026, _ m: Int = 1, _ d: Int = 23, _ h: Int = 12) -> Clock {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: zone)!
    return Clock.fixed(at: c.date(from: DateComponents(year: y, month: m, day: d, hour: h))!, timeZone: c.timeZone)
}

private extension Clock {
    /// A wall-clock time in this clock's zone.
    func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }
    /// The same instant with the phone in another zone (travel).
    func moved(to zone: String) -> Clock { Clock.fixed(at: now(), timeZone: TimeZone(identifier: zone)!) }
    func hour(_ d: Date, in zone: String) -> Int {
        var c = calendar
        c.timeZone = TimeZone(identifier: zone)!
        return c.component(.hour, from: d)
    }
}

private func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = .gmt
    return c.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
}

@MainActor
private func makeStore(_ clock: Clock, container: ModelContainer = CalDataContainer.inMemory(),
                       external: ExternalCalendarSource? = nil, defaults: UserDefaults = freshDefaults(),
                       flags: CloudKeyValueStore? = nil) -> LiveStore {
    LiveStore(container: container, clock: clock, external: external, defaults: defaults, accountFlags: flags)
}

private let year = DateInterval(start: utc(2025, 12, 1), end: utc(2027, 1, 1))

// MARK: - DS-1 EventKit undo

@MainActor
@Suite("DS-1: undo of EventKit deletes and edits")
struct DSExternalUndoTests {
    let seoul = zoned("Asia/Seoul")

    func weekly(_ fake: FakeCalendarSource, id: String = "ek-s", days: [Int] = [5, 12, 19], rules: [ExternalRule]? = nil,
                unsupported: Bool = false) {
        for d in days {
            fake.items.append(ExternalEvent(
                identifier: id, calendarID: "work-cal", title: "Standup", start: seoul.at(2026, 1, d, 9), end: seoul.at(2026, 1, d, 10),
                alertOffsets: [600], recurrence: unsupported ? nil : Recurrence(.weekly), hasUnsupportedRecurrence: unsupported,
                sharedIdentifier: "shared-\(id)", location: "Room 4", notes: "Agenda", timeZoneID: "Asia/Seoul",
                rules: rules
            ))
        }
    }

    func occurrences(_ store: LiveStore, _ id: UUID) -> [CalEvent] {
        store.events(in: year).filter { $0.id == id }.sorted { $0.start < $1.start }
    }

    @Test func deletedEventComesBackInItsCalendarWithItsFields() throws {
        let fake = FakeCalendarSource()
        fake.items = [ExternalEvent(
            identifier: "ek-1", calendarID: "work-cal", title: "Dentist", start: seoul.at(2026, 1, 26, 15), end: seoul.at(2026, 1, 26, 16),
            alertOffsets: [900], sharedIdentifier: "shared-ek-1", location: "Clinic", notes: "Bring card", timeZoneID: "Asia/Seoul",
            availability: .busy, alarms: [ExternalAlarm(offset: 900), ExternalAlarm(absoluteDate: seoul.at(2026, 1, 26, 8))]
        )]
        let store = makeStore(seoul, external: fake)
        var e = try #require(store.events(in: year).first)
        e.categoryID = CalCategory.healthID
        e.iconName = "tooth"
        e.iconIsAuto = false
        store.save(e)
        e = try #require(store.event(id: e.id))

        let old = try #require(store.delete(e))
        #expect(fake.items.isEmpty)
        store.save(old) // Undo
        #expect(store.lastError == nil)
        let back = try #require(fake.items.first)
        #expect(back.calendarID == "work-cal")
        #expect(back.title == "Dentist" && back.location == "Clinic" && back.notes == "Bring card")
        #expect(back.start == e.start && back.end == e.end && back.timeZoneID == "Asia/Seoul" && back.availability == .busy)
        #expect(Set(back.alarms) == Set([ExternalAlarm(offset: 900), ExternalAlarm(absoluteDate: seoul.at(2026, 1, 26, 8))]))
        // Same Cal id, with Cal's extras.
        let restored = try #require(store.event(id: e.id))
        #expect(restored.categoryID == CalCategory.healthID && restored.iconName == "tooth")
        #expect(store.events(in: year).map(\.id) == [e.id])
    }

    /// "Convert to task" is a delete of the event plus a new task; Undo saves the event back.
    @Test func convertToTaskUndoRestoresTheEvent() throws {
        let fake = FakeCalendarSource()
        fake.items = [ExternalEvent(identifier: "ek-2", calendarID: "work-cal", title: "Call bank", start: seoul.at(2026, 1, 27, 11),
                                    end: seoul.at(2026, 1, 27, 12), sharedIdentifier: "shared-ek-2")]
        let store = makeStore(seoul, external: fake)
        let e = try #require(store.events(in: year).first)
        let old = try #require(store.delete(e, scope: .allEvents, occurrenceStart: e.start))
        let task = CalTask(title: e.title, dueDay: seoul.startOfDay(e.start), categoryID: e.categoryID)
        store.save(task)
        // Undo
        store.save(old)
        store.delete(task)
        #expect(store.lastError == nil)
        #expect(fake.items.map(\.title) == ["Call bank"])
        #expect(fake.items.first?.calendarID == "work-cal")
        #expect(store.tasks.isEmpty)
    }

    @Test func deletedSeriesWithRulesCalCantExpressComesBackWithThem() throws {
        let fake = FakeCalendarSource()
        let rules = [ExternalRule(frequency: .weekly, interval: 3, daysOfTheWeek: [.init(weekday: 2), .init(weekday: 4)])]
        weekly(fake, rules: rules, unsupported: true)
        let store = makeStore(seoul, external: fake)
        let id = try #require(store.events(in: year).first?.id)
        let e = try #require(occurrences(store, id).dropFirst().first)
        #expect(e.recurrenceIsReadOnly)
        let old = try #require(store.delete(e, scope: .allEvents, occurrenceStart: e.start))
        #expect(fake.items.isEmpty)
        store.save(old)
        #expect(store.lastError == nil)
        let created = try #require(fake.creates.last)
        #expect(created.update.rules == rules)
        #expect(created.update.start == seoul.at(2026, 1, 5, 9)) // the series' first start, not the tapped one
        #expect(created.calendarID == "work-cal")
        #expect(store.event(id: e.id) != nil)
    }

    @Test func deletedOccurrenceComesBack() throws {
        let fake = FakeCalendarSource()
        weekly(fake)
        let store = makeStore(seoul, external: fake)
        let all = occurrences(store, try #require(store.events(in: year).first?.id))
        let old = try #require(store.delete(all[1], scope: .thisEvent, occurrenceStart: all[1].start))
        #expect(fake.items.map(\.start) == [all[0].start, all[2].start])
        store.save(old)
        #expect(store.lastError == nil)
        #expect(fake.items.map(\.start).sorted() == all.map(\.start))
        #expect(fake.items.first { $0.start == all[1].start }?.title == "Standup")
    }

    @Test func deletedFollowingComeBack() throws {
        let fake = FakeCalendarSource()
        weekly(fake)
        let store = makeStore(seoul, external: fake)
        let all = occurrences(store, try #require(store.events(in: year).first?.id))
        let old = try #require(store.delete(all[1], scope: .futureEvents, occurrenceStart: all[1].start))
        #expect(fake.items.count == 1)
        store.save(old)
        #expect(store.lastError == nil)
        #expect(fake.series("ek-s").map(\.start) == all.map(\.start))
    }

    @Test func editsOfEveryScopeUndoExactly() throws {
        for scope in RecurrenceScope.allCases {
            let fake = FakeCalendarSource()
            weekly(fake)
            let before = fake.items
            let store = makeStore(seoul, external: fake)
            let all = occurrences(store, try #require(store.events(in: year).first?.id))
            var edited = all[1]
            edited.title = "Retro"
            edited.start = edited.start.addingTimeInterval(3_600)
            edited.end = edited.end.addingTimeInterval(3_600)
            let old = try #require(store.save(edited, scope: scope, occurrenceStart: all[1].start), "\(scope)")
            #expect(fake.items != before, "\(scope)")
            store.save(old)
            #expect(store.lastError == nil, "\(scope)")
            #expect(fake.items.sorted { $0.start < $1.start }.map { [$0.title, "\($0.start)", $0.identifier] }
                    == before.map { [$0.title, "\($0.start)", $0.identifier] }, "\(scope)")
        }
    }

    /// EL-3's store side: a later EventKit write leaves no stale series undo behind.
    @Test func anEventKitWriteDropsTheOldSeriesUndo() throws {
        let fake = FakeCalendarSource()
        weekly(fake)
        let store = makeStore(seoul, external: fake)
        let gym = CalEvent(title: "Gym", start: seoul.at(2026, 1, 6, 7), end: seoul.at(2026, 1, 6, 8), categoryID: "health", recurrence: Recurrence(.weekly))
        store.save(gym)
        var moved = try #require(store.event(id: gym.id))
        moved.start = moved.start.addingTimeInterval(3_600)
        moved.end = moved.end.addingTimeInterval(3_600)
        store.save(moved, scope: .allEvents, occurrenceStart: gym.start)
        #expect(store.lastSeriesUndo != nil)
        let standup = occurrences(store, try #require(store.events(in: year).first { $0.externalIdentifier != nil }?.id))
        store.delete(standup[1], scope: .thisEvent, occurrenceStart: standup[1].start)
        #expect(store.lastSeriesUndo == nil)
        #expect(!store.undoLastSeriesEdit())
        #expect(store.event(id: gym.id)?.start == moved.start)
    }
}

// MARK: - DS-2 / DS-6 timed series across zones

@MainActor
@Suite("DS-2, DS-6: timed series keep their occurrences across time zones")
struct DSSeriesZoneTests {
    let seoul = zoned("Asia/Seoul")

    func starts(_ store: LiveStore, _ id: UUID, in interval: DateInterval = DateInterval(start: utc(2026, 1, 1), end: utc(2026, 2, 1))) -> [Date] {
        store.events(in: interval).filter { $0.id == id }.map(\.start).sorted()
    }

    @Test func deletedOccurrenceStaysDeletedAfterTravel() throws {
        let container = CalDataContainer.inMemory()
        let store = makeStore(seoul, container: container)
        let e = CalEvent(title: "Standup", start: seoul.at(2026, 1, 5, 8), end: seoul.at(2026, 1, 5, 9), categoryID: "work", recurrence: Recurrence(.weekly))
        store.save(e)
        #expect(store.event(id: e.id)?.timeZoneID == "Asia/Seoul")
        store.delete(try #require(store.event(id: e.id)), scope: .thisEvent, occurrenceStart: seoul.at(2026, 1, 12, 8))
        let expected = [5, 19, 26].map { seoul.at(2026, 1, $0, 8) }
        #expect(starts(store, e.id) == expected)

        for zone in ["America/Los_Angeles", "Pacific/Auckland", "Europe/London"] {
            store.clock = seoul.moved(to: zone)
            #expect(starts(store, e.id) == expected, "\(zone), same store")
            let fresh = makeStore(seoul.moved(to: zone), container: container)
            #expect(starts(fresh, e.id) == expected, "\(zone), fresh launch")
        }
    }

    @Test func thisEventEditAbroadGetsNoTwin() throws {
        let store = makeStore(seoul)
        let e = CalEvent(title: "Standup", start: seoul.at(2026, 1, 5, 8), end: seoul.at(2026, 1, 5, 9), categoryID: "work", recurrence: Recurrence(.weekly))
        store.save(e)
        store.clock = seoul.moved(to: "America/Los_Angeles")
        var one = try #require(store.occurrence(id: e.id, start: seoul.at(2026, 1, 12, 8)))
        one.title = "Standup (moved)"
        one.start = one.start.addingTimeInterval(1_800)
        one.end = one.end.addingTimeInterval(1_800)
        store.save(one, scope: .thisEvent, occurrenceStart: seoul.at(2026, 1, 12, 8))
        let all = store.events(in: DateInterval(start: utc(2026, 1, 1), end: utc(2026, 2, 1)))
        #expect(all.filter { $0.id == e.id }.map(\.start) == [5, 19, 26].map { seoul.at(2026, 1, $0, 8) })
        #expect(all.filter { $0.title == "Standup (moved)" }.map(\.start) == [seoul.at(2026, 1, 12, 8, 30)])
        store.clock = seoul
        #expect(store.events(in: DateInterval(start: utc(2026, 1, 1), end: utc(2026, 2, 1))).count == 4)
    }

    @Test func untilDayCountsTheSameEverywhere() throws {
        let container = CalDataContainer.inMemory()
        let store = makeStore(seoul, container: container)
        let e = CalEvent(title: "Daily", start: seoul.at(2026, 1, 5, 8), end: seoul.at(2026, 1, 5, 9), categoryID: "work",
                         recurrence: Recurrence(.daily, end: .on(seoul.at(2026, 1, 10))))
        store.save(e)
        #expect(starts(store, e.id).count == 6)
        store.clock = seoul.moved(to: "America/Los_Angeles")
        #expect(starts(store, e.id).count == 6)
        #expect(starts(makeStore(seoul.moved(to: "America/Los_Angeles"), container: container), e.id).count == 6)
    }

    /// The migration: rows written before series kept their zone get the device's zone when read.
    @Test func legacyRowsWithoutAZoneAreStampedWhenRead() throws {
        let container = CalDataContainer.inMemory()
        let store = makeStore(seoul, container: container)
        let e = CalEvent(title: "Old series", start: seoul.at(2026, 1, 5, 8), end: seoul.at(2026, 1, 5, 9), categoryID: "work", recurrence: Recurrence(.weekly))
        store.save(e)
        let context = container.mainContext
        let r = try #require(try context.fetch(FetchDescriptor<EventRecord>()).first)
        r.timeZoneID = nil
        let modified = r.modifiedAt
        try context.save()
        let reread = makeStore(seoul, container: container)
        #expect(reread.event(id: e.id)?.timeZoneID == "Asia/Seoul")
        #expect(try context.fetch(FetchDescriptor<EventRecord>()).first?.modifiedAt == modified) // no sync churn
        // One-offs and all-day series stay floating.
        let oneOff = CalEvent(title: "Once", start: seoul.at(2026, 1, 6, 8), end: seoul.at(2026, 1, 6, 9), categoryID: "work")
        let allDay = CalEvent(title: "Bins", start: seoul.at(2026, 1, 6), end: seoul.at(2026, 1, 7), isAllDay: true, categoryID: "home", recurrence: Recurrence(.weekly))
        reread.save(oneOff)
        reread.save(allDay)
        #expect(reread.event(id: allDay.id)?.timeZoneID == nil)
    }

    // DS-6
    @Test func seriesKeepsItsOwnWallClockInAnotherZone() throws {
        let store = makeStore(seoul)
        let e = CalEvent(title: "Planning", start: seoul.at(2026, 3, 2, 9), end: seoul.at(2026, 3, 2, 10), categoryID: "work", recurrence: Recurrence(.weekly))
        store.save(e)
        store.clock = seoul.moved(to: "Europe/London") // BST starts 29 Mar
        let march = DateInterval(start: utc(2026, 3, 1), end: utc(2026, 4, 15))
        let hours = store.events(in: march).filter { $0.id == e.id }.map { seoul.hour($0.start, in: "Asia/Seoul") }
        #expect(hours.count == 7)
        #expect(Set(hours) == [9])
    }
}

// MARK: - DS-3 "this and following" day move

@MainActor
@Suite("DS-3: following edits shift excluded days")
struct DSFollowingShiftTests {
    @Test func followingMoveShiftsExclusions() throws {
        let seoul = zoned("Asia/Seoul")
        let store = makeStore(seoul)
        let e = CalEvent(title: "Gym", start: seoul.at(2026, 3, 2, 9), end: seoul.at(2026, 3, 2, 10), categoryID: "health", recurrence: Recurrence(.weekly))
        store.save(e)
        store.delete(try #require(store.event(id: e.id)), scope: .thisEvent, occurrenceStart: seoul.at(2026, 3, 16, 9))
        var nine = try #require(store.occurrence(id: e.id, start: seoul.at(2026, 3, 9, 9)))
        nine.start = seoul.at(2026, 3, 10, 9)
        nine.end = seoul.at(2026, 3, 10, 10)
        store.save(nine, scope: .futureEvents, occurrenceStart: seoul.at(2026, 3, 9, 9))
        let march = store.events(in: DateInterval(start: seoul.at(2026, 3, 1), end: seoul.at(2026, 4, 1))).filter { $0.title == "Gym" }
        #expect(march.map(\.start).sorted() == [seoul.at(2026, 3, 2, 9), seoul.at(2026, 3, 10, 9), seoul.at(2026, 3, 24, 9), seoul.at(2026, 3, 31, 9)])
    }
}

// MARK: - DS-4 / DS-13 store recovery

@Model final class AlienRecord {
    var name: String = ""
    init() {}
}

@MainActor
@Suite("DS-4, DS-13: store recovery", .serialized)
struct DSStoreRecoveryTests {
    @Test func lockedStoreIsLeftInPlace() throws {
        let dir = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "Cal.store")
        let bytes = Data(repeating: 0x42, count: 4_096) // unreadable while "locked"
        try bytes.write(to: file)
        let opened = CalDataContainer.open(hasICloudAccount: false, directory: dir, readHeader: { _ in
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM))
        })
        #expect(opened.recovery == .unavailable(.locked))
        #expect(opened.location == .inMemory)
        #expect(opened.recoveredStore == nil)
        #expect(try Data(contentsOf: file) == bytes)
        #expect(CalDataContainer.movedAsideStores(directory: dir).isEmpty)
    }

    @Test func newerStoreOfALocalOnlyUserIsLeftInPlace() throws {
        let dir = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "Cal.store")
        do {
            let schema = Schema([AlienRecord.self])
            let alien = try ModelContainer(for: schema, configurations: [ModelConfiguration("Cal", schema: schema, url: file, cloudKitDatabase: .none)])
            alien.mainContext.insert(AlienRecord())
            try alien.mainContext.save()
        }
        let opened = CalDataContainer.open(hasICloudAccount: false, directory: dir)
        #expect(opened.recovery == .unavailable(.newerVersion))
        #expect(FileManager.default.fileExists(atPath: file.path))
        #expect(CalDataContainer.movedAsideStores(directory: dir).isEmpty)
    }

    @Test func damagedStoreIsMovedAsideKeptAndReported() async throws {
        let dir = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data(repeating: 0x42, count: 8_192).write(to: dir.appending(path: "Cal.store"))
        let opened = CalDataContainer.open(hasICloudAccount: false, directory: dir)
        let moved = try #require(opened.recoveredStore)
        #expect(opened.recovery == .movedAside(problem: .damaged, movedTo: moved, rebuildsFromICloud: false))
        #expect(opened.recovery.needsNotice)
        #expect(CalDataContainer.movedAsideStores(directory: dir).map(\.standardizedFileURL) == [moved.standardizedFileURL])
        // A moved-aside store this version can't read says so and is kept.
        await #expect(throws: StoreRestoreError.self) { try await CalDataContainer.backup(fromMovedAside: moved) }
        #expect(FileManager.default.fileExists(atPath: moved.appending(path: "Cal.store").path))
    }

    @Test func movedAsideStoreCanBeRestored() async throws {
        let dir = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let clock = zoned("Asia/Seoul")
        do {
            let first = CalDataContainer.open(hasICloudAccount: false, directory: dir)
            let store = makeStore(clock, container: first.container)
            store.save(CalTask(title: "Local only", dueDay: clock.today, categoryID: "home"))
            store.save(CalEvent(title: "Trip", start: clock.at(2026, 2, 1, 9), end: clock.at(2026, 2, 1, 10), categoryID: "personal"))
        }
        let moved = try #require(try CalDataContainer.moveAside(dir.appending(path: "Cal.store")))
        let backup = try await CalDataContainer.backup(fromMovedAside: moved)
        #expect(backup.tasks.map(\.title) == ["Local only"])
        #expect(backup.events.map(\.title) == ["Trip"])
        #expect(FileManager.default.fileExists(atPath: moved.appending(path: "Cal.store").path)) // read from a copy

        let fresh = makeStore(clock)
        fresh.save(CalTask(title: "New since", categoryID: "work"))
        try fresh.importBackup(backup, mode: .merge)
        #expect(Set(fresh.tasks.map(\.title)) == ["Local only", "New since"])
        #expect(fresh.events(in: year).map(\.title) == ["Trip"])
    }

    // DS-13: Delete account (`CalDataStack.deleteAccountData`) also removes the copies, through
    // this call on the default location (the stack itself needs iCloud, which tests can't load).
    @Test func discardingRemovesEveryMovedAsideStoreAtTheDefaultLocation() throws {
        let root = CalDataContainer.recoveredRoot(for: CalDataContainer.defaultStoreURL)
        let folder = root.appending(path: "test-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: folder.appending(path: "Cal.store"))
        #expect(!CalDataContainer.movedAsideStores().isEmpty)
        try CalDataContainer.discardMovedAsideStores()
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        #expect(CalDataContainer.movedAsideStores().isEmpty)
    }
}

// MARK: - DS-5 / DS-8 / DS-11 / DS-12 EventKit "All events" edits

@MainActor
@Suite("DS-5, DS-8, DS-11, DS-12: EventKit series edits")
struct DSExternalSeriesEditTests {
    // DS-5
    @Test func allEventsEditKeepsTheSeriesWallClockInItsZone() throws {
        let seoul = zoned("Asia/Seoul")
        let ny = zoned("America/New_York")
        let fake = FakeCalendarSource()
        for (m, d) in [(1, 5), (7, 6)] {
            fake.items.append(ExternalEvent(identifier: "ek-ny", calendarID: "work-cal", title: "Sync", start: ny.at(2026, m, d, 9),
                                            end: ny.at(2026, m, d, 10), recurrence: Recurrence(.weekly), timeZoneID: "America/New_York"))
        }
        let store = makeStore(seoul, external: fake)
        var july = try #require(store.events(in: year).first { $0.start == ny.at(2026, 7, 6, 9) })
        july.title = "Weekly sync"
        store.save(july, scope: .allEvents, occurrenceStart: july.start)
        #expect(fake.updates.last?.update.start == ny.at(2026, 1, 5, 9))
        #expect(fake.updates.last?.update.end == ny.at(2026, 1, 5, 10))

        // A time change keeps the new wall clock in New York, in winter too.
        july = try #require(store.events(in: year).first { $0.start == ny.at(2026, 7, 6, 9) })
        july.start = ny.at(2026, 7, 6, 10)
        july.end = ny.at(2026, 7, 6, 11)
        store.save(july, scope: .allEvents, occurrenceStart: ny.at(2026, 7, 6, 9))
        #expect(fake.updates.last?.update.start == ny.at(2026, 1, 5, 10))
        #expect(fake.updates.last?.update.end == ny.at(2026, 1, 5, 11))
    }

    // DS-8
    @Test func allEventsEditOfAnAllDaySeriesKeepsOneDay() throws {
        let ny = zoned("America/New_York", 2026, 10, 20)
        let fake = FakeCalendarSource()
        for (m, d) in [(10, 4), (11, 1)] {
            fake.items.append(ExternalEvent(identifier: "ek-trash", calendarID: "work-cal", title: "Trash day", start: ny.at(2026, m, d),
                                            end: ny.calendar.date(byAdding: .day, value: 1, to: ny.at(2026, m, d))!, isAllDay: true,
                                            recurrence: Recurrence(.weekly)))
        }
        let store = makeStore(ny, external: fake)
        var nov = try #require(store.events(in: year).first { $0.start == ny.at(2026, 11, 1) })
        #expect(nov.end.timeIntervalSince(nov.start) == 25 * 3_600)
        nov.title = "Bins out"
        store.save(nov, scope: .allEvents, occurrenceStart: nov.start)
        let update = try #require(fake.updates.last?.update)
        #expect(update.start == ny.at(2026, 10, 4))
        #expect(update.end == ny.at(2026, 10, 5))
    }

    // DS-12
    @Test func allEventsEditFromAMovedOccurrenceKeepsTheSeriesTime() throws {
        let seoul = zoned("Asia/Seoul")
        let fake = FakeCalendarSource()
        for d in [5, 12, 19] {
            let moved = d == 12
            fake.items.append(ExternalEvent(identifier: "ek-w", calendarID: "work-cal", title: "Review", start: seoul.at(2026, 1, d, moved ? 14 : 9),
                                            end: seoul.at(2026, 1, d, moved ? 15 : 10), recurrence: Recurrence(.weekly),
                                            timeZoneID: "Asia/Seoul", isDetached: moved))
        }
        let store = makeStore(seoul, external: fake)
        var detached = try #require(store.events(in: year).first { $0.start == seoul.at(2026, 1, 12, 14) })
        #expect(detached.isDetached)
        detached.title = "Design review"
        store.save(detached, scope: .allEvents, occurrenceStart: detached.start)
        let update = try #require(fake.updates.last?.update)
        #expect(update.title == "Design review")
        #expect(update.start == seoul.at(2026, 1, 5, 9) && update.end == seoul.at(2026, 1, 5, 10))
    }

    // DS-11
    @Test func invitationTimeAndDetailsAreReadOnly() throws {
        let seoul = zoned("Asia/Seoul")
        let fake = FakeCalendarSource()
        let boss = EventParticipant(name: "Boss", email: "boss@example.com", status: .accepted, role: .chair)
        let me = EventParticipant(name: "Me", email: "me@example.com", status: .accepted, role: .required, isCurrentUser: true)
        fake.items = [ExternalEvent(identifier: "ek-inv", calendarID: "work-cal", title: "Quarterly", start: seoul.at(2026, 1, 28, 10),
                                    end: seoul.at(2026, 1, 28, 11), sharedIdentifier: "shared-inv", attendees: [boss, me], organizer: boss)]
        let store = makeStore(seoul, external: fake)
        let e = try #require(store.events(in: year).first)
        #expect(e.isInvitation)

        var moved = e
        moved.start = moved.start.addingTimeInterval(3_600)
        moved.end = moved.end.addingTimeInterval(3_600)
        #expect(store.save(moved) == nil)
        #expect(store.lastError == .invitationReadOnly)
        #expect(fake.updates.isEmpty)
        store.clearError()

        // Cal's own extras (category, icon) are fine.
        var tagged = e
        tagged.categoryID = CalCategory.healthID
        store.save(tagged)
        #expect(store.lastError == nil)
        #expect(store.event(id: e.id)?.categoryID == CalCategory.healthID)
        #expect(fake.items.first?.start == e.start)

        // An event the user organizes isn't an invitation.
        var mine = e
        mine.organizer = me
        #expect(!mine.isInvitation)
    }
}

// MARK: - DS-7 all-day overlap

@MainActor
@Suite("DS-7: all-day series cover one calendar day")
struct DSAllDayOverlapTests {
    @Test func dailyAllDaySeriesAfterSpringForward() throws {
        let ny = zoned("America/New_York", 2026, 3, 9)
        let store = makeStore(ny)
        let daily = CalEvent(title: "Vitamins", start: ny.at(2026, 3, 1), end: ny.at(2026, 3, 2), isAllDay: true, categoryID: "health", recurrence: Recurrence(.daily))
        let weekly = CalEvent(title: "Bins", start: ny.at(2026, 3, 1), end: ny.at(2026, 3, 2), isAllDay: true, categoryID: "home", recurrence: Recurrence(.weekly))
        store.save(daily)
        store.save(weekly)
        #expect(store.events(on: ny.at(2026, 3, 9)).map(\.start) == [ny.at(2026, 3, 9)])
        #expect(store.events(on: ny.at(2026, 3, 8)).count == 2)
        #expect(store.events(on: ny.at(2026, 3, 9)).filter { $0.id == weekly.id }.isEmpty)
        #expect(store.events(on: ny.at(2026, 3, 16)).filter { $0.id == weekly.id }.isEmpty)
        // Fall back (25 h day) too.
        #expect(store.events(on: ny.at(2026, 11, 2)).map(\.start) == [ny.at(2026, 11, 2)])
    }
}

// MARK: - DS-9 / DS-10 backups and categories

@MainActor
@Suite("DS-9, DS-10: backup import and categories")
struct DSBackupCategoryTests {
    let seoul = zoned("Asia/Seoul")

    @Test func importingABackupBringsADeletedBuiltInBack() throws {
        for mode in [BackupImportMode.replace, .merge] {
            let flags = FakeKVS()
            let container = CalDataContainer.inMemory()
            let defaults = freshDefaults()
            let store = makeStore(seoul, container: container, defaults: defaults, flags: flags)
            store.save(CalTask(title: "Fix tap", categoryID: CalCategory.homeID))
            let backup = try store.makeBackup()
            let home = try #require(store.categories.first { $0.id == CalCategory.homeID })
            store.deleteCategory(home, moveItemsTo: CalCategory.personalID)
            try store.importBackup(backup, mode: mode)
            store.reload()
            #expect(store.categories.contains { $0.id == CalCategory.homeID }, "\(mode)")
            // Replace puts the item back in Home; merge keeps the newer local move (to Personal).
            let category = store.tasks.first { $0.title == "Fix tap" }?.categoryID
            #expect(category == (mode == .replace ? CalCategory.homeID : CalCategory.personalID), "\(mode)")
            let again = makeStore(seoul, container: container, defaults: defaults, flags: flags)
            #expect(again.categories.contains { $0.id == CalCategory.homeID }, "\(mode), relaunch")
        }
    }

    @Test func mergeStaysWithinTheCategoryLimit() throws {
        let other = makeStore(seoul)
        let names = ["Study", "Music", "Garden", "Kids", "Travel"]
        for (i, name) in names.enumerated() {
            let c = CalCategory(name: name, colorToken: CategoryColor.allCases[i], order: 10 + i)
            other.save(c)
            other.save(CalTask(title: "\(name) task", categoryID: c.id))
        }
        let backup = try other.makeBackup()

        let store = makeStore(seoul)
        for (i, name) in ["A", "B", "C", "D"].enumerated() {
            store.save(CalCategory(name: name, colorToken: CategoryColor.allCases[4 + i], order: 20 + i))
        }
        #expect(store.categories.count == 8)
        let summary = try store.importBackup(backup, mode: .merge)
        #expect(store.categories.count <= CalBackup.categoryLimit)
        #expect(summary.mergedCategories == names.count)
        let ids = Set(store.categories.map(\.id))
        #expect(store.tasks.count == names.count)
        #expect(store.tasks.allSatisfy { ids.contains($0.categoryID) })
    }

    @Test func mergedDuplicatesGetFreeColours() throws {
        let other = makeStore(seoul)
        other.save(CalCategory(name: "Study", colorToken: .blue, order: 10))
        let backup = try other.makeBackup()
        let store = makeStore(seoul)
        try store.importBackup(backup, mode: .merge)
        let colours = store.categories.map(\.colorToken)
        #expect(Set(colours).count == colours.count)
    }
}

// MARK: - DS-14 snapshot freshness

@MainActor
@Suite("DS-14: the widget snapshot follows every change")
struct DSSnapshotTests {
    @Test func everyChangeReschedulesTheSnapshot() throws {
        let dir = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let seoul = zoned("Asia/Seoul")
        let fake = FakeCalendarSource()
        fake.items = [ExternalEvent(identifier: "ek-1", calendarID: "work-cal", title: "Sync", start: seoul.at(2026, 1, 24, 9),
                                    end: seoul.at(2026, 1, 24, 10), sharedIdentifier: "shared-1")]
        let store = makeStore(seoul, external: fake)
        store.snapshotDirectory = dir
        let e = try #require(store.events(in: year).first)
        func expectRescheduled(_ what: String, _ change: () -> Void) {
            store.snapshotTask?.cancel()
            store.snapshotTask = nil
            change()
            #expect(store.snapshotTask != nil, "\(what)")
        }
        expectRescheduled("hide a calendar") { store.hiddenCalendarIDs = ["holidays"] }
        expectRescheduled("rename a category") {
            var c = store.categories[0]
            c.name = "Office"
            store.save(c)
        }
        expectRescheduled("EventKit category") {
            var tagged = e
            tagged.categoryID = CalCategory.healthID
            store.save(tagged)
        }
        expectRescheduled("delete a category") {
            store.deleteCategory(store.categories.first { $0.id == CalCategory.healthID }!, moveItemsTo: CalCategory.personalID)
        }
        expectRescheduled("clock with no change") { store.clock = seoul }
        store.snapshotTask?.cancel()
    }
}

// MARK: - DS-15 / DS-16 / DS-20 account and category bookkeeping

@MainActor
@Suite("DS-15, DS-16, DS-20: seeds, category undo, EventKit extras")
struct DSBookkeepingTests {
    let seoul = zoned("Asia/Seoul")

    // DS-15
    @Test func finishingADeferredAccountDeleteKeepsTheSeeds() throws {
        let container = CalDataContainer.inMemory()
        let defaults = freshDefaults()
        let flags = FakeKVS()
        let store = makeStore(seoul, container: container, defaults: defaults, flags: flags)
        store.save(CalTask(title: "Old", categoryID: "work"))
        try store.deleteRecords(modifiedBefore: seoul.now().addingTimeInterval(60))
        #expect(store.tasks.isEmpty)
        let records = try container.mainContext.fetch(FetchDescriptor<CategoryRecord>())
        #expect(Set(records.map(\.id)) == Set(CalCategory.defaults.map(\.id)))
        #expect(makeStore(seoul, container: container, defaults: defaults, flags: flags).categories.count == CalCategory.defaults.count)
    }

    // DS-16
    @Test func categoryDeleteUndoFindsEventKitEventsNotReadYet() throws {
        let container = CalDataContainer.inMemory()
        let fake = FakeCalendarSource()
        fake.items = [ExternalEvent(identifier: "ek-far", calendarID: "work-cal", title: "Conference", start: seoul.at(2026, 9, 14, 9),
                                    end: seoul.at(2026, 9, 14, 17), sharedIdentifier: "shared-far")]
        let first = makeStore(seoul, container: container, external: fake)
        let lab = CalCategory(name: "Lab", colorToken: .teal, order: 9)
        first.save(lab)
        var e = try #require(first.events(in: year).first)
        e.categoryID = lab.id
        first.save(e)

        // Next launch: September was never opened.
        let store = makeStore(seoul, container: container, external: fake)
        let stored = try #require(store.categories.first { $0.id == lab.id })
        let deletion = try #require(store.deleteCategory(stored, moveItemsTo: CalCategory.personalID))
        #expect(deletion.events.map(\.title) == ["Conference"])
        // Undo
        store.save(deletion.category)
        for event in deletion.events { store.save(event) }
        #expect(store.events(in: year).first?.categoryID == lab.id)
    }

    // DS-20
    @Test func deletingAnEventKitEventRemovesItsExtras() throws {
        let fake = FakeCalendarSource()
        fake.items = [ExternalEvent(identifier: "ek-1", calendarID: "work-cal", title: "Sync", start: seoul.at(2026, 1, 24, 9),
                                    end: seoul.at(2026, 1, 24, 10), sharedIdentifier: "shared-1")]
        let container = CalDataContainer.inMemory()
        let store = makeStore(seoul, container: container, external: fake)
        var e = try #require(store.events(in: year).first)
        e.categoryID = CalCategory.healthID
        store.save(e)
        #expect(store.itemCount(inCategory: CalCategory.healthID) == 1)
        let old = try #require(store.delete(e))
        #expect(store.itemCount(inCategory: CalCategory.healthID) == 0)
        #expect(try container.mainContext.fetch(FetchDescriptor<ExternalMetaRecord>()).isEmpty)
        // Undo brings the extras back with the event.
        store.save(old)
        #expect(store.events(in: year).first?.categoryID == CalCategory.healthID)
    }
}

// MARK: - DS-17 location alarms

@MainActor
@Suite("DS-17: location-based and absolute alarms")
struct DSAlarmTests {
    @Test func proximityAlarmIsNotAnAtStartAlertAndSurvivesEdits() {
        let store = EKEventStore()
        let ek = EKEvent(eventStore: store)
        ek.startDate = Date(timeIntervalSince1970: 1_800_000_000)
        ek.endDate = ek.startDate.addingTimeInterval(3_600)
        let arrive = EKAlarm(relativeOffset: 0)
        arrive.proximity = .enter
        arrive.structuredLocation = EKStructuredLocation(title: "Office")
        ek.addAlarm(arrive)
        ek.addAlarm(EKAlarm(absoluteDate: ek.startDate.addingTimeInterval(-86_400)))
        #expect(EventKitSource.alertOffsets(ek.alarms).isEmpty)
        #expect(EventKitSource.alarm(arrive).proximity == .enter)

        var update = ExternalEventUpdate(title: "Visit", start: ek.startDate, end: ek.endDate, isAllDay: false)
        update.alertOffsets = [600]
        EventKitSource.apply(update, to: ek)
        #expect(EventKitSource.alertOffsets(ek.alarms) == [600])
        #expect(ek.alarms?.contains { $0.proximity == .enter } == true)
        #expect(ek.alarms?.contains { $0.absoluteDate != nil } == true)
        #expect(ek.alarms?.count == 3)
    }

    @Test func storeEditsKeepNonRelativeAlarms() throws {
        let seoul = zoned("Asia/Seoul")
        let fake = FakeCalendarSource()
        let place = EventPlace(title: "Office", latitude: 37.5, longitude: 127.0, radius: 100)
        fake.items = [ExternalEvent(identifier: "ek-1", calendarID: "work-cal", title: "Badge in", start: seoul.at(2026, 1, 26, 9),
                                    end: seoul.at(2026, 1, 26, 10), alarms: [ExternalAlarm(proximity: .enter, place: place)])]
        let store = makeStore(seoul, external: fake)
        var e = try #require(store.events(in: year).first)
        #expect(e.alertOffsets.isEmpty)
        e.alertOffsets = [300]
        store.save(e)
        #expect(fake.items.first?.alarms.contains { $0.proximity == .enter } == true)
        #expect(fake.items.first?.alertOffsets == [300])
    }
}

// MARK: - DS-18 all-day alerts float

@MainActor
@Suite("DS-18: alerts of all-day events are floating")
struct DSFloatingAlertTests {
    @Test func allDayEventAlertFollowsThePhone() throws {
        let seoul = zoned("Asia/Seoul", 2026, 1, 20)
        let allDay = CalEvent(title: "Passport", start: seoul.at(2026, 1, 23), end: seoul.at(2026, 1, 24), isAllDay: true,
                              categoryID: "personal", alertOffsets: [15 * 3_600])
        let timed = CalEvent(title: "Flight", start: seoul.at(2026, 1, 23, 10), end: seoul.at(2026, 1, 23, 12), categoryID: "personal", alertOffsets: [900])
        let plan = NotificationPlanner.plan(events: [allDay, timed], tasks: [], now: seoul.now(), clock: seoul, prefs: Prefs(),
                                            eventsOn: { _ in [] }, tasksOn: { _ in [] })
        let a = try #require(plan.first { $0.itemLink == "event:\(allDay.id.uuidString)@\(Int(allDay.start.timeIntervalSince1970))" })
        #expect(a.isAllDay && a.isFloating)
        #expect(a.occurrenceStart == allDay.start)
        let trigger = NotificationScheduler.trigger(for: a, calendar: seoul.calendar)
        #expect(trigger.dateComponents.timeZone == nil)
        #expect(trigger.dateComponents.hour == 9 && trigger.dateComponents.day == 22)
        let t = try #require(plan.first { $0.itemLink == "event:\(timed.id.uuidString)@\(Int(timed.start.timeIntervalSince1970))" })
        #expect(!t.isFloating)
        #expect(NotificationScheduler.trigger(for: t, calendar: seoul.calendar).dateComponents.timeZone != nil)
    }
}

// MARK: - DS-19 work on main

@MainActor
@Suite("DS-19: avoidable work on main")
struct DSMainThreadWorkTests {
    @Test func reassigningAnEqualClockKeepsTheCaches() {
        let seoul = zoned("Asia/Seoul")
        let store = makeStore(seoul)
        store.save(CalEvent(title: "A", start: seoul.at(2026, 1, 26, 9), end: seoul.at(2026, 1, 26, 10), categoryID: "work"))
        _ = store.events(in: DateInterval(start: seoul.at(2026, 1, 1), end: seoul.at(2026, 2, 1)))
        #expect(store.cachedRangeCount > 0)
        store.clock = zoned("Asia/Seoul") // same zone, prefs and locale, as on every `.active`
        #expect(store.cachedRangeCount > 0)
        store.clock = seoul.moved(to: "Europe/London")
        #expect(store.cachedRangeCount == 0)
    }

    @Test func zoneChangeKeepsFloatingDaysWithoutAReload() throws {
        let seoul = zoned("Asia/Seoul")
        let store = makeStore(seoul)
        let birthday = CalEvent(title: "Birthday", start: seoul.at(2026, 1, 27), end: seoul.at(2026, 1, 28), isAllDay: true, categoryID: "personal")
        let task = CalTask(title: "Card", dueDay: seoul.at(2026, 1, 27), categoryID: "personal")
        store.save(birthday)
        store.save(task)
        let la = seoul.moved(to: "America/Los_Angeles")
        store.clock = la
        #expect(store.events(on: la.at(2026, 1, 27)).map(\.title) == ["Birthday"])
        #expect(store.event(id: birthday.id)?.start == la.at(2026, 1, 27))
        #expect(store.tasks(on: la.at(2026, 1, 27)).map(\.title) == ["Card"])
    }

    @Test func deletingABigCategoryMovesEverything() throws {
        let seoul = zoned("Asia/Seoul")
        let store = makeStore(seoul)
        for i in 0..<300 {
            store.save(CalEvent(title: "E\(i)", start: seoul.at(2026, 2, 1 + i % 28, 9), end: seoul.at(2026, 2, 1 + i % 28, 10), categoryID: CalCategory.homeID))
        }
        let home = try #require(store.categories.first { $0.id == CalCategory.homeID })
        let deletion = try #require(store.deleteCategory(home, moveItemsTo: CalCategory.workID))
        #expect(deletion.events.count == 300)
        let feb = store.events(in: DateInterval(start: seoul.at(2026, 2, 1), end: seoul.at(2026, 3, 1)))
        #expect(feb.count == 300 && feb.allSatisfy { $0.categoryID == CalCategory.workID })
        #expect(feb == feb.sorted(by: CalSort.events))
    }
}
