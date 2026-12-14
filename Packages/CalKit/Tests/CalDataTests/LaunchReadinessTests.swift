import Foundation
import Testing
import SwiftData
import CloudKit
@testable import CalData
import CalCore

// MARK: - iCloud problems

@MainActor
@Suite("Sync problems")
struct SyncProblemTests {
    @Test func cloudKitErrorsAreClassified() {
        #expect(SyncProblem(CKError(.quotaExceeded)) == .quotaExceeded)
        #expect(SyncProblem(CKError(.networkUnavailable)) == .networkUnavailable)
        #expect(SyncProblem(CKError(.networkFailure)) == .networkUnavailable)
        #expect(SyncProblem(CKError(.serviceUnavailable)) == .networkUnavailable)
        #expect(SyncProblem(CKError(.accountTemporarilyUnavailable)) == .accountTemporarilyUnavailable)
        #expect(SyncProblem(URLError(.notConnectedToInternet)) == .networkUnavailable)
    }

    @Test func partialFailuresUseTheWorstInnerProblem() {
        let partial = CKError(.partialFailure, userInfo: [
            CKPartialErrorsByItemIDKey: [
                CKRecord.ID(recordName: "a"): CKError(.networkFailure),
                CKRecord.ID(recordName: "b"): CKError(.quotaExceeded),
            ] as [AnyHashable: any Error],
        ])
        #expect(SyncProblem(partial) == .quotaExceeded)
    }

    @Test func wrappedErrorsAreUnwrapped() {
        let wrapped = NSError(domain: NSCocoaErrorDomain, code: 134_400, userInfo: [NSUnderlyingErrorKey: CKError(.quotaExceeded)])
        #expect(SyncProblem(wrapped) == .quotaExceeded)
        if case .other = SyncProblem(NSError(domain: "x", code: 1)) {} else { Issue.record("unknown errors are .other") }
    }

    @Test func labelsPerProblem() {
        let en = Locale(identifier: "en_US"), ko = Locale(identifier: "ko_KR")
        #expect(SyncState.failed(.quotaExceeded).label(locale: en) == "iCloud storage full")
        #expect(SyncState.failed(.networkUnavailable).label(locale: en) == "Waiting for network")
        #expect(SyncState.failed(.other("")).label(locale: en) == "Sync paused")
        #expect(SyncState.failed(.quotaExceeded).label(locale: ko) == "iCloud 저장 공간 부족")
        #expect(SyncState.failed(.accountTemporarilyUnavailable).label(locale: ko) == "iCloud 로그인 필요")
    }

    @Test func monitorReportsProblemsAndRecovers() {
        let monitor = SyncMonitor(location: .iCloud(containerIdentifier: "iCloud.test"), accountAvailable: { true })
        monitor.handle(.init(id: UUID(), finished: at(23, 9), succeeded: false, problem: .quotaExceeded))
        #expect(monitor.state == .failed(.quotaExceeded))
        monitor.handle(.init(id: UUID(), finished: at(23, 10), succeeded: true, problem: nil))
        #expect(monitor.state == .upToDate(at(23, 10)))
    }

    @Test func accountStatusTellsRestrictedAndSignInApart() {
        let monitor = SyncMonitor(location: .iCloud(containerIdentifier: "iCloud.test"), accountAvailable: { true })
        monitor.apply(.restricted)
        #expect(monitor.state == .iCloudOff && monitor.offReason == .restricted)
        monitor.apply(.available)
        #expect(monitor.state == .upToDate(nil) && monitor.offReason == nil)
        monitor.apply(.temporarilyUnavailable)
        #expect(monitor.state == .failed(.accountTemporarilyUnavailable))
        monitor.apply(.available)
        #expect(monitor.state == .upToDate(nil))
        monitor.apply(.noAccount)
        #expect(monitor.offReason == .noAccount)
    }

    @Test func offReasons() {
        #expect(SyncMonitor(location: .inMemory).offReason == .storageUnavailable)
        #expect(SyncMonitor(location: .localOnly, accountAvailable: { false }).offReason == .noAccount)
        #expect(SyncMonitor(location: .localOnly, accountAvailable: { true }).offReason == nil)
    }
}

// MARK: - Delete account

@MainActor
final class Flag { var on = false }

@MainActor
final class FakeEraser: CloudDataEraser {
    var calls = 0
    var failNext = false
    func eraseAll() async throws {
        calls += 1
        if failNext { failNext = false; throw CKError(.networkUnavailable) }
    }
}

@MainActor
@Suite("Delete account")
struct AccountDeletionTests {
    func defaults(cloudUsed: Bool) -> UserDefaults {
        let d = UserDefaults(suiteName: "CalDataDelete-\(UUID().uuidString)")!
        if cloudUsed { d.set(true, forKey: CloudEraseFlags.cloudUsed) }
        return d
    }

    @Test func neverSyncedNeedsNoCloudWork() async {
        let eraser = FakeEraser()
        let erase = CloudErase(defaults: defaults(cloudUsed: false), eraser: eraser, isReachable: { true })
        #expect(await erase.eraseAfterLocalDeletion(at: at(23, 9)) == .notNeeded)
        #expect(eraser.calls == 0 && !erase.isPending)
    }

    @Test func reachableICloudIsErasedNow() async {
        let eraser = FakeEraser()
        let erase = CloudErase(defaults: defaults(cloudUsed: true), eraser: eraser, isReachable: { true })
        #expect(await erase.eraseAfterLocalDeletion(at: at(23, 9)) == .erased)
        #expect(eraser.calls == 1 && !erase.isPending)
    }

    @Test func unreachableICloudIsFinishedOnALaterLaunch() async {
        let d = defaults(cloudUsed: true)
        let eraser = FakeEraser()
        let reachable = Flag()
        let erase = CloudErase(defaults: d, eraser: eraser, isReachable: { reachable.on })
        #expect(await erase.eraseAfterLocalDeletion(at: at(23, 9)) == .pending)
        #expect(erase.isPending && eraser.calls == 0)

        // Still offline at the next launch: nothing happens, still pending.
        var dropped: Date?
        #expect(await erase.finishPending { dropped = $0 } == false)
        #expect(dropped == nil)

        reachable.on = true
        #expect(await erase.finishPending { dropped = $0 } == true)
        #expect(eraser.calls == 1 && dropped == at(23, 9) && !erase.isPending)
    }

    @Test func failedEraseStaysPendingWithTheFirstDate() async {
        let eraser = FakeEraser()
        eraser.failNext = true
        let erase = CloudErase(defaults: defaults(cloudUsed: true), eraser: eraser, isReachable: { true })
        #expect(await erase.eraseAfterLocalDeletion(at: at(23, 9)) == .pending)
        eraser.failNext = true
        #expect(await erase.eraseAfterLocalDeletion(at: at(24, 9)) == .pending)
        var dropped: Date?
        #expect(await erase.finishPending { dropped = $0 })
        #expect(dropped == at(23, 9)) // the earliest deletion wins
    }

    @Test func deleteAllDataEmptiesTheStoreAndReseedsCategories() throws {
        let store = makeStore()
        store.save(CalTask(title: "Call Grandma", dueDay: day(23), categoryID: "personal"))
        store.save(CalEvent(title: "Lunch", start: at(23, 12), end: at(23, 13), categoryID: "personal",
                            recurrence: Recurrence(.weekly)))
        store.save(CalCategory(id: "study", name: "Study", colorToken: .teal, order: 4))
        try store.deleteAllData()
        #expect(store.tasks.isEmpty && store.appEvents.isEmpty)
        #expect(store.events(in: DateInterval(start: day(1), end: day(1, month: 3))).isEmpty)
        #expect(store.categories.map(\.id) == CalCategory.defaults.map(\.id))
        #expect(store.lastSeriesUndo == nil)
        // Nothing left on disk either.
        let fresh = LiveStore(container: store.container, clock: clock)
        #expect(fresh.tasks.isEmpty && fresh.appEvents.isEmpty)
    }

    @Test func recordsChangedAfterTheDeletionSurvive() throws {
        // Clock at 09:28: "old" records are stamped then; a record made after the cut-off stays.
        let store = makeStore()
        store.save(CalTask(title: "From the old account", dueDay: day(23), categoryID: "personal"))
        var later = clock
        later.now = { at(23, 12) }
        store.clock = later
        store.save(CalTask(title: "Made after deleting", dueDay: day(23), categoryID: "personal"))
        try store.deleteRecords(modifiedBefore: at(23, 10))
        #expect(store.tasks.map(\.title) == ["Made after deleting"])
        #expect(store.categories.count == 4)
    }

    @Test func deviceChoicesAreForgotten() {
        let store = makeStore(external: FakeCalendarSource())
        store.hiddenCalendarIDs = ["holidays"]
        store.defaultCalendarID = "work-cal"
        store.forgetDeviceChoices()
        #expect(store.hiddenCalendarIDs.isEmpty && store.defaultCalendarID == nil)
    }
}

// MARK: - Schema and first launch

@MainActor
@Suite("Schema")
struct SchemaTests {
    @Test func migrationPlanEndsAtTheCurrentSchema() {
        let versions = CalMigrationPlan.schemas.map { $0.versionIdentifier }
        #expect(versions == versions.sorted())
        #expect(CalMigrationPlan.schemas.last.map { ObjectIdentifier($0) } == ObjectIdentifier(CalMigrationPlan.current))
        #expect(CalMigrationPlan.stages.count == CalMigrationPlan.schemas.count - 1)
        #expect(CalDataContainer.schema.entities.count == CalMigrationPlan.current.models.count)
    }

    @Test func everyAttributeIsCloudKitCompatible() {
        for entity in CalDataContainer.schema.entities {
            #expect(entity.relationships.isEmpty, "\(entity.name) has a relationship")
            for attribute in entity.attributes {
                #expect(!attribute.isUnique, "\(entity.name).\(attribute.name) is unique")
                #expect(attribute.isOptional || attribute.defaultValue != nil,
                        "\(entity.name).\(attribute.name) needs a default or optional")
            }
        }
    }

    @Test func onDiskStoreReopensWithTheMigrationPlan() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("CalData-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("Cal.store")
        let defaults = UserDefaults(suiteName: "CalDataDisk-\(UUID().uuidString)")!
        do {
            let store = LiveStore(container: try CalDataContainer.make(.localOnly, url: url), clock: clock, defaults: defaults)
            store.save(CalTask(title: "Call Grandma", dueDay: day(23), categoryID: "personal"))
            store.save(CalEvent(title: "Standup", start: at(23, 9), end: at(23, 9, 15), categoryID: "work",
                                recurrence: Recurrence(.weekdays, end: .afterOccurrences(10))))
        }
        let reopened = LiveStore(container: try CalDataContainer.make(.localOnly, url: url), clock: clock, defaults: defaults)
        #expect(reopened.tasks.map(\.title) == ["Call Grandma"])
        #expect(reopened.appEvents.first?.recurrence == Recurrence(.weekdays, end: .afterOccurrences(10)))
        #expect(reopened.categories.count == 4) // not seeded twice
    }

    @Test func firstLaunchHasNoSampleData() {
        let store = makeStore()
        #expect(store.tasks.isEmpty)
        #expect(store.appEvents.isEmpty)
        #expect(store.events(in: DateInterval(start: day(1), end: day(1, year: 2027))).isEmpty)
        #expect(store.categories.map(\.id) == CalCategory.defaults.map(\.id))
    }
}

// MARK: - Reads: correctness of the indexes, speed

@MainActor
@Suite("Reads at scale", .serialized)
struct ScaleTests {
    /// Deterministic pseudo-random numbers.
    struct LCG {
        var state: UInt64
        mutating func next(_ n: Int) -> Int {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((state >> 33) % UInt64(n))
        }
    }

    /// ~5,000 events over two years (2% recurring, some multi-day and all-day) and 2,000 tasks.
    static func populated(events: Int = 5_000, tasks: Int = 2_000) throws -> LiveStore {
        let container = CalDataContainer.inMemory()
        let context = container.mainContext
        var rng = LCG(state: 42)
        let base = day(1, year: 2025)
        let frequencies = RecurrenceFrequency.allCases
        for i in 0..<events {
            let r = EventRecord(id: UUID())
            let start = cal.date(byAdding: .minute, value: rng.next(730 * 24 * 4) * 15, to: base)!
            var e = CalEvent(title: "Event \(i)", start: start, end: start.addingTimeInterval(TimeInterval(15 + rng.next(180)) * 60),
                             categoryID: "work")
            if i % 50 == 0 { e.recurrence = Recurrence(frequencies[i / 50 % frequencies.count], end: i % 100 == 0 ? .never : .afterOccurrences(30)) }
            if i % 97 == 0 { e.isAllDay = true; e.start = cal.startOfDay(for: start); e.end = cal.date(byAdding: .day, value: 1 + rng.next(4), to: e.start)! }
            r.apply(StoredEvent(event: e), now: at(1, 0), calendar: cal)
            context.insert(r)
        }
        for i in 0..<tasks {
            let r = TaskRecord(id: UUID())
            let due: Date? = i % 10 == 0 ? nil : cal.date(byAdding: .day, value: rng.next(730), to: base)
            r.apply(CalTask(title: "Task \(i)", dueDay: due, categoryID: "home", isDone: i % 3 == 0, order: Double(i)), now: at(1, 0), calendar: cal)
            context.insert(r)
        }
        try context.save()
        return LiveStore(container: container, clock: clock, defaults: UserDefaults(suiteName: "CalDataScale-\(UUID().uuidString)")!)
    }

    /// The obvious, slow answer: expand every stored event.
    static func naiveEvents(_ store: LiveStore, in interval: DateInterval) -> [CalEvent] {
        store.appEvents.flatMap { e in
            RecurrenceExpander.occurrences(of: e, in: interval, calendar: cal)
        }.sorted(by: CalSort.events)
    }

    @Test func indexedReadsMatchTheNaiveAnswer() throws {
        let store = try Self.populated(events: 1_500, tasks: 600)
        var rng = LCG(state: 7)
        for _ in 0..<60 {
            let start = cal.date(byAdding: .hour, value: rng.next(730 * 24), to: day(1, year: 2025))!
            let interval = DateInterval(start: start, duration: TimeInterval(1 + rng.next(24 * 40)) * 3_600)
            #expect(store.events(in: interval).map(\.id) == Self.naiveEvents(store, in: interval).map(\.id))
            let d = cal.startOfDay(for: start)
            #expect(Set(store.tasks(on: d).map(\.id)) == Set(store.tasks.filter { $0.dueDay.map { cal.isDate($0, inSameDayAs: d) } ?? false }.map(\.id)))
        }
    }

    @Test func taskIndexFollowsChanges() {
        let store = makeStore()
        let t = CalTask(title: "Call Grandma", dueDay: day(23), categoryID: "personal")
        store.save(t)
        #expect(store.tasks(on: day(23)).map(\.title) == ["Call Grandma"])
        var moved = t
        moved.dueDay = day(24)
        store.save(moved)
        #expect(store.tasks(on: day(23)).isEmpty)
        #expect(store.tasks(on: day(24)).map(\.title) == ["Call Grandma"])
        store.delete(moved)
        #expect(store.tasks(on: day(24)).isEmpty)
    }

    @Test func zeroLengthEventAtMidnightShowsOnItsDay() {
        let store = makeStore()
        store.save(CalEvent(title: "Deadline", start: day(23), end: day(23), categoryID: "work"))
        #expect(store.events(on: day(23)).map(\.title) == ["Deadline"])
        #expect(store.events(on: day(22)).isEmpty)
    }

    /// Budgets are for a Debug build on the simulator; a release build on a phone is faster.
    @Test func dayAndMonthQueriesStayFast() throws {
        let loadClock = ContinuousClock()
        var store: LiveStore!
        let load = try loadClock.measure { store = try Self.populated() }
        #expect(store.appEvents.count == 5_000 && store.tasks.count == 2_000)

        let month = DateInterval(start: day(1, month: 3), end: day(1, month: 4))
        let monthRead = loadClock.measure {
            for _ in 0..<10 { _ = store.events(in: month) }
        }
        // A month grid: every visible day's events and tasks (6 weeks).
        let grid = loadClock.measure {
            for i in 0..<42 {
                let d = cal.date(byAdding: .day, value: i, to: day(23, month: 2))!
                _ = store.events(on: d)
                _ = store.tasks(on: d)
            }
        }
        let today = loadClock.measure {
            _ = store.events(on: day(23))
            _ = store.tasks(on: day(23))
            _ = store.overdueTasks(today: day(23))
            _ = store.somedayTasks
        }
        print("Scale: populate+load \(load), 10× month \(monthRead), 42-day grid \(grid), today \(today)")
        #expect(monthRead < .milliseconds(250), "10 month reads took \(monthRead)")
        #expect(grid < .milliseconds(300), "42-day grid took \(grid)")
        #expect(today < .milliseconds(80), "today took \(today)")
    }

    @Test func notificationPlanStaysUnderTheSystemLimit() throws {
        let store = try Self.populated()
        // Every event gets two alerts, so the 14-day horizon holds far more than 64.
        let now = at(23, 9, month: 1, year: 2025)
        var c = clock
        c.now = { now }
        let horizon = DateInterval(start: c.startOfDay(now), end: c.day(now, plus: 14))
        let events = store.events(in: horizon).map { e -> CalEvent in var e = e; e.alertOffsets = [0, 900]; return e }
        var prefs = Prefs.preview
        prefs.morningSummary = true
        let plan = NotificationPlanner.plan(events: events, tasks: store.tasks, now: now, clock: c, prefs: prefs,
                                            eventsOn: { store.events(on: $0) }, tasksOn: { store.tasks(on: $0) })
        #expect(events.count * 2 > 64)
        #expect(plan.count == 60)
        #expect(plan.map(\.fireDate) == plan.map(\.fireDate).sorted())
        #expect(plan.allSatisfy { $0.fireDate > now })
        #expect(Set(plan.map(\.id)).count == plan.count)
    }
}

// MARK: - Recurrence: the skip-ahead shortcut against a plain walk

@Suite("Recurrence skip-ahead")
struct RecurrenceSkipAheadTests {
    /// Walks every step from the first occurrence (no shortcut).
    static func walk(start: Date, duration: TimeInterval, recurrence: Recurrence, excluded: [Date], in interval: DateInterval) -> [Date] {
        let excludedDays = Set(excluded.map { cal.startOfDay(for: $0) })
        var result: [Date] = []
        var ordinal = 0
        for index in 0..<5_000 {
            if case .afterOccurrences(let n) = recurrence.end, ordinal >= n { break }
            guard let date = RecurrenceExpander.nthStep(start: start, frequency: recurrence.frequency, index: index, calendar: cal) else { continue }
            if case .on(let last) = recurrence.end, cal.startOfDay(for: date) > cal.startOfDay(for: last) { break }
            if date >= interval.end { break }
            if recurrence.frequency == .weekdays, cal.isWeekendDay(date) { continue }
            ordinal += 1
            if excludedDays.contains(cal.startOfDay(for: date)) { continue }
            if date.addingTimeInterval(duration) > interval.start || (duration == 0 && date >= interval.start) { result.append(date) }
        }
        return result
    }

    @Test(arguments: RecurrenceFrequency.allCases)
    func shortcutMatchesAPlainWalk(_ frequency: RecurrenceFrequency) {
        var rng = ScaleTests.LCG(state: UInt64(frequency.hashValue & 0xFFFF) + 3)
        let ends: [RecurrenceEnd] = [.never, .afterOccurrences(17), .afterOccurrences(200), .on(day(30, month: 9, year: 2026))]
        for trial in 0..<40 {
            // Starts on any day of the month, including the 29th–31st, at any quarter hour.
            let start = cal.date(from: DateComponents(year: 2025, month: 1 + rng.next(12), day: 1 + rng.next(31),
                                                      hour: rng.next(24), minute: rng.next(4) * 15)) ?? day(1)
            let recurrence = Recurrence(frequency, end: ends[trial % ends.count])
            let duration = TimeInterval(rng.next(3) * 3_600)
            let excluded = [cal.date(byAdding: .day, value: 7 * rng.next(20), to: start)!]
            let from = cal.date(byAdding: .day, value: rng.next(600), to: start)!
            let interval = DateInterval(start: from, duration: TimeInterval(1 + rng.next(40)) * 86_400)
            let fast = RecurrenceExpander.occurrenceStarts(start: start, duration: duration, recurrence: recurrence,
                                                           excludedDays: excluded, in: interval, calendar: cal)
            #expect(fast == Self.walk(start: start, duration: duration, recurrence: recurrence, excluded: excluded, in: interval),
                    "\(frequency) from \(start) in \(interval)")
        }
    }

    @Test func weeklySeriesKeepsItsTimeAcrossDSTInNewYork() {
        var ny = Calendar(identifier: .gregorian)
        ny.timeZone = TimeZone(identifier: "America/New_York")!
        let start = ny.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 9))!
        let starts = RecurrenceExpander.occurrenceStarts(
            start: start, duration: 3_600, recurrence: Recurrence(.weekly),
            in: DateInterval(start: start, end: ny.date(from: DateComponents(year: 2026, month: 4, day: 1))!), calendar: ny)
        #expect(starts.count == 5)
        #expect(starts.allSatisfy { ny.component(.hour, from: $0) == 9 })
    }
}
