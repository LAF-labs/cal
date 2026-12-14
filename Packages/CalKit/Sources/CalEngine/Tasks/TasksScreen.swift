import Foundation
import CalCore

// MARK: - Copy

/// The Tasks tab's words (table `Tasks` in CalEngine's bundle), for views that redraw the screen.
/// They follow the app's language (the localization the system picked for the bundle), as the
/// tab always has; `strings(_:)` gives the table in another locale (tests, previews).
public enum TasksCopy {
    static let l = strings(appLanguage)

    /// The language the system resolved for this bundle (the device's, if Cal ships it).
    public static let appLanguage = Locale(identifier: Bundle.module.preferredLocalizations.first ?? "en")

    public static func strings(_ locale: Locale) -> Localizer { Localizer(locale: locale, bundle: .module, table: "Tasks") }

    public static var all: String { TasksCopy.l("All") }
    public static var taskCategories: String { TasksCopy.l("Task categories") }
    public static var close: String { TasksCopy.l("Close") }
    public static var someday: String { TasksCopy.l("Someday") }
    public static var tomorrow: String { TasksCopy.l("Tomorrow") }
    public static var moveToThisDay: String { TasksCopy.l("Move to this day") }
    public static var dueDay: String { TasksCopy.l("Due day") }
    public static var edit: String { TasksCopy.l("Edit") }
    public static var done: String { TasksCopy.l("Done") }
    public static var notDone: String { TasksCopy.l("Not done") }
    public static var delete: String { TasksCopy.l("Delete") }
    public static var markDone: String { TasksCopy.l("Mark done") }
    public static var markNotDone: String { TasksCopy.l("Mark not done") }
    public static var moveToTomorrow: String { TasksCopy.l("Move to tomorrow") }
    public static var pickADate: String { TasksCopy.l("Pick a date…") }
    public static var duplicate: String { TasksCopy.l("Duplicate") }

    /// The "Pick a date…" sheet's title: “Move “Call Grandma” to…”.
    public static func moveTitle(_ title: String) -> String {
        l("Move “%@” to…", title)
    }

    /// "Done" / "Not done" on the leading swipe action.
    public static func swipeDone(isDone: Bool) -> String { isDone ? notDone : done }
    /// "Mark done" / "Mark not done" (menu, actions rotor).
    public static func markLabel(isDone: Bool) -> String { isDone ? markNotDone : markDone }
}

// MARK: - Screen

/// Everything the Tasks tab draws for one set of inputs (`TasksScreenModel.screen`).
public struct TasksScreen {
    public var list: TaskList
    /// "Nice start, Noor." / "2 done," / "3 to go." — with `list.todayDone` / `todayToGo` as beads.
    public var headline: TasksHeadlineCopy
    public var sections: [Section]
    /// Shown instead of the sections when nothing matches.
    public var empty: EmptyState?

    /// One card: a header ("Today" · "Fri 23") and its rows.
    public struct Section: Identifiable {
        public var group: TaskGroup
        public var title: String
        /// Right of the title: the short day for Today / Tomorrow, else the count.
        public var detail: String
        /// The title is drawn in the late colour (Overdue).
        public var isLate: Bool { group == .overdue }
        public var rows: [Row]
        public var id: TaskGroup { group }
    }

    /// One task row's words and state. Swipe geometry and the drag stay in the view.
    public struct Row: Identifiable, Equatable {
        public var task: CalTask
        public var categoryName: String
        /// "10:00", "Yesterday 18:00", "Tue" …; empty = nothing.
        public var dueLabel: String
        /// The due label is late (coral).
        public var isLate: Bool
        /// Offer "Tomorrow" (hidden when the task is already due tomorrow).
        public var canMoveToTomorrow: Bool
        /// Which side this row's swipe actions are open on.
        public var openEdge: TasksScreenModel.OpenSwipe.Edge?
        /// Another row is open: a tap or long press here only closes it.
        public var otherRowOpen: Bool
        public var id: UUID { task.id }

        /// "Mark done: Call Grandma" — the ring button.
        public var ringLabel: String {
            task.isDone
                ? TasksCopy.l("Mark not done: %@", task.title)
                : TasksCopy.l("Mark done: %@", task.title)
        }

        /// "Call Grandma, 10:00, Family, Done" — the row body.
        public var bodyLabel: String {
            var parts = [task.title]
            if !dueLabel.isEmpty { parts.append(dueLabel) }
            parts.append(categoryName)
            if task.isDone { parts.append(TasksCopy.done) }
            return parts.joined(separator: ", ")
        }
    }

    public struct EmptyState: Equatable {
        public var title: String
        public var detail: String
    }
}

/// Inputs and outputs of the last `TasksScreenModel.screen` build (see `memo`).
struct TasksScreenMemo {
    var tasks: [CalTask]
    var today: Date
    var filter: CalCategory.ID?
    var settling: [UUID: Bool]
    var categories: [CalCategory]
    var locale: Locale
    var calendar: Calendar
    var hour24: Bool
    var list: TaskList
    /// Per section: the rows without the swipe state (filled in per build).
    var sections: [TasksScreen.Section]
}

extension TasksScreenModel {
    /// The screen for the current filter, settling rows and open swipe.
    ///
    /// Runs on every body pass of the tab. The grouped list and the row words are rebuilt only
    /// when the tasks, the day, the filter, the settling rows, the categories or the locale
    /// change; a swipe only re-marks the open row (EL-6). Labels are worked out once per due
    /// day and time, category names once per category.
    public func screen(store: any CalendarStore, clock: Clock, firstName: String?) -> TasksScreen {
        let today = clock.today
        let tasks = store.tasks
        let categories = store.categories
        let built: TasksScreenMemo
        if let m = memo, m.today == today, m.filter == filter, m.settling == settling, m.locale == clock.locale,
           m.calendar == clock.calendar, m.hour24 == clock.hour24, m.categories == categories, m.tasks == tasks {
            built = m
        } else {
            built = build(tasks: tasks, categories: categories, store: store, clock: clock, today: today)
            memo = built
        }
        let open = openSwipe
        var sections = built.sections
        if let open {
            for s in sections.indices {
                for r in sections[s].rows.indices {
                    let id = sections[s].rows[r].task.id
                    sections[s].rows[r].openEdge = id == open.id ? open.edge : nil
                    sections[s].rows[r].otherRowOpen = id != open.id
                }
            }
        }
        let list = built.list
        let headline = TasksHeadlineCopy(done: list.todayDone.count, toGo: list.todayToGo.count, firstName: firstName)
        let empty = list.isEmpty ? Self.emptyState(filter: filter, store: store, clock: clock) : nil
        return TasksScreen(list: list, headline: headline, sections: sections, empty: empty)
    }

    private func build(tasks: [CalTask], categories: [CalCategory], store: any CalendarStore,
                       clock: Clock, today: Date) -> TasksScreenMemo {
        let list = TaskList.make(tasks: tasks, today: today, calendar: clock.calendar, filter: filter, settling: settling)
        let format = clock.format
        let tomorrow = clock.day(today, plus: 1)
        var names: [CalCategory.ID: String] = [:]
        struct DueKey: Hashable { var day: Date; var minutes: Int? }
        var labels: [DueKey: (text: String, isPast: Bool)] = [:]
        let sections = list.sections.map { section in
            TasksScreen.Section(
                group: section.group,
                title: section.group.title,
                detail: Self.sectionDetail(section, clock: clock),
                rows: section.tasks.map { task in
                    let name: String
                    if let known = names[task.categoryID] { name = known } else {
                        name = store.category(for: task.categoryID).localizedName(locale: clock.locale)
                        names[task.categoryID] = name
                    }
                    var label = ""
                    var late = false
                    var isTomorrow = false
                    if let day = task.dueDay {
                        let key = DueKey(day: day, minutes: task.dueMinutes)
                        let due: (text: String, isPast: Bool)
                        if let known = labels[key] { due = known } else {
                            due = Self.dueText(day: day, minutes: task.dueMinutes, today: today, clock: clock, format: format)
                            labels[key] = due
                        }
                        label = due.text
                        late = due.isPast && !task.isDone
                        isTomorrow = clock.isSameDay(day, tomorrow)
                    }
                    return TasksScreen.Row(
                        task: task, categoryName: name, dueLabel: label, isLate: late,
                        canMoveToTomorrow: !isTomorrow, openEdge: nil, otherRowOpen: false)
                }
            )
        }
        return TasksScreenMemo(tasks: tasks, today: today, filter: filter, settling: settling, categories: categories,
                               locale: clock.locale, calendar: clock.calendar, hour24: clock.hour24,
                               list: list, sections: sections)
    }

    public static func sectionDetail(_ section: TaskList.Section, clock: Clock) -> String {
        switch section.group {
        case .today: shortDay(clock.today, clock: clock)
        case .tomorrow: shortDay(clock.day(clock.today, plus: 1), clock: clock)
        default: section.tasks.count.formatted(.number.locale(clock.locale))
        }
    }

    /// "Fri 23" · "23일 (금)".
    public static func shortDay(_ day: Date, clock: Clock) -> String {
        day.formatted(Date.FormatStyle(locale: clock.locale, calendar: clock.calendar, timeZone: clock.calendar.timeZone)
            .weekday(.abbreviated).day())
    }

    /// Right-hand label of a row and whether it is late (coral).
    public static func dueLabel(_ task: CalTask, clock: Clock) -> (text: String, isLate: Bool) {
        guard let day = task.dueDay else { return ("", false) }
        let due = dueText(day: day, minutes: task.dueMinutes, today: clock.today, clock: clock, format: clock.format)
        return (due.text, due.isPast && !task.isDone)
    }

    /// "Yesterday 18:00", "Tue", "Mar 3 9:00" …, and whether the day is past.
    static func dueText(day: Date, minutes: Int?, today: Date, clock: Clock, format: CalFormatter) -> (text: String, isPast: Bool) {
        let time = minutes.map { format.time(minutes: $0) }
        let offset = clock.daysBetween(today, day)
        let dayPart: String?
        switch offset {
        case ..<0: dayPart = format.lateLabel(day, today: today)
        case 0, 1: dayPart = nil
        case 2...6: dayPart = format.weekdayShort(day)
        default: dayPart = format.dayMonth(day)
        }
        return ([dayPart, time].compactMap { $0 }.joined(separator: " "), offset < 0)
    }

    public static func emptyState(filter: CalCategory.ID?, store: any CalendarStore, clock: Clock) -> TasksScreen.EmptyState {
        if let id = filter, let category = store.category(id: id) {
            let name = category.localizedName(locale: clock.locale)
            return .init(title: TasksCopy.l("No %@ tasks.", name),
                         detail: TasksCopy.l("Tasks you add to %@ show up here.", name))
        }
        return .init(title: TasksCopy.l("Nothing on your list."),
                     detail: TasksCopy.l("Tap + to add a task."))
    }

    // MARK: Screen intents

    /// A filter chip was picked: closes any open row and regroups with the reorder motion.
    public func setFilter(_ value: CalCategory.ID?, effects: EngineEffects) {
        effects.animate(.reorder) {
            openSwipe = nil
            filter = value
        }
        effects.haptic(.tap)
    }

    /// A category was deleted: drop a filter that points at it.
    public func categoriesChanged(_ ids: [CalCategory.ID]) {
        if let filter, !ids.contains(filter) { self.filter = nil }
    }

    /// Row body tapped (or Edit in the menu): closes the swipe; open this in the editor.
    public func edit(_ task: CalTask) -> EditorRequest {
        openSwipe = nil
        return .edit(task.itemID)
    }

    /// "Pick a date…": closes the swipe and raises the sheet for `task`.
    public func pickDate(_ task: CalTask) {
        openSwipe = nil
        datePickTask = task
    }

    /// The sheet picked a day (nil = Someday): closes it and moves the task, with Undo.
    public func picked(_ day: Date?, for task: CalTask, in ctx: Context) {
        datePickTask = nil
        move(task, to: day, in: ctx)
    }

    /// True when a row asking to close (`edge == nil`) isn't the open one: the tap only closes
    /// the other row, and the view runs `closeSwipe()` with its close motion.
    public func closesOtherRow(_ edge: OpenSwipe.Edge?, for id: UUID) -> Bool {
        edge == nil && openSwipe?.id != id
    }

    /// A row opened (or closed, nil) its swipe actions.
    public func setOpen(_ edge: OpenSwipe.Edge?, for id: UUID) {
        openSwipe = edge.map { .init(id: id, edge: $0) }
    }

    /// Closes whichever row is open. Returns false when none was (nothing to animate).
    @discardableResult
    public func closeSwipe() -> Bool {
        guard openSwipe != nil else { return false }
        openSwipe = nil
        return true
    }
}
