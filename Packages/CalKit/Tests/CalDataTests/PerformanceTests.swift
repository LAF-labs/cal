import Foundation
import Testing
import SwiftData
@testable import CalData
import CalCore

/// Timings at launch scale: ~5,000 app events and ~2,000 tasks over three years, plus an EventKit
/// calendar with ~6,000 events. Each test prints its numbers (`Perf:` lines) so runs can be compared.
///
/// Budgets are for a Debug build on the simulator, loose enough not to flake; a release build on a
/// phone is several times faster.
@MainActor
@Suite("Performance", .serialized)
struct PerformanceTests {
    static let span = 3 * 365
    static let base = day(1, year: 2025)

    /// Deterministic store: 2% of events recurring (every frequency), some all-day and multi-day.
    static func populated(events: Int = 5_000, tasks: Int = 2_000, external: ExternalCalendarSource? = nil) throws -> LiveStore {
        let container = CalDataContainer.inMemory()
        let context = container.mainContext
        var rng = ScaleTests.LCG(state: 99)
        let frequencies = RecurrenceFrequency.allCases
        for i in 0..<events {
            let start = cal.date(byAdding: .minute, value: rng.next(span * 24 * 4) * 15, to: base)!
            var e = CalEvent(title: "Event \(i)", start: start, end: start.addingTimeInterval(TimeInterval(15 + rng.next(180)) * 60),
                             categoryID: i % 2 == 0 ? "work" : "personal")
            if i % 50 == 0 { e.recurrence = Recurrence(frequencies[i / 50 % frequencies.count], end: i % 100 == 0 ? .never : .afterOccurrences(40)) }
            if i % 97 == 0 { e.isAllDay = true; e.start = cal.startOfDay(for: start); e.end = cal.date(byAdding: .day, value: 1 + rng.next(4), to: e.start)! }
            let r = EventRecord(id: UUID())
            r.apply(StoredEvent(event: e), now: at(1, 0), calendar: cal)
            context.insert(r)
        }
        for i in 0..<tasks {
            let due: Date? = i % 10 == 0 ? nil : cal.date(byAdding: .day, value: rng.next(span), to: base)
            let r = TaskRecord(id: UUID())
            r.apply(CalTask(title: "Task \(i)", dueDay: due, categoryID: "home", isDone: i % 3 == 0, order: Double(i)), now: at(1, 0), calendar: cal)
            context.insert(r)
        }
        try context.save()
        return LiveStore(container: container, clock: clock, external: external,
                         defaults: UserDefaults(suiteName: "CalDataPerf-\(UUID().uuidString)")!)
    }

    /// An EventKit stand-in with `count` events spread over the same three years, answered from a
    /// sorted array (EventKit's own predicate cost isn't what we measure here).
    static func bigCalendar(_ count: Int = 6_000) -> SortedCalendarSource {
        var rng = ScaleTests.LCG(state: 5)
        let items = (0..<count).map { i -> ExternalEvent in
            let start = cal.date(byAdding: .minute, value: rng.next(span * 24 * 4) * 15, to: base)!
            return ExternalEvent(identifier: "ek-\(i)", calendarID: i % 3 == 0 ? "holidays" : "work-cal", title: "Meeting \(i)",
                                 start: start, end: start.addingTimeInterval(TimeInterval(30 + rng.next(90)) * 60))
        }
        return SortedCalendarSource(items)
    }

    static func ms(_ d: Duration) -> String {
        String(format: "%.2f ms", Double(d.components.seconds) * 1_000 + Double(d.components.attoseconds) / 1e15)
    }

    static let t = ContinuousClock()

    /// Months the app shows around "now" (Jan 2026), plus the 6-week grid.
    static func months(_ n: Int) -> [DateInterval] {
        (0..<n).map { i in
            let s = cal.date(byAdding: .month, value: i, to: day(1, month: 1, year: 2025))!
            return DateInterval(start: s, end: cal.date(byAdding: .month, value: 1, to: s)!)
        }
    }

    @Test func loadAndReads() throws {
        var store: LiveStore!
        let build = try Self.t.measure { store = try Self.populated() }
        let reload = Self.t.measure { store.reload() }
        let months = Self.months(36)
        let coldMonths = Self.t.measure { for m in months { _ = store.events(in: m) } }
        let warmMonths = Self.t.measure { for m in months { _ = store.events(in: m) } }
        let grid = Self.t.measure {
            for i in 0..<42 {
                let d = cal.date(byAdding: .day, value: i, to: day(29, month: 12, year: 2025))!
                _ = store.events(on: d)
                _ = store.tasks(on: d)
            }
        }
        let today = Self.t.measure {
            _ = store.events(on: day(23))
            _ = store.tasks(on: day(23))
            _ = store.overdueTasks(today: day(23))
            _ = store.somedayTasks
        }
        print("Perf: build \(Self.ms(build)) · reload \(Self.ms(reload)) · 36 months cold \(Self.ms(coldMonths)) · warm \(Self.ms(warmMonths)) · 42-day grid \(Self.ms(grid)) · today \(Self.ms(today))")
        #expect(reload < .milliseconds(1_500))
        #expect(warmMonths < .milliseconds(400))
        #expect(grid < .milliseconds(150))
    }

    @Test func writes() throws {
        let store = try Self.populated()
        let month = DateInterval(start: day(1), end: day(1, month: 2))
        _ = store.events(in: month)
        _ = store.tasks(on: day(23))
        var saves: [Duration] = []
        var created: [CalEvent] = []
        for i in 0..<20 {
            let e = CalEvent(title: "New \(i)", start: at(10 + i % 10, 9), end: at(10 + i % 10, 10), categoryID: "work")
            saves.append(Self.t.measure {
                store.save(e)
                _ = store.events(in: month)
            })
            created.append(e)
        }
        var deletes: [Duration] = []
        for e in created {
            deletes.append(Self.t.measure {
                store.delete(e)
                _ = store.events(in: month)
            })
        }
        let openTask = try #require(store.tasks.first { !$0.isDone && $0.dueDay != nil })
        var toggles: [Duration] = []
        for _ in 0..<20 {
            toggles.append(Self.t.measure {
                store.toggleDone(openTask)
                _ = store.tasks(on: openTask.dueDay!)
                _ = store.overdueTasks(today: day(23))
            })
        }
        var taskSaves: [Duration] = []
        for i in 0..<20 {
            var t = openTask
            t.title = "Renamed \(i)"
            taskSaves.append(Self.t.measure {
                store.save(t)
                _ = store.tasks(on: openTask.dueDay!)
            })
        }
        func median(_ d: [Duration]) -> Duration { d.sorted()[d.count / 2] }
        print("Perf: save event \(Self.ms(median(saves))) · delete event \(Self.ms(median(deletes))) · toggle done \(Self.ms(median(toggles))) · save task \(Self.ms(median(taskSaves))) (medians, incl. the next read)")
        #expect(median(saves) < .milliseconds(60))
        #expect(median(toggles) < .milliseconds(40))
    }

    @Test func recurringSeries() throws {
        // 300 open-ended series of every frequency, read month by month over three years.
        let container = CalDataContainer.inMemory()
        let freqs = RecurrenceFrequency.allCases
        for i in 0..<300 {
            let start = cal.date(byAdding: .hour, value: i * 7, to: Self.base)!
            let r = EventRecord(id: UUID())
            r.apply(StoredEvent(event: CalEvent(title: "Series \(i)", start: start, end: start.addingTimeInterval(3_600), categoryID: "work",
                                                recurrence: Recurrence(freqs[i % freqs.count]))), now: at(1, 0), calendar: cal)
            container.mainContext.insert(r)
        }
        try container.mainContext.save()
        let store = LiveStore(container: container, clock: clock, defaults: UserDefaults(suiteName: "CalDataPerf-\(UUID().uuidString)")!)
        let months = Self.months(36)
        let cold = Self.t.measure { for m in months { _ = store.events(in: m) } }
        let warm = Self.t.measure { for m in months { _ = store.events(in: m) } }
        let days = Self.t.measure { for i in 0..<42 { _ = store.events(on: cal.date(byAdding: .day, value: i, to: day(29, month: 12, year: 2025))!) } }
        print("Perf: 300 series · 36 months cold \(Self.ms(cold)) · warm \(Self.ms(warm)) · 42 days \(Self.ms(days))")
        #expect(warm < .milliseconds(800))
    }

    @Test func eventKitMerge() throws {
        let source = Self.bigCalendar()
        let store = try Self.populated(events: 1_000, tasks: 100, external: source)
        let months = Self.months(36)
        let cold = Self.t.measure { for m in months { _ = store.events(in: m) } }
        let warm = Self.t.measure { for m in months { _ = store.events(in: m) } }
        let grid = Self.t.measure { for i in 0..<42 { _ = store.events(on: cal.date(byAdding: .day, value: i, to: day(29, month: 12, year: 2025))!) } }
        // A change in another app (or a sync) drops the cache.
        let change = Self.t.measure {
            source.onChange?()
            _ = store.events(in: DateInterval(start: day(1), end: day(1, month: 2)))
        }
        print("Perf: EventKit 6,000 + app 1,000 · 36 months cold \(Self.ms(cold)) · warm \(Self.ms(warm)) · 42-day grid \(Self.ms(grid)) · change + month \(Self.ms(change)) · fetches \(source.fetches)")
        #expect(warm < .milliseconds(500))
    }

    @Test func cloudKitImportChurn() async throws {
        let store = try Self.populated()
        _ = store.events(in: DateInterval(start: day(1), end: day(1, month: 2)))
        // Remote-change notifications with nothing new (CloudKit posts many while importing).
        let observed = Counter()
        func track() {
            withObservationTracking { _ = store.tasks; _ = store.appEvents; _ = store.categories } onChange: { observed.bump() }
        }
        track()
        let idle = Self.t.measure { store.reload() }
        let observedIdle = observed.value
        // One real change arrives from another device.
        let other = ModelContext(store.container)
        let r = TaskRecord(id: UUID())
        r.apply(CalTask(title: "From iPad", dueDay: day(23), categoryID: "home"), now: at(23, 9), calendar: cal)
        other.insert(r)
        try other.save()
        track()
        let changed = Self.t.measure { store.reload() }
        print("Perf: reload with no change \(Self.ms(idle)) (UI invalidated: \(observedIdle > 0)) · with one change \(Self.ms(changed))")
        #expect(store.tasks(on: day(23)).contains { $0.title == "From iPad" })
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    var value: Int { lock.withLock { n } }
    func bump() { lock.withLock { n += 1 } }
}

/// EventKit stand-in for big calendars: binary-searches a sorted list and counts fetches.
@MainActor
final class SortedCalendarSource: ExternalCalendarSource {
    var access: CalendarAccess = .fullAccess
    var onChange: (@MainActor () -> Void)?
    let items: [ExternalEvent]
    var fetches = 0

    init(_ items: [ExternalEvent]) { self.items = items.sorted { $0.start < $1.start } }

    func requestFullAccess() async -> CalendarAccess { access }
    func calendars() -> [ExternalCalendar] {
        [ExternalCalendar(id: "work-cal", title: "Work", sourceTitle: "iCloud", colorHex: "#3478F6", isReadOnly: false),
         ExternalCalendar(id: "holidays", title: "Holidays", sourceTitle: "Subscribed", colorHex: "#34C759", isReadOnly: true)]
    }
    func events(in interval: DateInterval) -> [ExternalEvent] {
        fetches += 1
        let earliest = interval.start.addingTimeInterval(-86_400)
        var lo = 0, hi = items.count
        while lo < hi { let m = (lo + hi) / 2; if items[m].start < earliest { lo = m + 1 } else { hi = m } }
        var out: [ExternalEvent] = []
        while lo < items.count, items[lo].start < interval.end {
            if items[lo].end > interval.start { out.append(items[lo]) }
            lo += 1
        }
        return out
    }
    func event(identifier: String) -> ExternalEvent? { items.first { $0.identifier == identifier } }
    func event(sharedIdentifier: String) -> ExternalEvent? { items.first { $0.sharedIdentifier == sharedIdentifier } }
    func update(identifier: String, occurrenceStart: Date?, with update: ExternalEventUpdate, span: ExternalSpan) throws(ExternalCalendarError) -> String { identifier }
    func delete(identifier: String, occurrenceStart: Date?, span: ExternalSpan) throws(ExternalCalendarError) {}
    func create(_ event: ExternalEventUpdate, calendarID: String) throws(ExternalCalendarError) -> String { "new" }
}
