import Foundation
import Observation
import SwiftUI

/// The app's data source. Implemented by `InMemoryStore` (previews, tests, early app) and by
/// CalData's SwiftData/CloudKit + EventKit store. Main-actor; observe it from views directly.
///
/// Ordering guarantees every implementation keeps:
/// - events: all-day first, then by start, then by end, then title, then id.
/// - tasks(on:): by `order`, then title. `overdueTasks` / `somedayTasks`: by due day, then `order`.
///
/// Mutations return the previous value so callers can offer Undo:
/// `save` → previous version (nil if it was new: undo = delete); `delete` → the deleted item
/// (undo = save it again); `toggleDone` → the task before toggling (undo = save it).
@MainActor
public protocol CalendarStore: AnyObject, Observable {
    var categories: [CalCategory] { get }
    /// Every task, any day, done or not.
    var tasks: [CalTask] { get }

    /// Occurrences that overlap `interval` (recurring series expanded by the implementation;
    /// an occurrence carries its series id and its own start/end).
    func events(in interval: DateInterval) -> [CalEvent]
    /// Occurrences that overlap the given day.
    func events(on day: Date) -> [CalEvent]
    func tasks(on day: Date) -> [CalTask]
    /// Not done, due before `today`.
    func overdueTasks(today: Date) -> [CalTask]
    /// No due day.
    var somedayTasks: [CalTask] { get }

    func event(id: UUID) -> CalEvent?
    /// One occurrence of an event (a recurring series' or an external event's) as `events(in:)`
    /// returns it, with that occurrence's own start/end. Use it to open
    /// `EditorRequest.edit(_, occurrenceStart:)`; `event(id:)` gives the series' first occurrence.
    /// Default: looks the day up, then ±7 days, matching the same day.
    func occurrence(id: UUID, start: Date) -> CalEvent?
    func task(id: UUID) -> CalTask?

    @discardableResult func save(_ event: CalEvent) -> CalEvent?
    @discardableResult func save(_ task: CalTask) -> CalTask?
    @discardableResult func delete(_ event: CalEvent) -> CalEvent?
    @discardableResult func delete(_ task: CalTask) -> CalTask?
    /// Flips `isDone` (and `doneAt`); returns the task as it was before.
    @discardableResult func toggleDone(_ task: CalTask) -> CalTask

    @discardableResult func save(_ category: CalCategory) -> CalCategory?
    @discardableResult func delete(_ category: CalCategory) -> CalCategory?

    /// Saves one occurrence of a recurring event with a scope. `occurrenceStart` is the tapped
    /// occurrence's original start (`EditorRequest.edit(_, occurrenceStart:)`). Returns the previous
    /// series value. Default: `save(event)` (whole series).
    @discardableResult func save(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent?
    /// Deletes occurrences of a recurring event by scope. Default: `delete(event)` (whole series).
    @discardableResult func delete(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent?
    /// Moves every overdue, not-done task to `today` ("Move all to today").
    /// Returns the tasks as they were (undo = save each). Default: saves them one by one.
    @discardableResult func moveOverdue(to today: Date) -> [CalTask]
    /// Undoes the last scoped recurring edit/delete exactly (removes split-off copies, restores
    /// excluded days). Call it from the Undo of a scoped edit; fall back to `save(previous)` when it
    /// returns false. Default: false (stores without series splitting).
    @discardableResult func undoLastSeriesEdit() -> Bool

    /// Items in a category: tasks, app events (a series counts once) and external events whose
    /// category was set in Cal. Default: tasks + events found within ±2 years.
    func itemCount(inCategory id: CalCategory.ID) -> Int
    /// Moves every item of `category` to `target`, then deletes `category`. Returns the previous
    /// values for Undo, or nil if nothing was deleted (unknown category, target missing or equal,
    /// or it is the last category). Default: re-saves tasks and events (±2 years), then `delete(category)`.
    @discardableResult func deleteCategory(_ category: CalCategory, moveItemsTo target: CalCategory.ID) -> CategoryDeletion?
}

extension CalendarStore {
    public func occurrence(id: UUID, start: Date) -> CalEvent? {
        let week: TimeInterval = 7 * 86_400
        let near = events(in: DateInterval(start: start.addingTimeInterval(-week), end: start.addingTimeInterval(week)))
            .filter { $0.id == id }
        return near.first { $0.start == start }
            ?? near.first { Calendar.current.isDate($0.start, inSameDayAs: start) }
    }

    @discardableResult
    public func save(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent? {
        save(event)
    }

    @discardableResult
    public func delete(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent? {
        delete(event)
    }

    @discardableResult
    public func undoLastSeriesEdit() -> Bool { false }

    @discardableResult
    public func moveOverdue(to today: Date) -> [CalTask] {
        let late = overdueTasks(today: today)
        for var task in late {
            task.dueDay = today
            save(task)
        }
        return late
    }
}

extension CalendarStore {
    /// Window the default category helpers search for events (stores can't list series otherwise).
    private var categoryScanWindow: DateInterval {
        DateInterval(start: Date().addingTimeInterval(-2 * 366 * 86_400), duration: 4 * 366 * 86_400)
    }

    /// Distinct stored events (series masters when the store has them) in the scan window.
    private func events(inCategory id: CalCategory.ID) -> [CalEvent] {
        var seen = Set<UUID>()
        var out: [CalEvent] = []
        for e in events(in: categoryScanWindow) where e.categoryID == id && seen.insert(e.id).inserted {
            out.append(event(id: e.id) ?? e)
        }
        return out
    }

    public func itemCount(inCategory id: CalCategory.ID) -> Int {
        tasks.filter { $0.categoryID == id }.count + events(inCategory: id).count
    }

    @discardableResult
    public func deleteCategory(_ category: CalCategory, moveItemsTo target: CalCategory.ID) -> CategoryDeletion? {
        guard target != category.id, self.category(id: target) != nil,
              self.category(id: category.id) != nil, categories.count > 1 else { return nil }
        let movedTasks = tasks.filter { $0.categoryID == category.id }
        let movedEvents = events(inCategory: category.id)
        for var t in movedTasks { t.categoryID = target; save(t) }
        for var e in movedEvents where !e.isReadOnly { e.categoryID = target; save(e) }
        guard let removed = delete(category) else { return nil }
        return CategoryDeletion(category: removed, tasks: movedTasks, events: movedEvents)
    }
}

extension CalendarStore {
    public func category(id: CalCategory.ID) -> CalCategory? {
        categories.first { $0.id == id }
    }

    /// Category of an item, falling back to the first category.
    public func category(for id: CalCategory.ID) -> CalCategory {
        category(id: id) ?? categories.first ?? .personal
    }

    public func eventsOrTasksExist(on day: Date) -> Bool {
        !events(on: day).isEmpty || !tasks(on: day).isEmpty
    }
}

/// Sort helpers shared by implementations.
public enum CalSort {
    public static func events(_ a: CalEvent, _ b: CalEvent) -> Bool {
        if a.isAllDay != b.isAllDay { return a.isAllDay }
        if a.start != b.start { return a.start < b.start }
        if a.end != b.end { return a.end < b.end }
        if a.title != b.title { return a.title < b.title }
        // Last, the id: a total order, so two reads (or two devices) list exact ties the same way.
        return a.id.uuidString < b.id.uuidString
    }

    public static func tasksInDay(_ a: CalTask, _ b: CalTask) -> Bool {
        if a.order != b.order { return a.order < b.order }
        return a.title < b.title
    }

    /// How task lists show tasks (prototype `renderList`): open before done, then due day
    /// (Someday last), then due time (untimed last), then manual order, then title.
    public static func tasksForDisplay(_ a: CalTask, _ b: CalTask) -> Bool {
        if a.isDone != b.isDone { return !a.isDone }
        switch (a.dueDay, b.dueDay) {
        case let (x?, y?) where x != y: return x < y
        case (nil, _?): return false
        case (_?, nil): return true
        default: break
        }
        switch (a.dueMinutes, b.dueMinutes) {
        case let (x?, y?) where x != y: return x < y
        case (nil, _?): return false
        case (_?, nil): return true
        default: return tasksInDay(a, b)
        }
    }

    public static func tasksByDue(_ a: CalTask, _ b: CalTask) -> Bool {
        switch (a.dueDay, b.dueDay) {
        case let (x?, y?) where x != y: return x < y
        case (nil, _?): return false
        case (_?, nil): return true
        default: return tasksInDay(a, b)
        }
    }
}

extension CalTask {
    /// Due before `today` and still open: an overdue row.
    public func isOverdue(today: Date, calendar: Calendar) -> Bool {
        guard !isDone, let dueDay else { return false }
        return dueDay < calendar.startOfDay(for: today)
    }

    /// Due before `today` and ticked off today. Lists keep these rows (struck through) in the
    /// overdue section until the day ends, so ticking one doesn't make it vanish (and it can be
    /// unticked where it was). Headline counts already include them.
    public func isOverdueDoneToday(today: Date, calendar: Calendar) -> Bool {
        guard isDone, let dueDay, let doneAt else { return false }
        return dueDay < calendar.startOfDay(for: today) && calendar.isDate(doneAt, inSameDayAs: today)
    }
}

extension CalendarStore {
    /// The overdue section for `today`: open overdue tasks, plus (with `keepingDoneToday`) the
    /// ones ticked off today, sorted as `overdueTasks(today:)`.
    public func overdueTasks(today: Date, keepingDoneToday: Bool, calendar: Calendar) -> [CalTask] {
        guard keepingDoneToday else { return overdueTasks(today: today) }
        return tasks.filter { $0.isOverdue(today: today, calendar: calendar) || $0.isOverdueDoneToday(today: today, calendar: calendar) }
            .sorted(by: CalSort.tasksByDue)
    }
}

extension EnvironmentValues {
    /// The store every feature reads and writes. The app injects the real one.
    @Entry public var calendarStore: any CalendarStore = InMemoryStore.placeholder
}
