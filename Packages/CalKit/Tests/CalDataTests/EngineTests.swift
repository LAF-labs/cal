import Foundation
import EventKit
import SwiftData
import Testing
@testable import CalData
import CalCore

// Engine round: EventKit fidelity, sync merge rules, store recovery, the shared snapshot and backups.

private func freshDefaults() -> UserDefaults { UserDefaults(suiteName: "CalEngine-\(UUID().uuidString)")! }

private func tempDirectory() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appending(path: "CalEngine-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}

@MainActor
@Suite("Engine: EventKit fidelity")
struct EventKitFidelityTests {
    static let mina = EventParticipant(name: "Mina", email: "mina@example.com", status: .accepted, role: .required)
    static let noor = EventParticipant(name: "Noor", email: "noor@example.com", status: .accepted, role: .chair, isCurrentUser: true)

    static func rich(recurrence: Recurrence? = nil, unsupported: Bool = false) -> ExternalEvent {
        ExternalEvent(
            identifier: "ek-1", calendarID: "work-cal", title: "Design review", start: at(23, 15), end: at(23, 16),
            recurrence: recurrence, hasUnsupportedRecurrence: unsupported, sharedIdentifier: "shared-1",
            location: "Room 4", place: EventPlace(title: "Room 4", latitude: 37.57, longitude: 126.98, radius: 50),
            notes: "Bring sketches", url: URL(string: "https://example.com/doc"), timeZoneID: "Asia/Seoul",
            availability: .busy, attendees: [mina], organizer: noor, isDetached: true
        )
    }

    @Test func readsEveryDetail() throws {
        let fake = FakeCalendarSource()
        fake.items = [Self.rich()]
        let store = makeStore(external: fake)
        let e = try #require(store.events(on: day(23)).first)
        #expect(e.location == "Room 4")
        #expect(e.place == EventPlace(title: "Room 4", latitude: 37.57, longitude: 126.98, radius: 50))
        #expect(e.notes == "Bring sketches")
        #expect(e.url == URL(string: "https://example.com/doc"))
        #expect(e.timeZoneID == "Asia/Seoul")
        #expect(e.timeZone == TimeZone(identifier: "Asia/Seoul"))
        #expect(e.availability == .busy)
        #expect(e.attendees == [Self.mina])
        #expect(e.organizer == Self.noor)
        #expect(e.isDetached)
        #expect(!e.recurrenceIsReadOnly)
    }

    @Test func editsWriteOnlyTheDetailsThatChanged() throws {
        let fake = FakeCalendarSource()
        fake.items = [Self.rich()]
        let store = makeStore(external: fake)
        var e = try #require(store.events(on: day(23)).first)
        e.notes = "Bring the prototype"
        e.location = nil
        store.save(e)
        let update = try #require(fake.updates.last?.update)
        #expect(update.notes == .some("Bring the prototype"))
        #expect(update.location == .some(nil)) // cleared
        #expect(update.place == nil && update.url == nil && update.timeZoneID == nil && update.availability == nil)
        #expect(update.recurrence == nil && update.alertOffsets == nil)
        let reread = try #require(store.events(on: day(23)).first)
        #expect(reread.notes == "Bring the prototype")
        #expect(reread.location == nil)
        #expect(reread.attendees == [Self.mina]) // read-only fields are untouched

        // Saving it unchanged writes nothing.
        let count = fake.updates.count
        store.save(reread)
        #expect(fake.updates.count == count)
    }

    @Test func rulesCalCantExpressAreNeverRewritten() throws {
        let fake = FakeCalendarSource()
        fake.items = [Self.rich(unsupported: true)]
        let store = makeStore(external: fake)
        var e = try #require(store.events(on: day(23)).first)
        #expect(e.recurrenceIsReadOnly)
        e.title = "Design review (moved)"
        e.recurrence = Recurrence(.weekly) // the editor can't, but a caller might
        store.save(e, scope: .allEvents, occurrenceStart: e.start)
        let last = try #require(fake.updates.last)
        #expect(last.update.recurrence == nil) // rules untouched
        #expect(last.update.title == "Design review (moved)")
        #expect(last.span == .futureEvents) // whole series, as EventKit spells it
        #expect(fake.items[0].hasUnsupportedRecurrence)

        // Only a repeat change: nothing to write at all.
        let count = fake.updates.count
        var again = try #require(store.events(on: day(23)).first)
        again.recurrence = Recurrence(.daily)
        store.save(again)
        #expect(fake.updates.count == count)
    }

    @Test func newEventsCarryTheirDetailsToEventKit() throws {
        let fake = FakeCalendarSource()
        let store = makeStore(external: fake)
        store.defaultCalendarID = "work-cal"
        store.save(CalEvent(title: "Lunch", start: at(23, 12), end: at(23, 13), categoryID: "personal",
                            location: "Cafe Onion", notes: "Table for 3", url: URL(string: "https://onion.example"),
                            timeZoneID: "Asia/Seoul", availability: .free))
        let created = try #require(fake.items.last)
        #expect(created.location == "Cafe Onion")
        #expect(created.notes == "Table for 3")
        #expect(created.url == URL(string: "https://onion.example"))
        #expect(created.timeZoneID == "Asia/Seoul")
        #expect(created.availability == .free)
    }

    @Test func calOwnedEventsKeepTheirDetails() throws {
        let container = CalDataContainer.inMemory()
        let store = LiveStore(container: container, clock: clock, defaults: freshDefaults())
        let e = CalEvent(title: "Dentist", start: at(23, 10), end: at(23, 11), categoryID: "health",
                         location: "Seoul Dental", place: EventPlace(title: "Seoul Dental", latitude: 37.5, longitude: 127.0),
                         notes: "Bring card", url: URL(string: "https://dental.example"), timeZoneID: "Asia/Seoul", availability: .busy)
        store.save(e)
        let reopened = LiveStore(container: container, clock: clock, defaults: freshDefaults())
        let saved = try #require(store.event(id: e.id))
        #expect(saved.location == "Seoul Dental" && saved.place?.latitude == 37.5 && saved.notes == "Bring card")
        #expect(saved.url == URL(string: "https://dental.example") && saved.timeZoneID == "Asia/Seoul" && saved.availability == .busy)
        #expect(reopened.event(id: e.id) == saved)
    }

    // The rule mapping, with real EventKit rule objects (Mon 19 Jan 2026 09:00 start).
    @Test func ruleMappingIsExactOrNothing() {
        let monday = at(19, 9)
        func map(_ r: EKRecurrenceRule) -> Recurrence? { EventKitSource.recurrence(from: r, start: monday, calendar: cal) }
        func weekly(_ days: [EKRecurrenceDayOfWeek]?, interval: Int = 1, setPositions: [NSNumber]? = nil) -> EKRecurrenceRule {
            EKRecurrenceRule(recurrenceWith: .weekly, interval: interval, daysOfTheWeek: days, daysOfTheMonth: nil,
                             monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: setPositions, end: nil)
        }
        #expect(map(EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)) == Recurrence(.daily))
        #expect(map(EKRecurrenceRule(recurrenceWith: .daily, interval: 2, end: nil)) == nil)
        #expect(map(weekly(nil)) == Recurrence(.weekly))
        #expect(map(weekly([EKRecurrenceDayOfWeek(.monday)])) == Recurrence(.weekly))
        #expect(map(weekly([EKRecurrenceDayOfWeek(.tuesday)])) == nil) // not the start's weekday
        #expect(map(weekly([EKRecurrenceDayOfWeek(.monday), EKRecurrenceDayOfWeek(.wednesday)])) == nil)
        #expect(map(weekly(nil, interval: 2)) == Recurrence(.biweekly))
        #expect(map(weekly(nil, interval: 3)) == nil)
        #expect(map(weekly([.monday, .tuesday, .wednesday, .thursday, .friday].map { EKRecurrenceDayOfWeek($0) })) == Recurrence(.weekdays))
        #expect(map(EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil)) == Recurrence(.monthly))
        let secondTuesday = EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, daysOfTheWeek: [EKRecurrenceDayOfWeek(.tuesday, weekNumber: 2)],
                                             daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: nil)
        #expect(map(secondTuesday) == nil)
        let lastWeekday = EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, daysOfTheWeek: [.monday, .tuesday, .wednesday, .thursday, .friday].map { EKRecurrenceDayOfWeek($0) },
                                           daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: [-1], end: nil)
        #expect(map(lastWeekday) == nil)
        #expect(map(EKRecurrenceRule(recurrenceWith: .yearly, interval: 1, end: nil)) == nil)
        let until = EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: EKRecurrenceEnd(end: at(30, 23, 59)))
        #expect(map(until) == Recurrence(.daily, end: .on(day(30))))
        let count = EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: EKRecurrenceEnd(occurrenceCount: 5))
        #expect(map(count) == Recurrence(.daily, end: .afterOccurrences(5)))
    }

    @Test func writingDetailsKeepsRulesAndFields() throws {
        let ek = EKEvent(eventStore: EKEventStore())
        ek.title = "Standup"
        ek.startDate = at(19, 9)
        ek.endDate = at(19, 9, 15)
        ek.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil))
        ek.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil))
        let update = ExternalEventUpdate(
            title: "Standup", start: at(19, 9), end: at(19, 9, 15), isAllDay: false,
            location: .some("Room 2"), place: .some(EventPlace(title: "Room 2", latitude: 1.5, longitude: 2.5)),
            notes: .some("Agenda in doc"), url: .some(URL(string: "https://example.com")), timeZoneID: .some("Asia/Seoul")
        )
        EventKitSource.apply(update, to: ek)
        #expect(ek.recurrenceRules?.count == 2)
        #expect(ek.location == "Room 2")
        #expect(ek.structuredLocation?.title == "Room 2")
        #expect(ek.structuredLocation?.geoLocation?.coordinate.latitude == 1.5)
        #expect(ek.notes == "Agenda in doc")
        #expect(ek.url == URL(string: "https://example.com"))
        #expect(ek.timeZone?.identifier == "Asia/Seoul")
        // Untouched fields stay as they are.
        EventKitSource.apply(ExternalEventUpdate(title: "Standup", start: at(19, 9), end: at(19, 9, 15), isAllDay: false), to: ek)
        #expect(ek.notes == "Agenda in doc")
        #expect(ek.recurrenceRules?.count == 2)
        EventKitSource.apply(ExternalEventUpdate(title: "Standup", start: at(19, 9), end: at(19, 9, 15), isAllDay: false,
                                                 notes: .some(nil), timeZoneID: .some(nil)), to: ek)
        #expect(ek.notes == nil || ek.notes == "")
        #expect(ek.timeZone == nil)
    }

    @Test func oldEventPayloadsStillDecode() throws {
        let json = #"{"id":"2F7B4D3C-1A2B-4C5D-8E9F-001122334455","title":"Old","start":0,"end":3600,"isAllDay":false,"categoryID":"work","iconIsAuto":true,"alertOffsets":[],"isReadOnly":false,"doNotDisturb":false}"#
        let e = try JSONDecoder().decode(CalEvent.self, from: Data(json.utf8))
        #expect(e.title == "Old")
        #expect(e.attendees.isEmpty && !e.isDetached && !e.recurrenceIsReadOnly && e.location == nil)
        let full = CalEvent(title: "New", start: at(23, 9), end: at(23, 10), categoryID: "work", location: "X", attendees: [Self.mina])
        #expect(try JSONDecoder().decode(CalEvent.self, from: JSONEncoder().encode(full)) == full)
    }
}

@MainActor
@Suite("Engine: sync merge rules")
struct SyncMergeTests {
    func tasks(_ container: ModelContainer) -> [TaskRecord] { (try? ModelContext(container).fetch(FetchDescriptor<TaskRecord>())) ?? [] }

    func insertDuplicates(_ titles: [String], modified: [Date], id: UUID, into container: ModelContainer) throws {
        let ctx = container.mainContext
        for (title, date) in zip(titles, modified) {
            let r = TaskRecord(id: id)
            r.apply(CalTask(id: id, title: title, dueDay: day(23), categoryID: "home"), now: date, calendar: cal)
            ctx.insert(r)
        }
        try ctx.save()
    }

    @Test func newestCopyWinsWhateverTheFetchOrder() throws {
        let id = UUID()
        for order in [["Old", "New"], ["New", "Old"]] {
            let container = CalDataContainer.inMemory()
            let dates = order.map { $0 == "New" ? at(23, 9) : at(22, 9) }
            try insertDuplicates(order, modified: dates, id: id, into: container)
            let store = LiveStore(container: container, clock: clock, defaults: freshDefaults())
            #expect(store.tasks.map(\.title) == ["New"])
            #expect(tasks(container).count == 1)
        }
    }

    @Test func tiesBreakOnContentTheSameWayEverywhere() throws {
        let id = UUID()
        var winners: [String] = []
        for order in [["Alpha", "Beta"], ["Beta", "Alpha"]] {
            let container = CalDataContainer.inMemory()
            try insertDuplicates(order, modified: [at(23, 9), at(23, 9)], id: id, into: container)
            let store = LiveStore(container: container, clock: clock, defaults: freshDefaults())
            winners += store.tasks.map(\.title)
            #expect(tasks(container).count == 1)
        }
        #expect(winners.count == 2 && winners[0] == winners[1])
    }

    @Test func identicalCopiesAreKeptAndShownOnce() throws {
        let id = UUID()
        let container = CalDataContainer.inMemory()
        try insertDuplicates(["Same", "Same", "Other"], modified: [at(23, 9), at(23, 9), at(22, 9)], id: id, into: container)
        let store = LiveStore(container: container, clock: clock, defaults: freshDefaults())
        #expect(store.tasks.map(\.title) == ["Same"])
        #expect(tasks(container).map(\.title) == ["Same", "Same"])
    }

    @Test func readsAreIdempotent() throws {
        let container = CalDataContainer.inMemory()
        try insertDuplicates(["A", "B", "A"], modified: [at(23, 9), at(22, 9), at(21, 9)], id: UUID(), into: container)
        let options = ReadOptions(calendar: cal)
        let first = LiveStore.snapshot(from: ModelContext(container), options: options)
        let ctx = ModelContext(container)
        let second = LiveStore.snapshot(from: ctx, options: options)
        #expect(!ctx.hasChanges)
        #expect(first.tasks.sorted { $0.id.uuidString < $1.id.uuidString } == second.tasks.sorted { $0.id.uuidString < $1.id.uuidString })
        #expect(first.categories == second.categories)
        #expect(first.stored == second.stored)
        #expect(!second.didSeed)
    }

    @Test func eventKitChangesAndImportsMergeIdempotently() throws {
        let container = CalDataContainer.inMemory()
        let fake = FakeCalendarSource()
        fake.items = [EventKitFidelityTests.rich()]
        let store = LiveStore(container: container, clock: clock, external: fake, defaults: freshDefaults())
        var e = try #require(store.events(on: day(23)).first)
        e.categoryID = CalCategory.healthID
        store.save(e)
        store.save(e) // the same choice twice
        // EventKit changes the event (another app), then CloudKit delivers the same extras again.
        fake.items[0].title = "Design review v2"
        store.refreshExternal()
        let ctx = ModelContext(container)
        let copy = ExternalMetaRecord(externalIdentifier: "shared-1")
        ExternalMetaValue(categoryID: CalCategory.healthID, iconName: nil, iconIsAuto: true, doNotDisturb: false).apply(to: copy, now: clock.now())
        ctx.insert(copy)
        try ctx.save()
        store.reload()
        store.reload()
        let shown = try #require(store.events(on: day(23)).first)
        #expect(shown.title == "Design review v2")
        #expect(shown.categoryID == CalCategory.healthID)
        #expect(store.events(on: day(23)).count == 1)
        let metas = try ModelContext(container).fetch(FetchDescriptor<ExternalMetaRecord>())
        #expect(Set(metas.map(\.externalIdentifier)) == ["shared-1"])
    }
}

@MainActor
@Suite("Engine: store recovery", .serialized)
struct StoreRecoveryTests {
    @Test func damagedStoreIsMovedAsideAndRebuilt() throws {
        let dir = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "Cal.store")
        try Data(repeating: 0x42, count: 8_192).write(to: file)
        try Data("junk".utf8).write(to: dir.appending(path: "Cal.store-wal"))

        let opened = CalDataContainer.open(hasICloudAccount: false, directory: dir)
        #expect(opened.location == .localOnly)
        let moved = try #require(opened.recoveredStore)
        #expect(FileManager.default.fileExists(atPath: moved.appending(path: "Cal.store").path))
        #expect(FileManager.default.fileExists(atPath: moved.appending(path: "Cal.store-wal").path))
        // The new store works and keeps what's written.
        let store = LiveStore(container: opened.container, clock: clock, defaults: freshDefaults())
        store.save(CalTask(title: "After recovery", dueDay: day(23), categoryID: "home"))
        let again = CalDataContainer.open(hasICloudAccount: false, directory: dir)
        #expect(again.recoveredStore == nil)
        #expect(LiveStore(container: again.container, clock: clock, defaults: freshDefaults()).tasks.map(\.title) == ["After recovery"])
    }

    @Test func healthyStoreIsLeftAlone() throws {
        let dir = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = CalDataContainer.open(hasICloudAccount: false, directory: dir)
        LiveStore(container: first.container, clock: clock, defaults: freshDefaults())
            .save(CalTask(title: "Keep me", dueDay: day(23), categoryID: "home"))
        let second = CalDataContainer.open(hasICloudAccount: false, directory: dir)
        #expect(second.recoveredStore == nil)
        #expect(!FileManager.default.fileExists(atPath: dir.appending(path: "Cal Recovered").path))
        #expect(LiveStore(container: second.container, clock: clock, defaults: freshDefaults()).tasks.map(\.title) == ["Keep me"])
    }

    /// DS-4: moved-aside stores are never pruned by count (the oldest may be the only copy of
    /// local-only data); they go only when the user discards them or deletes the account.
    @Test func everyRecoveryIsKeptUntilDiscarded() throws {
        let dir = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "Cal.store")
        for i in 0..<5 {
            try Data("x".utf8).write(to: file)
            try CalDataContainer.moveAside(file, now: Date(timeIntervalSince1970: 1_800_000_000 + Double(i) * 60))
        }
        #expect(CalDataContainer.movedAsideStores(directory: dir).count == 5)
        #expect(try CalDataContainer.moveAside(file) == nil) // nothing left to move
        try CalDataContainer.discardMovedAsideStores(directory: dir)
        #expect(CalDataContainer.movedAsideStores(directory: dir).isEmpty)
    }
}

@MainActor
@Suite("Engine: shared snapshot")
struct SharedSnapshotTests {
    @Test func snapshotCoversTheComingDays() throws {
        let dir = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore()
        store.save(CalTask(title: "Pay rent", dueDay: day(23), categoryID: "home"))
        store.save(CalTask(title: "Overdue", dueDay: day(20), categoryID: "home"))
        store.save(CalEvent(title: "Standup", start: at(24, 9), end: at(24, 9, 15), categoryID: "work", location: "Room 1"))
        store.snapshotDays = 7
        store.snapshotDirectory = dir
        store.writeSnapshotNow()
        let snap = try #require(CalSharedContainer.readSnapshot(from: dir))
        #expect(snap.version == UpcomingSnapshot.currentVersion)
        #expect(snap.days.count == 7)
        #expect(snap.days.first?.date == "2026-01-23")
        #expect(snap.day(containing: at(23, 18))?.tasks.map(\.title) == ["Pay rent"])
        let standup = try #require(snap.day(containing: at(24, 12))?.events.first)
        #expect(standup.title == "Standup" && standup.location == "Room 1" && !standup.isExternal)
        #expect(snap.overdueCount == 1)
        #expect(snap.categories == store.categories)
        #expect(snap.timeZoneID == cal.timeZone.identifier)
    }

    @Test func snapshotFollowsChanges() async throws {
        let dir = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = makeStore()
        store.snapshotDirectory = dir
        store.save(CalTask(title: "Later", dueDay: day(24), categoryID: "home"))
        let deadline = ContinuousClock.now + .seconds(60) // long only when other tests hold the main actor
        while CalSharedContainer.readSnapshot(from: dir)?.day(containing: at(24, 9))?.tasks.isEmpty ?? true, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(CalSharedContainer.readSnapshot(from: dir)?.day(containing: at(24, 9))?.tasks.map(\.title) == ["Later"])
    }

    @Test func unreadableOrNewerSnapshotsAreIgnored() throws {
        let dir = try tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(CalSharedContainer.readSnapshot(from: dir) == nil)
        #expect(CalSharedContainer.readSnapshot(from: nil) == nil)
        let newer = #"{"version":99,"generatedAt":"2026-01-23T09:28:00Z","timeZoneID":"UTC","categories":[],"overdueCount":0,"days":[]}"#
        try Data(newer.utf8).write(to: dir.appending(path: "upcoming.json"))
        #expect(CalSharedContainer.readSnapshot(from: dir) == nil)
    }
}

@MainActor
@Suite("Engine: backup")
struct BackupTests {
    /// A bit of everything Cal stores.
    static func populate(_ store: LiveStore) {
        store.save(CalCategory(id: "garden", name: "Garden", colorToken: .green, order: 9))
        store.save(CalEvent(title: "Dentist", start: at(23, 10), end: at(23, 11), categoryID: "health", alertOffsets: [900],
                            location: "Seoul Dental", place: EventPlace(title: "Seoul Dental", latitude: 37.5, longitude: 127.0),
                            notes: "Bring card", url: URL(string: "https://dental.example"), timeZoneID: "Asia/Seoul", availability: .busy))
        store.save(CalEvent(title: "Trip", start: day(26), end: day(29), isAllDay: true, categoryID: "personal"))
        let series = CalEvent(title: "Planning", start: at(19, 9), end: at(19, 10), categoryID: "work",
                              recurrence: Recurrence(.weekly, end: .on(day(16, month: 2))))
        store.save(series)
        store.delete(store.event(id: series.id)!, scope: .thisEvent, occurrenceStart: at(26, 9))
        store.save(CalTask(title: "Pay rent", dueDay: day(23), dueTime: DateComponents(hour: 18, minute: 30), categoryID: "home", alertOffset: 0))
        store.save(CalTask(title: "Someday book", dueDay: nil, categoryID: "garden"))
        let done = CalTask(title: "Done thing", dueDay: day(22), categoryID: "home")
        store.save(done)
        store.toggleDone(done)
    }

    /// The backup without times that a restore rewrites.
    static func normalized(_ b: CalBackup) -> CalBackup {
        var b = b
        b.exportedAt = .distantPast
        b.categories = b.categories.map { var c = $0; c.modifiedAt = c.modifiedAt == nil ? nil : .distantPast; return c }
        b.events = b.events.map { var e = $0; e.modifiedAt = .distantPast; return e }
        b.tasks = b.tasks.map { var t = $0; t.modifiedAt = .distantPast; return t }
        b.eventKitExtras = b.eventKitExtras.map { var m = $0; m.modifiedAt = .distantPast; return m }
        return b
    }

    @Test func roundTripIsLossless() throws {
        let source = makeStore()
        Self.populate(source)
        let meta = ExternalMetaRecord(externalIdentifier: "shared-9")
        ExternalMetaValue(categoryID: "work", iconName: "star", iconIsAuto: false, doNotDisturb: true).apply(to: meta, now: at(22, 9))
        source.context.insert(meta)
        try source.context.save()
        source.reload()

        let data = try source.exportBackup()
        #expect(try source.exportBackup() == data) // stable bytes
        let target = makeStore()
        target.save(CalTask(title: "Will be replaced", dueDay: day(23), categoryID: "home"))
        let summary = try target.importBackup(data, mode: .replace)
        #expect(summary.added == 4 + 1 + 3 + 3 + 1) // 4 built-ins + garden, 3 events, 3 tasks, 1 extra
        #expect(Self.normalized(try target.makeBackup()) == Self.normalized(try source.makeBackup()))
        #expect(target.appEvents == source.appEvents)
        #expect(target.tasks.sorted { $0.id.uuidString < $1.id.uuidString } == source.tasks.sorted { $0.id.uuidString < $1.id.uuidString })
        #expect(target.categories == source.categories)
        #expect(target.events(on: day(26)).allSatisfy { $0.title != "Planning" }) // the exclusion came along
        #expect(target.events(on: day(2, month: 2)).contains { $0.title == "Planning" })
    }

    @Test func daysSurviveATimeZoneChange() throws {
        var seoulCal = Calendar(identifier: .gregorian)
        seoulCal.timeZone = TimeZone(identifier: "Asia/Seoul")!
        var londonCal = Calendar(identifier: .gregorian)
        londonCal.timeZone = TimeZone(identifier: "Europe/London")!
        let seoul = Clock.fixed(at: at(23, 9), timeZone: seoulCal.timeZone)
        let london = Clock.fixed(at: at(23, 9), timeZone: londonCal.timeZone)
        let a = LiveStore(container: CalDataContainer.inMemory(), clock: seoul, defaults: freshDefaults())
        let due = seoulCal.date(from: DateComponents(year: 2026, month: 12, day: 8))!
        a.save(CalTask(title: "Visa form", dueDay: due, categoryID: "home"))
        a.save(CalEvent(title: "Trip", start: due, end: seoulCal.date(byAdding: .day, value: 1, to: due)!, isAllDay: true, categoryID: "personal"))
        let json = String(decoding: try a.exportBackup(), as: UTF8.self)
        #expect(json.contains("\"dueDay\" : \"2026-12-08\""))
        let b = LiveStore(container: CalDataContainer.inMemory(), clock: london, defaults: freshDefaults())
        try b.importBackup(a.exportBackup(), mode: .replace)
        let londonDay = londonCal.date(from: DateComponents(year: 2026, month: 12, day: 8))!
        #expect(b.tasks.first?.dueDay == londonDay)
        #expect(b.appEvents.first?.start == londonDay)
    }

    @Test func mergeKeepsTheNewerCopy() throws {
        let source = makeStore()
        let t = CalTask(title: "Original", dueDay: day(23), categoryID: "home")
        source.save(t)
        let backup = try source.makeBackup()
        let later = Clock.fixed(at: at(23, 12), timeZone: cal.timeZone)
        let target = LiveStore(container: CalDataContainer.inMemory(), clock: later, defaults: freshDefaults())
        var edited = t
        edited.title = "Edited after the backup"
        target.save(edited)
        target.save(CalTask(title: "Only here", dueDay: day(24), categoryID: "home"))
        let summary = try target.importBackup(backup, mode: .merge)
        #expect(target.task(id: t.id)?.title == "Edited after the backup")
        #expect(target.tasks.count == 2)
        #expect(summary.kept >= 1)
        // Importing the same backup again changes nothing.
        let before = try target.makeBackup()
        try target.importBackup(backup, mode: .merge)
        #expect(Self.normalized(try target.makeBackup()) == Self.normalized(before))
    }

    @Test func foreignNewerAndDamagedFilesAreRefused() throws {
        let store = makeStore()
        Self.populate(store)
        let before = try store.makeBackup()
        #expect(throws: BackupError.notABackup) { try store.importBackup(Data("{}".utf8), mode: .replace) }
        #expect(throws: BackupError.notABackup) { try store.importBackup(Data("not json".utf8), mode: .merge) }
        var newer = before
        newer.version = 99
        #expect(throws: BackupError.newerVersion(99)) { try store.importBackup(newer.encoded(), mode: .replace) }
        var damaged = before
        damaged.tasks[0].dueDay = "2026-13-45x"
        #expect(throws: BackupError.self) { try store.importBackup(damaged, mode: .replace) }
        // Nothing changed.
        #expect(Self.normalized(try store.makeBackup()) == Self.normalized(before))
    }

    @Test func importAfterDeleteAccountIsKept() throws {
        let kvs = FakeKVS()
        let source = makeStore()
        Self.populate(source)
        let data = try source.exportBackup()
        kvs.set(clock.now().addingTimeInterval(-60), forKey: AccountFlagKey.accountDeletedAt)
        let target = LiveStore(container: CalDataContainer.inMemory(), clock: clock, defaults: freshDefaults(), accountFlags: kvs)
        try target.importBackup(data, mode: .replace)
        target.reload()
        #expect(target.tasks.count == 3)
        #expect(target.appEvents.count == 3)
    }
}
