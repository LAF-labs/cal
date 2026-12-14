import Foundation
import SwiftData
import Testing
@testable import CalData
import CalCore

// Property and fuzz tests: random inputs from a seeded generator (so a failure reproduces), then
// checks of what must always hold. Plus performance budgets at 10,000 events / 5,000 tasks.

typealias LCG = ScaleTests.LCG

private func gregorian(_ zone: String) -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: zone)!
    return c
}

@Suite("Properties: days, time zones and recurrence")
struct DateMathPropertyTests {
    static let zones = ["Asia/Seoul", "Europe/London", "America/New_York", "America/Los_Angeles", "Australia/Sydney",
                        "Pacific/Auckland", "Asia/Kolkata", "America/St_Johns", "Pacific/Kiritimati", "Pacific/Pago_Pago", "UTC"]

    /// A floating day read in any zone is the same calendar date it was written for.
    @Test func floatingDaysKeepTheirDateInEveryZone() {
        var rng = LCG(state: 2026)
        for _ in 0..<2_000 {
            let from = gregorian(Self.zones[rng.next(Self.zones.count)])
            let to = gregorian(Self.zones[rng.next(Self.zones.count)])
            let parts = DateComponents(year: 2000 + rng.next(60), month: 1 + rng.next(12), day: 1 + rng.next(28))
            let local = from.date(from: parts)!
            let read = FloatingDay.load(FloatingDay.store(local, in: from), in: to)
            #expect(to.dateComponents([.year, .month, .day], from: read) == parts)
            #expect(to.startOfDay(for: read) == read)
            // Writing again in the new zone gives the same stored value.
            #expect(FloatingDay.store(read, in: to) == FloatingDay.store(local, in: from))
        }
    }

    /// Across DST changes a series keeps its wall-clock time (except inside a skipped hour),
    /// occurrences strictly increase, and each frequency lands on the right days.
    @Test(arguments: ["America/New_York", "Europe/London", "Australia/Sydney", "America/Los_Angeles", "Pacific/Auckland"])
    func seriesKeepTheirWallClockAcrossDST(zone: String) {
        let c = gregorian(zone)
        var rng = LCG(state: UInt64(zone.utf8.count) * 31)
        for _ in 0..<60 {
            let frequency = RecurrenceFrequency.allCases[rng.next(RecurrenceFrequency.allCases.count)]
            let parts = DateComponents(year: 2025 + rng.next(2), month: 1 + rng.next(12), day: 1 + rng.next(28),
                                       hour: rng.next(24), minute: rng.next(4) * 15)
            guard let start = c.date(from: parts) else { continue }
            let wall = c.dateComponents([.hour, .minute], from: start)
            let interval = DateInterval(start: start, duration: 400 * 86_400)
            let starts = RecurrenceExpander.occurrenceStarts(start: start, duration: 1_800, recurrence: Recurrence(frequency),
                                                             excludedDays: [], in: interval, calendar: c)
            #expect(!starts.isEmpty)
            #expect(zip(starts, starts.dropFirst()).allSatisfy { $0 < $1 }, "\(zone) \(frequency) increases")
            for s in starts {
                let got = c.dateComponents([.hour, .minute], from: s)
                // In a spring-forward gap the time moves by the skipped hour; nowhere else.
                let gap = c.timeZone.daylightSavingTimeOffset(for: s) != c.timeZone.daylightSavingTimeOffset(for: s.addingTimeInterval(-3_600 * 2))
                #expect(got == wall || gap, "\(zone) \(frequency) from \(start): \(s)")
                switch frequency {
                case .weekdays: #expect(!c.isDateInWeekend(s))
                case .weekly, .biweekly: #expect(c.component(.weekday, from: s) == c.component(.weekday, from: start))
                case .monthly: #expect(c.component(.day, from: s) == c.component(.day, from: start))
                case .daily: break
                }
            }
            if frequency == .biweekly, starts.count > 1 {
                #expect(zip(starts, starts.dropFirst()).allSatisfy { c.dateComponents([.day], from: c.startOfDay(for: $0), to: c.startOfDay(for: $1)).day == 14 })
            }
        }
    }

    /// Count-limited series give exactly `n` occurrences (none excluded), and `.on` ends stop on that day.
    @Test func endRulesHoldForRandomSeries() {
        var rng = LCG(state: 77)
        let c = gregorian("Asia/Seoul")
        for _ in 0..<200 {
            let frequency = RecurrenceFrequency.allCases[rng.next(RecurrenceFrequency.allCases.count)]
            let start = c.date(from: DateComponents(year: 2026, month: 1 + rng.next(12), day: 1 + rng.next(28), hour: rng.next(24)))!
            let n = 1 + rng.next(40)
            let all = DateInterval(start: start, duration: 5 * 365 * 86_400)
            let counted = RecurrenceExpander.occurrenceStarts(start: start, duration: 0, recurrence: Recurrence(frequency, end: .afterOccurrences(n)),
                                                              excludedDays: [], in: all, calendar: c)
            #expect(counted.count == n, "\(frequency) ×\(n) from \(start)")
            let last = c.startOfDay(for: c.date(byAdding: .day, value: rng.next(200), to: start)!)
            let until = RecurrenceExpander.occurrenceStarts(start: start, duration: 0, recurrence: Recurrence(frequency, end: .on(last)),
                                                            excludedDays: [], in: all, calendar: c)
            #expect(until.allSatisfy { c.startOfDay(for: $0) <= last })
            let open = RecurrenceExpander.occurrenceStarts(start: start, duration: 0, recurrence: Recurrence(frequency),
                                                           excludedDays: [], in: all, calendar: c)
            #expect(until == open.filter { c.startOfDay(for: $0) <= last })
        }
    }
}

@MainActor
@Suite("Properties: undo and store invariants", .serialized)
struct StorePropertyTests {
    static let window = DateInterval(start: day(1), end: day(1, month: 5))

    struct State: Equatable {
        var events: [CalEvent]
        var occurrences: [CalEvent]
        var tasks: [CalTask]
        var categories: [CalCategory]
    }

    static func state(_ store: LiveStore) -> State {
        State(events: store.appEvents, occurrences: store.events(in: window),
              tasks: store.tasks.sorted { $0.id.uuidString < $1.id.uuidString }, categories: store.categories)
    }

    /// Any scoped edit or delete of a series, undone, gives back exactly the state before it,
    /// in memory and on disk.
    @Test func everySeriesEditUndoesExactly() {
        let store = makeStore()
        var rng = LCG(state: 5)
        for (i, f) in RecurrenceFrequency.allCases.enumerated() {
            let start = at(5 + i, 8 + i)
            let end: RecurrenceEnd = [.never, .afterOccurrences(12), .on(day(20, month: 3))][i % 3]
            store.save(CalEvent(title: "Series \(i)", start: start, end: start.addingTimeInterval(3_600), categoryID: "work",
                                alertOffsets: [600], recurrence: Recurrence(f, end: end)))
        }
        let scopes = RecurrenceScope.allCases
        for step in 0..<120 {
            let series = store.appEvents.filter { $0.recurrence != nil }
            guard !series.isEmpty else { break }
            let pick = series[rng.next(series.count)]
            let occurrences = store.events(in: Self.window).filter { $0.id == pick.id }
            guard !occurrences.isEmpty else { continue }
            let occ = occurrences[rng.next(occurrences.count)]
            let before = Self.state(store)
            let scope = scopes[rng.next(scopes.count)]
            if rng.next(4) == 0 {
                store.delete(occ, scope: scope, occurrenceStart: occ.start)
            } else {
                var edited = occ
                switch rng.next(4) {
                case 0: edited.title = "Edited \(step)"
                case 1:
                    let shift = TimeInterval(rng.next(9) - 4) * 86_400 + TimeInterval(rng.next(5) - 2) * 3_600
                    edited.start += shift
                    edited.end += shift
                case 2: edited.alertOffsets = rng.next(2) == 0 ? [] : [TimeInterval(rng.next(6)) * 600]
                default: edited.isAllDay.toggle(); if edited.isAllDay { edited.start = cal.startOfDay(for: edited.start); edited.end = cal.date(byAdding: .day, value: 1, to: edited.start)! }
                }
                store.save(edited, scope: scope, occurrenceStart: occ.start)
            }
            #expect(store.undoLastSeriesEdit(), "step \(step): undo available")
            #expect(Self.state(store) == before, "step \(step): \(scope) undone exactly")
            // Sometimes keep an edit, so later steps start from varied states.
            if rng.next(3) == 0 {
                var kept = occ
                kept.title = "Kept \(step)"
                store.save(kept, scope: .allEvents, occurrenceStart: occ.start)
            }
        }
        let reopened = LiveStore(container: store.container, clock: clock, defaults: UserDefaults(suiteName: "CalProp-\(UUID().uuidString)")!)
        #expect(Self.state(reopened) == Self.state(store))
    }

    /// Random mixes of every kind of write, imports and reloads keep the store's invariants.
    @Test(arguments: [UInt64(1), 2, 3])
    func randomOperationsKeepInvariants(seed: UInt64) throws {
        let kvs = FakeKVS()
        let container = CalDataContainer.inMemory()
        let defaults = UserDefaults(suiteName: "CalProp-\(UUID().uuidString)")!
        let store = LiveStore(container: container, clock: clock, defaults: defaults, accountFlags: kvs)
        var rng = LCG(state: seed)
        func randomDay() -> Date { day(1 + rng.next(28), month: 1 + rng.next(4)) }
        func randomCategory() -> String { store.categories[rng.next(store.categories.count)].id }

        for step in 0..<220 {
            switch rng.next(14) {
            case 0, 1:
                store.save(CalTask(title: "Task \(step)", dueDay: rng.next(5) == 0 ? nil : randomDay(), categoryID: randomCategory(), order: Double(step)))
            case 2:
                if let t = store.tasks.pick(&rng) { store.toggleDone(t) }
            case 3:
                if var t = store.tasks.pick(&rng) { t.dueDay = randomDay(); t.title += "·"; store.save(t) }
            case 4:
                if let t = store.tasks.pick(&rng) { store.delete(t) }
            case 5, 6:
                let start = cal.date(byAdding: .minute, value: rng.next(96) * 15, to: randomDay())!
                let recurrence: Recurrence? = rng.next(3) == 0 ? Recurrence(RecurrenceFrequency.allCases[rng.next(5)], end: .afterOccurrences(1 + rng.next(20))) : nil
                store.save(CalEvent(title: "Event \(step)", start: start, end: start.addingTimeInterval(TimeInterval(1 + rng.next(8)) * 900),
                                    categoryID: randomCategory(), recurrence: recurrence, location: rng.next(2) == 0 ? "Place \(step)" : nil))
            case 7:
                let occ = store.events(in: Self.window).pick(&rng)
                if var e = occ {
                    let original = e.start
                    let shift = TimeInterval(rng.next(5) - 2) * 86_400
                    e.start += shift
                    e.end += shift
                    store.save(e, scope: RecurrenceScope.allCases[rng.next(3)], occurrenceStart: original)
                }
            case 8:
                if let e = store.events(in: Self.window).pick(&rng) {
                    store.delete(e, scope: RecurrenceScope.allCases[rng.next(3)], occurrenceStart: e.start)
                }
            case 9:
                if rng.next(2) == 0 || store.categories.count < 3 {
                    store.save(CalCategory(id: "c\(step)", name: "Cat \(step)", colorToken: CategoryColor.allCases[rng.next(CategoryColor.allCases.count)], order: 10 + step))
                } else {
                    let victim = store.categories[rng.next(store.categories.count)]
                    let target = store.categories.first { $0.id != victim.id }!
                    store.deleteCategory(victim, moveItemsTo: target.id)
                }
            case 10:
                // A CloudKit import brings an older duplicate of something we have.
                if let t = store.tasks.pick(&rng) {
                    let ctx = ModelContext(container)
                    let dup = TaskRecord(id: t.id)
                    var old = t
                    old.title = "Stale copy"
                    dup.apply(old, now: .distantPast.addingTimeInterval(86_400), calendar: cal)
                    ctx.insert(dup)
                    try ctx.save()
                    store.reload()
                }
            case 11:
                // Backup and merge it back: nothing may change.
                let before = Self.state(store)
                try store.importBackup(store.exportBackup(), mode: .merge)
                #expect(Self.state(store) == before, "step \(step): self-merge is a no-op")
            case 12:
                _ = store.undoLastSeriesEdit()
            default:
                store.reload()
            }
            if step % 20 == 19 { try Self.checkInvariants(store, step: step) }
        }
        try Self.checkInvariants(store, step: -1)
    }

    static func checkInvariants(_ store: LiveStore, step: Int) throws {
        let note = "after step \(step)"
        #expect(Set(store.tasks.map(\.id)).count == store.tasks.count, "unique tasks \(note)")
        #expect(Set(store.appEvents.map(\.id)).count == store.appEvents.count, "unique events \(note)")
        #expect(Set(store.categories.map(\.id)).count == store.categories.count, "unique categories \(note)")
        #expect(!store.categories.isEmpty)
        let ids = Set(store.categories.map(\.id))
        #expect(store.tasks.allSatisfy { ids.contains($0.categoryID) }, "task categories exist \(note)")
        #expect(store.appEvents.allSatisfy { ids.contains($0.categoryID) }, "event categories exist \(note)")
        #expect(!store.tasks.contains { $0.title == "Stale copy" }, "older duplicates never win \(note)")
        // Reads agree with a store freshly opened from the same database, per range and per day
        // (the slow expansion can't be the reference: it doesn't know excluded days).
        let fresh = LiveStore(container: store.container, clock: clock, defaults: UserDefaults(suiteName: "CalProp-\(UUID().uuidString)")!)
        func keys(_ events: [CalEvent]) -> [String] { events.map { "\($0.id)@\($0.start.timeIntervalSince1970)" }.sorted() }
        #expect(keys(store.events(in: window)) == keys(fresh.events(in: window)), "range read \(note)")
        for d in stride(from: 0, to: 120, by: 7) {
            let dayStart = cal.date(byAdding: .day, value: d, to: window.start)!
            #expect(keys(store.events(on: dayStart)) == keys(fresh.events(on: dayStart)), "day read \(note)")
            #expect(Set(store.tasks(on: dayStart).map(\.id)) == Set(fresh.tasks(on: dayStart).map(\.id)))
        }
        // Series without exclusions also match the slow expansion.
        let plain = store.appEvents.filter { e in store.stored[e.id]?.excludedDays.isEmpty ?? true }
        let plainIDs = Set(plain.map(\.id))
        #expect(keys(store.events(in: window).filter { plainIDs.contains($0.id) })
                == keys(plain.flatMap { RecurrenceExpander.occurrences(of: $0, in: window, calendar: cal) }), "expansion \(note)")
        // A store opened from the same database agrees, and reading it again writes nothing.
        #expect(state(fresh) == state(store), "reopen \(note)")
        let ctx = ModelContext(store.container)
        _ = LiveStore.snapshot(from: ctx, options: store.readOptions)
        #expect(!ctx.hasChanges, "idempotent read \(note)")
        // The backup is lossless at every point.
        let copy = LiveStore(container: CalDataContainer.inMemory(), clock: clock, defaults: UserDefaults(suiteName: "CalProp-\(UUID().uuidString)")!)
        try copy.importBackup(store.exportBackup(), mode: .replace)
        #expect(state(copy) == state(store), "backup round trip \(note)")
    }
}

extension Array {
    func pick(_ rng: inout LCG) -> Element? { isEmpty ? nil : self[rng.next(count)] }
}

/// Budgets at 10,000 events and 5,000 tasks (Debug build, simulator). They fail if a query gets
/// slower than its budget, so a regression shows up in tests rather than on a phone.
@MainActor
@Suite("Performance budgets: 10k events, 5k tasks", .serialized)
struct PerformanceBudgetTests {
    static let t = ContinuousClock()

    static func ms(_ d: Duration) -> Double { Double(d.components.seconds) * 1_000 + Double(d.components.attoseconds) / 1e15 }

    @Test func dayAndMonthQueriesStayWithinBudget() throws {
        let setup = Self.t.now
        let store = try ScaleTests.populated(events: 10_000, tasks: 5_000)
        let opened = Self.t.now - setup
        let days = (0..<60).map { cal.date(byAdding: .day, value: $0, to: day(1))! }
        let months = (0..<24).map { i -> DateInterval in
            let s = cal.date(byAdding: .month, value: i, to: day(1, year: 2025))!
            return DateInterval(start: s, end: cal.date(byAdding: .month, value: 1, to: s)!)
        }
        let monthsCold = Self.t.measure { for m in months { _ = store.events(in: m) } }
        let monthsWarm = Self.t.measure { for m in months { _ = store.events(in: m) } }
        let daysCold = Self.t.measure { for d in days { _ = store.events(on: d) } }
        let daysWarm = Self.t.measure { for d in days { _ = store.events(on: d) } }
        let taskDays = Self.t.measure { for d in days { _ = store.tasks(on: d) } }
        let overdue = Self.t.measure { for d in days.prefix(10) { _ = store.overdueTasks(today: d) } }
        let snapshot = Self.t.measure { _ = store.upcomingSnapshot(days: 14) }
        // A write, then the reads a screen does right after it.
        let write = Self.t.measure {
            store.save(CalEvent(title: "One more", start: at(23, 9), end: at(23, 10), categoryID: "work"))
            _ = store.events(on: day(23))
            _ = store.events(in: months[12])
        }
        let perMonthCold = Self.ms(monthsCold) / Double(months.count), perMonthWarm = Self.ms(monthsWarm) / Double(months.count)
        let perDayCold = Self.ms(daysCold) / Double(days.count), perDayWarm = Self.ms(daysWarm) / Double(days.count)
        let perTaskDay = Self.ms(taskDays) / Double(days.count)
        print(String(format: "Perf budget (10k/5k): load %.0f ms · month cold %.2f / warm %.3f ms · day cold %.2f / warm %.3f ms · tasks/day %.3f ms · overdue %.2f ms · snapshot 14d %.1f ms · write+reads %.1f ms",
                     Self.ms(opened), perMonthCold, perMonthWarm, perDayCold, perDayWarm, perTaskDay, Self.ms(overdue) / 10, Self.ms(snapshot), Self.ms(write)))
        #expect(perMonthCold < 25, "month query (cold) \(perMonthCold) ms")
        #expect(perMonthWarm < 1, "month query (warm) \(perMonthWarm) ms")
        #expect(perDayCold < 2, "day query (cold) \(perDayCold) ms")
        #expect(perDayWarm < 0.5, "day query (warm) \(perDayWarm) ms")
        #expect(perTaskDay < 1, "tasks on a day \(perTaskDay) ms")
        #expect(Self.ms(overdue) / 10 < 15, "overdue tasks")
        #expect(Self.ms(snapshot) < 60, "14-day snapshot")
        #expect(Self.ms(write) < 50, "write + reads")
    }

    @Test func storeOpensWithinBudget() throws {
        let store = try ScaleTests.populated(events: 10_000, tasks: 5_000)
        let read = Self.t.measure { _ = LiveStore.snapshot(from: ModelContext(store.container), options: store.readOptions) }
        let backup = Self.t.measure { _ = try? store.exportBackup() }
        print(String(format: "Perf budget (10k/5k): full read %.0f ms · backup export %.0f ms", Self.ms(read), Self.ms(backup)))
        #expect(Self.ms(read) < 1_500, "full store read")
        #expect(Self.ms(backup) < 2_000, "backup export")
    }
}

@MainActor
@Suite("Engine: late writes to deleted categories")
struct DeletedCategoryWriteTests {
    /// Found by `randomOperationsKeepInvariants`: undoing a series edit made before its category
    /// was deleted brought the deleted category back onto the event.
    @Test func undoAfterCategoryDeleteFollowsTheMove() throws {
        let store = makeStore()
        store.save(CalCategory(id: "garden", name: "Garden", colorToken: .green, order: 9))
        let series = CalEvent(title: "Water plants", start: at(19, 8), end: at(19, 9), categoryID: "garden", recurrence: Recurrence(.weekly))
        store.save(series)
        var edited = try #require(store.event(id: series.id))
        edited.title = "Water the plants"
        store.save(edited, scope: .allEvents, occurrenceStart: at(26, 8))
        store.deleteCategory(try #require(store.category(id: "garden")), moveItemsTo: CalCategory.homeID)
        #expect(store.undoLastSeriesEdit())
        #expect(store.event(id: series.id)?.title == "Water plants")
        #expect(store.event(id: series.id)?.categoryID == CalCategory.homeID)
        // An editor opened before the delete saves into the moved-to category too.
        store.save(CalTask(title: "Buy soil", dueDay: day(23), categoryID: "garden"))
        #expect(store.tasks.first { $0.title == "Buy soil" }?.categoryID == CalCategory.homeID)
        // Undo of the delete itself (category first) puts items back where they were.
        store.save(CalCategory(id: "garden", name: "Garden", colorToken: .green, order: 9))
        store.save(CalTask(title: "Rake", dueDay: day(23), categoryID: "garden"))
        #expect(store.tasks.first { $0.title == "Rake" }?.categoryID == "garden")
    }
}
