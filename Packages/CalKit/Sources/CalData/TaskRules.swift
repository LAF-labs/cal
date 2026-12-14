import Foundation
import CalCore

/// Task rules shared by the store and its tests.
public enum TaskRules {
    /// Unfinished dated tasks due before `today`.
    public static func overdue(_ tasks: [CalTask], today: Date, calendar: Calendar) -> [CalTask] {
        let start = calendar.startOfDay(for: today)
        return tasks.filter { !$0.isDone && ($0.dueDay.map { $0 < start } ?? false) }.sorted(by: CalSort.tasksByDue)
    }

    /// Overdue tasks moved to `today`, keeping their time, placed after today's tasks in their
    /// previous order. Returns the moved tasks (new values).
    public static func rollOver(_ tasks: [CalTask], today: Date, calendar: Calendar) -> [CalTask] {
        let day = calendar.startOfDay(for: today)
        let late = overdue(tasks, today: day, calendar: calendar)
        var next = (tasks.filter { $0.dueDay.map { calendar.isDate($0, inSameDayAs: day) } ?? false }.map(\.order).max() ?? 0) + 1
        return late.map { t in
            var moved = t
            moved.dueDay = day
            moved.order = next
            next += 1
            return moved
        }
    }
}
