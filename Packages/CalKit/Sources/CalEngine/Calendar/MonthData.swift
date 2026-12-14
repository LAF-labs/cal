import Foundation
import CalCore

/// Everything the month grid and the selected day need, from two store reads per body pass:
/// one `events(in:)` over the whole grid (5–6 weeks) and one pass over `tasks`, bucketed per day.
///
/// Before this, every day cell asked the store for its own events and tasks (and the rotor asked
/// again), ~95 queries per update; each one filters and sorts every event on `InMemoryStore` and
/// re-expands every series on `LiveStore`.
///
/// Buckets use the store's own overlap rule (`start < dayEnd && end > dayStart`) and each day's
/// own boundaries from the calendar, so multi-day events land on every day they touch and DST days
/// (23/25 h) and zones whose midnight is skipped bucket the same as `events(on:)`. Order is kept from
/// `events(in:)` (already `CalSort.events`), so a day's slice is sorted exactly like `events(on:)`.
public struct MonthData {
    public struct Cell: Equatable {
        public var day: Date
        public var isInMonth: Bool
    }

    public let month: Date
    public let cells: [Cell]
    /// Start of each cell's day plus the end of the last one (cells.count + 1 boundaries).
    private let bounds: [Date]
    private let events: [[CalEvent]]
    private let tasks: [[CalTask]]

    public init(month: Date, clock: Clock, store: any CalendarStore) {
        let month = clock.startOfMonth(month)
        let grid = clock.monthGrid(month)
        self.month = month
        self.cells = grid.map { Cell(day: $0.day, isInMonth: $0.isInMonth) }
        var bounds = grid.map(\.day)
        bounds.append(clock.day(grid.last?.day ?? month, plus: 1))
        self.bounds = bounds
        self.events = DayBuckets.events(bounds: bounds, store: store)

        var tasks = Array(repeating: [CalTask](), count: grid.count)
        for task in store.tasks {
            guard let due = task.dueDay, let i = DayBuckets.index(of: due, in: bounds) else { continue }
            tasks[i].append(task)
        }
        for i in tasks.indices where tasks[i].count > 1 { tasks[i].sort(by: CalSort.tasksInDay) }
        self.tasks = tasks
    }

    /// Cell index of the day containing `date`, nil outside the grid.
    public func index(of date: Date) -> Int? { DayBuckets.index(of: date, in: bounds) }

    /// Binary search over the day boundaries.
    public static func index(of date: Date, in bounds: [Date]) -> Int? { DayBuckets.index(of: date, in: bounds) }

    public func events(at i: Int) -> [CalEvent] { events[i] }
    public func tasks(at i: Int) -> [CalTask] { tasks[i] }

    /// The selected day's agenda, when that day is on the grid.
    public func agenda(for day: Date) -> DayAgenda? {
        guard let i = index(of: day) else { return nil }
        return DayAgenda(day: bounds[i], events: events[i], tasks: tasks[i])
    }

    /// In-month days with an event or a task (the VoiceOver rotor).
    public var busyDays: [Date] {
        cells.indices.filter { cells[$0].isInMonth && (!events[$0].isEmpty || !tasks[$0].isEmpty) }.map { cells[$0].day }
    }

    /// The grid's day cells as plain values (the view adds geometry and beads).
    public func dayCells(selection: Date, clock: Clock) -> [CalendarDayCell] {
        let today = clock.today
        let selectedIndex = index(of: selection).flatMap { cells[$0].isInMonth ? $0 : nil }
        let labels = DayLabels.shared.labels(for: self, clock: clock)
        let f = clock.format
        let copy = CalendarCopy(locale: clock.locale)
        let todayIndex = index(of: today)
        return cells.indices.map { i in
            let cell = cells[i]
            return CalendarDayCell(
                day: cell.day,
                number: labels.numbers[i],
                isInMonth: cell.isInMonth,
                isToday: i == todayIndex,
                isPast: todayIndex.map { i < $0 } ?? (cell.day < today),
                isSelected: i == selectedIndex,
                events: cell.isInMonth ? events[i] : [],
                spokenLabel: i == todayIndex
                    ? f.relativeDayName(cell.day, today: cell.day) + ", " + labels.spoken[i] : labels.spoken[i],
                spokenValue: cell.isInMonth ? Self.spokenValue(events: events[i], tasks: tasks[i], format: f, copy: copy) : "")
        }
    }

    /// "3 events, 5 tasks" (open tasks) or "Nothing planned".
    public static func spokenValue(events: [CalEvent], tasks: [CalTask], format f: CalFormatter, copy: CalendarCopy) -> String {
        var parts: [String] = []
        if !events.isEmpty { parts.append(f.count(events.count, .event)) }
        let open = tasks.reduce(0) { $0 + ($1.isDone ? 0 : 1) }
        if open > 0 { parts.append(f.count(open, .task)) }
        return parts.isEmpty ? copy.nothingPlanned : parts.joined(separator: ", ")
    }
}

/// One day of the month grid.
public struct CalendarDayCell: Equatable {
    public var day: Date
    public var number: String
    /// Padding days (other months) are inert and hidden from VoiceOver.
    public var isInMonth: Bool
    public var isToday: Bool
    public var isPast: Bool
    public var isSelected: Bool
    /// The day's events in order (in-month days only); the view fits mini beads under the number.
    public var events: [CalEvent]
    public var spokenLabel: String
    public var spokenValue: String
}

/// Day numbers and spoken dates of a month grid, formatted once per (grid, calendar, locale) and
/// reused while the month stays on screen (they don't depend on the data, only on the dates).
public final class DayLabels {
    public static let shared = DayLabels()

    public struct Labels {
        public var numbers: [String]
        public var spoken: [String]
    }

    private struct Key: Hashable {
        var first: Date
        var count: Int
        var calendar: Calendar
        var locale: Locale
    }

    private var cache: [Key: (numbers: [String], spoken: [String])] = [:]

    public func labels(for data: MonthData, clock: Clock) -> Labels {
        let key = Key(first: data.cells.first?.day ?? data.month, count: data.cells.count,
                      calendar: clock.calendar, locale: clock.locale)
        let entry: (numbers: [String], spoken: [String])
        if let hit = cache[key] {
            entry = hit
        } else {
            let cal = clock.calendar
            entry = (data.cells.map { String(cal.component(.day, from: $0.day)) },
                     data.cells.map { clock.spokenDate($0.day) })
            if cache.count > 24 { cache.removeAll() }
            cache[key] = entry
        }
        return Labels(numbers: entry.numbers, spoken: entry.spoken)
    }
}
