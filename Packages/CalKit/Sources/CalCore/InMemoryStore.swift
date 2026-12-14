import Foundation
import Observation

/// `CalendarStore` kept in memory. Used by previews, tests and the app until CalData lands.
/// Recurrence is stored as metadata only (sample events are concrete per day).
@MainActor
@Observable
public final class InMemoryStore: CalendarStore {
    public private(set) var categories: [CalCategory]
    public private(set) var events: [CalEvent]
    public private(set) var tasks: [CalTask]

    @ObservationIgnored public let calendar: Calendar
    /// "Now" for `doneAt`, so a pinned clock (screenshots) ticks tasks off on its own day.
    @ObservationIgnored private let now: @Sendable () -> Date

    /// - Parameters:
    ///   - clock: supplies the calendar for day matching and, with `sample`, the anchor day.
    ///   - sample: seed with the prototype's events and tasks around `clock.today`.
    ///   - localizedSample: translate the sample titles into `clock.locale`.
    // Inits are nonisolated so a default instance can back the environment value. They assign
    // the @Observable backing storage (`_x`) because the macro's init accessors are main-actor.
    public nonisolated init(clock: Clock = .preview, sample: Bool = true, localizedSample: Bool = false) {
        let calendar = clock.calendar
        self.calendar = calendar
        self.now = clock.now
        self._categories = CalCategory.defaults
        if sample {
            let anchor = clock.now()
            let locale = localizedSample ? clock.locale : nil
            self._events = SampleData.events(anchor: anchor, calendar: calendar, locale: locale)
            self._tasks = SampleData.tasks(anchor: anchor, calendar: calendar, locale: locale)
        } else {
            self._events = []
            self._tasks = []
        }
    }

    public nonisolated init(categories: [CalCategory], events: [CalEvent], tasks: [CalTask], calendar: Calendar, now: @escaping @Sendable () -> Date = { Date() }) {
        self.calendar = calendar
        self.now = now
        self._categories = categories
        self._events = events
        self._tasks = tasks
    }

    /// Default environment value (sample data around the preview day).
    public nonisolated static let placeholder = InMemoryStore()

    /// Fresh store with the prototype data around Fri 23 Jan 2026.
    public static func preview() -> InMemoryStore { InMemoryStore(clock: .preview) }

    // MARK: Reads

    public func events(in interval: DateInterval) -> [CalEvent] {
        events.filter { $0.start < interval.end && $0.end > interval.start }.sorted(by: CalSort.events)
    }

    public func events(on day: Date) -> [CalEvent] {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        return events(in: DateInterval(start: start, end: end))
    }

    public func tasks(on day: Date) -> [CalTask] {
        tasks.filter { t in t.dueDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false }
            .sorted(by: CalSort.tasksInDay)
    }

    public func overdueTasks(today: Date) -> [CalTask] {
        let start = calendar.startOfDay(for: today)
        return tasks.filter { t in !t.isDone && (t.dueDay.map { $0 < start } ?? false) }
            .sorted(by: CalSort.tasksByDue)
    }

    public var somedayTasks: [CalTask] {
        tasks.filter { $0.dueDay == nil }.sorted(by: CalSort.tasksInDay)
    }

    public func event(id: UUID) -> CalEvent? { events.first { $0.id == id } }
    public func task(id: UUID) -> CalTask? { tasks.first { $0.id == id } }

    // MARK: Writes

    @discardableResult
    public func save(_ event: CalEvent) -> CalEvent? {
        if let i = events.firstIndex(where: { $0.id == event.id }) {
            let old = events[i]
            events[i] = event
            return old
        }
        events.append(event)
        return nil
    }

    @discardableResult
    public func save(_ task: CalTask) -> CalTask? {
        var task = task
        if let day = task.dueDay { task.dueDay = calendar.startOfDay(for: day) }
        if let i = tasks.firstIndex(where: { $0.id == task.id }) {
            let old = tasks[i]
            tasks[i] = task
            return old
        }
        if task.order == 0 { task.order = (tasks.map(\.order).max() ?? 0) + 1 }
        tasks.append(task)
        return nil
    }

    @discardableResult
    public func delete(_ event: CalEvent) -> CalEvent? {
        guard let i = events.firstIndex(where: { $0.id == event.id }) else { return nil }
        return events.remove(at: i)
    }

    @discardableResult
    public func delete(_ task: CalTask) -> CalTask? {
        guard let i = tasks.firstIndex(where: { $0.id == task.id }) else { return nil }
        return tasks.remove(at: i)
    }

    @discardableResult
    public func toggleDone(_ task: CalTask) -> CalTask {
        guard let i = tasks.firstIndex(where: { $0.id == task.id }) else { return task }
        let old = tasks[i]
        tasks[i].isDone.toggle()
        tasks[i].doneAt = tasks[i].isDone ? now() : nil
        return old
    }

    @discardableResult
    public func save(_ category: CalCategory) -> CalCategory? {
        if let i = categories.firstIndex(where: { $0.id == category.id }) {
            let old = categories[i]
            categories[i] = category
            categories.sort { $0.order < $1.order }
            return old
        }
        categories.append(category)
        categories.sort { $0.order < $1.order }
        return nil
    }

    public func itemCount(inCategory id: CalCategory.ID) -> Int {
        tasks.filter { $0.categoryID == id }.count + events.filter { $0.categoryID == id }.count
    }

    @discardableResult
    public func deleteCategory(_ category: CalCategory, moveItemsTo target: CalCategory.ID) -> CategoryDeletion? {
        guard target != category.id, categories.contains(where: { $0.id == target }),
              let i = categories.firstIndex(where: { $0.id == category.id }), categories.count > 1 else { return nil }
        let movedTasks = tasks.filter { $0.categoryID == category.id }
        let movedEvents = events.filter { $0.categoryID == category.id }
        for j in tasks.indices where tasks[j].categoryID == category.id { tasks[j].categoryID = target }
        for j in events.indices where events[j].categoryID == category.id { events[j].categoryID = target }
        let removed = categories.remove(at: i)
        return CategoryDeletion(category: removed, tasks: movedTasks, events: movedEvents)
    }

    /// Deleting a category moves its items to the first remaining category.
    @discardableResult
    public func delete(_ category: CalCategory) -> CalCategory? {
        guard categories.count > 1, let i = categories.firstIndex(where: { $0.id == category.id }) else { return nil }
        let removed = categories.remove(at: i)
        let fallback = categories[0].id
        for j in events.indices where events[j].categoryID == removed.id { events[j].categoryID = fallback }
        for j in tasks.indices where tasks[j].categoryID == removed.id { tasks[j].categoryID = fallback }
        return removed
    }
}
