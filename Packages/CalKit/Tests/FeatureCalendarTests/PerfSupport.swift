import SwiftUI
import UIKit
import CalCore

// Shared perf harness (a twin lives in the other feature test target): a heavy seed, a store that counts
// queries, a UIKit host that lays SwiftUI out synchronously, and a timer.

/// ~5,000 events and ~2,000 tasks spread over three years around the preview day (2025–2027):
/// timed, all-day and multi-day events, some read-only; a few very busy days.
enum HeavySeed {
    static func store(clock: Clock = .preview) -> InMemoryStore {
        let cal = clock.calendar
        let first = cal.date(from: DateComponents(year: 2025, month: 1, day: 1))!
        let cats = CalCategory.defaults.map(\.id)
        var events: [CalEvent] = []
        var tasks: [CalTask] = []
        var rng = SplitMix(seed: 42)
        let days = 365 * 3
        events.reserveCapacity(5_000)
        while events.count < 4_900 {
            let d = cal.date(byAdding: .day, value: Int(rng.next() % UInt64(days)), to: first)!
            let startMin = 6 * 60 + Int(rng.next() % 14) * 60 + Int(rng.next() % 4) * 15
            let length = [15, 30, 45, 60, 90, 120, 180][Int(rng.next() % 7)]
            let i = events.count
            events.append(CalEvent(title: "Event \(i)", start: clock.date(on: d, minutes: startMin),
                                   end: clock.date(on: d, minutes: startMin + length),
                                   categoryID: cats[i % cats.count], isReadOnly: i % 17 == 0))
        }
        for i in 0..<100 { // all-day and multi-day
            let d = cal.date(byAdding: .day, value: Int(rng.next() % UInt64(days)), to: first)!
            let span = 1 + Int(rng.next() % 4)
            events.append(CalEvent(title: "Trip \(i)", start: cal.startOfDay(for: d),
                                   end: cal.date(byAdding: .day, value: span, to: cal.startOfDay(for: d))!,
                                   isAllDay: true, categoryID: cats[i % cats.count]))
        }
        // A crowded day in the preview month.
        let busy = clock.day(clock.today, plus: 5)
        for i in 0..<40 {
            events.append(CalEvent(title: "Crowded \(i)", start: clock.date(on: busy, minutes: 7 * 60 + i * 20),
                                   end: clock.date(on: busy, minutes: 7 * 60 + i * 20 + 30), categoryID: cats[i % 4]))
        }
        for i in 0..<2_000 {
            let d = cal.date(byAdding: .day, value: Int(rng.next() % UInt64(days)), to: first)!
            var t = CalTask(title: "Task \(i)", dueDay: cal.startOfDay(for: d), categoryID: cats[i % cats.count],
                            order: Double(i))
            if i % 3 == 0 { t.isDone = true; t.doneAt = d }
            tasks.append(t)
        }
        return InMemoryStore(categories: CalCategory.defaults, events: events, tasks: tasks, calendar: cal)
    }
}

struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// Forwards to an `InMemoryStore` and counts the queries a screen makes.
@MainActor
final class CountingStore: CalendarStore {
    let inner: InMemoryStore
    var queries = 0
    init(_ inner: InMemoryStore) { self.inner = inner }

    var categories: [CalCategory] { inner.categories }
    var tasks: [CalTask] { queries += 1; return inner.tasks }
    func events(in interval: DateInterval) -> [CalEvent] { queries += 1; return inner.events(in: interval) }
    func events(on day: Date) -> [CalEvent] { queries += 1; return inner.events(on: day) }
    func tasks(on day: Date) -> [CalTask] { queries += 1; return inner.tasks(on: day) }
    func overdueTasks(today: Date) -> [CalTask] { queries += 1; return inner.overdueTasks(today: today) }
    var somedayTasks: [CalTask] { inner.somedayTasks }
    func event(id: UUID) -> CalEvent? { inner.event(id: id) }
    func task(id: UUID) -> CalTask? { inner.task(id: id) }
    func save(_ event: CalEvent) -> CalEvent? { inner.save(event) }
    func save(_ task: CalTask) -> CalTask? { inner.save(task) }
    func delete(_ event: CalEvent) -> CalEvent? { inner.delete(event) }
    func delete(_ task: CalTask) -> CalTask? { inner.delete(task) }
    func toggleDone(_ task: CalTask) -> CalTask { inner.toggleDone(task) }
    func save(_ category: CalCategory) -> CalCategory? { inner.save(category) }
    func delete(_ category: CalCategory) -> CalCategory? { inner.delete(category) }
}

/// Hosts a view in a window-sized UIHostingController and lays it out on demand.
@MainActor
final class PerfHost<Content: View> {
    let controller: UIHostingController<Content>
    /// Package tests have no scene; `init(windowScene:)` needs one, and the scene-less inits are
    /// deprecated. Created through NSObject's `init` so laying out still has a window to drive it.
    let window = (UIWindow.self as NSObject.Type).init() as! UIWindow

    init(_ view: Content, size: CGSize = CGSize(width: 402, height: 874)) {
        controller = UIHostingController(rootView: view)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = controller
        window.isHidden = false
        controller.view.frame = window.bounds
        layout()
    }

    /// Flushes pending SwiftUI updates and lays out.
    func layout() {
        RunLoop.main.run(until: Date())
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
    }
}

enum Perf {
    /// Median milliseconds of `runs` runs of `body` (after one warm-up run).
    @MainActor
    static func median(runs: Int = 9, _ body: () -> Void) -> Double {
        body()
        var samples: [Double] = []
        let clock = ContinuousClock()
        for _ in 0..<runs {
            let d = clock.measure(body)
            samples.append(Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000)
        }
        return samples.sorted()[samples.count / 2]
    }

    static func line(_ name: String, ms: Double, queries: Int) -> String {
        "PERF \(name): \(String(format: "%.2f", ms)) ms, \(queries) store queries"
    }
}
