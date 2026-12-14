import Foundation
import CalCore

/// The five sections of the Tasks screen, top to bottom.
public enum TaskGroup: String, CaseIterable, Identifiable, Sendable {
    case overdue, today, tomorrow, later, someday

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .overdue: TasksCopy.l("Overdue")
        case .today: TasksCopy.l("Today")
        case .tomorrow: TasksCopy.l("Tomorrow")
        case .later: TasksCopy.l("Later")
        case .someday: TasksCopy.l("Someday")
        }
    }
}

/// What the Tasks screen shows for one set of inputs: sections of rows and the headline counts.
///
/// Pure value logic (no SwiftUI) so it can be tested. `settling` carries the done-state a row
/// keeps for placement while it is still sinking: a freshly ticked task stays where it is, struck
/// through, until its entry is removed (0.8 s later), then it sorts below the open ones.
public struct TaskList: Equatable {
    public struct Section: Identifiable, Equatable {
        public var group: TaskGroup
        public var tasks: [CalTask]
        public var id: TaskGroup { group }
    }

    public var sections: [Section]
    /// Tasks counted in the headline (due today, plus overdue ones ticked off today), done ones.
    public var todayDone: [CalTask]
    /// Same set, still open.
    public var todayToGo: [CalTask]

    public var isEmpty: Bool { sections.isEmpty }

    /// - Parameters:
    ///   - filter: category id, nil = All.
    ///   - settling: id → done value to use for grouping and ordering (overrides `isDone`).
    public static func make(
        tasks: [CalTask],
        today: Date,
        calendar: Calendar,
        filter: CalCategory.ID?,
        settling: [UUID: Bool] = [:]
    ) -> TaskList {
        let today = calendar.startOfDay(for: today)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!

        // Calendar math is the slow part with thousands of tasks; most share a handful of days.
        var dayCache: [Date: Date] = [:]
        func startOfDay(_ d: Date) -> Date {
            if let known = dayCache[d] { return known }
            let value = calendar.startOfDay(for: d)
            dayCache[d] = value
            return value
        }

        /// A task with its sort and grouping inputs worked out once.
        struct Entry {
            var task: CalTask
            var done: Bool
            var day: Date?
            var minutes: Int?
        }

        var buckets: [TaskGroup: [Entry]] = [:]
        var counted: [CalTask] = []
        for t in tasks where filter == nil || t.categoryID == filter {
            let day = t.dueDay.map(startOfDay)
            let done = settling[t.id] ?? t.isDone
            let group: TaskGroup?
            if let day {
                if day < today {
                    // Overdue tasks ticked off today stay in Overdue, struck through, until the day
                    // ends (as on Today), and count towards today's progress. Older done ones are gone.
                    let doneToday = t.isOverdueDoneToday(today: today, calendar: calendar)  // CalCore, shared with Today
                    group = !done || doneToday || settling[t.id] != nil ? .overdue : nil
                    if doneToday { counted.append(t) }
                } else if day == today {
                    group = .today
                    counted.append(t)
                } else {
                    group = day == tomorrow ? .tomorrow : .later
                }
            } else {
                group = .someday
            }
            if let group { buckets[group, default: []].append(Entry(task: t, done: done, day: t.dueDay, minutes: t.dueMinutes)) }
        }

        // CalSort.tasksForDisplay, with the settling done-state instead of `isDone`.
        func before(_ a: Entry, _ b: Entry) -> Bool {
            if a.done != b.done { return !a.done }
            switch (a.day, b.day) {
            case let (x?, y?) where x != y: return x < y
            case (nil, _?): return false
            case (_?, nil): return true
            default: break
            }
            switch (a.minutes, b.minutes) {
            case let (x?, y?) where x != y: return x < y
            case (nil, _?): return false
            case (_?, nil): return true
            default: return CalSort.tasksInDay(a.task, b.task)
            }
        }

        let sections = TaskGroup.allCases.compactMap { g -> Section? in
            guard let rows = buckets[g], !rows.isEmpty else { return nil }
            return Section(group: g, tasks: rows.sorted(by: before).map(\.task))
        }
        counted.sort(by: CalSort.tasksByDue)

        return TaskList(
            sections: sections,
            todayDone: counted.filter(\.isDone),
            todayToGo: counted.filter { !$0.isDone }
        )
    }
}

/// The headline's words for a given progress.
public struct TasksHeadlineCopy: Equatable {
    public var greeting: String
    /// "2 done," — nil when nothing is due today.
    public var doneText: String?
    /// "3 to go." / "none to go." — or "Nothing due today." when the day is empty.
    public var toGoText: String

    public init(done: Int, toGo: Int, firstName: String?, locale: Locale = TasksCopy.appLanguage) {
        let l = TasksCopy.strings(locale)
        let name = firstName.flatMap { $0.isEmpty ? nil : $0 }
        switch (done, toGo, name) {
        case (1..., 0, let name?): greeting = l("All done, %@!", name)
        case (1..., 0, nil): greeting = l("All done!")
        case (1..., _, let name?): greeting = l("Nice start, %@.", name)
        case (1..., _, nil): greeting = l("Nice start.")
        case (_, _, let name?): greeting = l("Fresh start, %@.", name)
        case (_, _, nil): greeting = l("Fresh start.")
        }
        if done == 0 && toGo == 0 {
            doneText = nil
            toGoText = l("Nothing due today.")
        } else {
            doneText = l("%lld done,", done)
            toGoText = toGo == 0
                ? l("none to go.")
                : l("%lld to go.", toGo)
        }
    }

    public var spoken: String { [greeting, doneText, toGoText].compactMap { $0 }.joined(separator: " ") }
}
