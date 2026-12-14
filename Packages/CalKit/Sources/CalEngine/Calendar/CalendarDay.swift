import Foundation
import CalCore

/// Everything the Calendar shows for one day.
public struct DayAgenda: Equatable {
    public var day: Date
    public var events: [CalEvent]
    public var tasks: [CalTask]

    public var pending: [CalTask] { tasks.filter { !$0.isDone } }
    public var isEmpty: Bool { events.isEmpty && tasks.isEmpty }
    /// Events + open tasks: what the sentence counts.
    public var busy: Int { events.count + pending.count }

    public init(day: Date, store: any CalendarStore) {
        self.day = day
        self.events = store.events(on: day)
        self.tasks = store.tasks(on: day)
    }

    public init(day: Date, events: [CalEvent], tasks: [CalTask]) {
        self.day = day
        self.events = events
        self.tasks = tasks
    }
}

/// A month's title: the month is primary, the year secondary (greyed), in the order the locale
/// writes them ("January 2026", "2026년 1월", "2026年1月").
public struct MonthTitle: Equatable, Sendable {
    public var primary: String
    public var secondary: String
    public var yearFirst: Bool
    /// "January 2026" · "2026년 1월" (VoiceOver, announcements).
    public var spoken: String { yearFirst ? "\(secondary) \(primary)" : "\(primary) \(secondary)" }
}

extension Clock {
    /// "Friday, January 23" in the clock's calendar, time zone and locale (VoiceOver day labels).
    public func spokenDate(_ day: Date) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day()
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        style.locale = locale
        return day.formatted(style)
    }

    public func monthTitle(_ month: Date) -> MonthTitle {
        let parts = format.monthTitleParts(month)
        return MonthTitle(primary: parts.month, secondary: parts.year, yearFirst: parts.yearFirst)
    }

    /// Short month names in calendar order ("Jan" … / "1월" …).
    public var shortMonthNames: [String] {
        var cal = calendar
        cal.locale = locale
        return cal.shortStandaloneMonthSymbols
    }

    public func isInMonth(_ day: Date, _ month: Date) -> Bool {
        calendar.isDate(day, equalTo: month, toGranularity: .month)
    }
}

/// The day sentence's parts: "Tuesday looks easy. ●● 2 events and ○ 1 task." — the day line, then
/// either the muted empty line or the events part (beads + count) and the open-tasks part (rings +
/// count, "and" before it in English). The view decides how big the beads are and steps down a
/// ladder of styles so it stays within two lines.
public struct DaySentencePlan: Equatable {
    public var dayLine: String
    /// Muted second line when nothing is planned.
    public var emptyLine: String?
    public var events: [CalEvent]
    /// "2 events" (then "and") · "일정 2개," · "2 events." when no tasks follow; nil without events.
    public var eventsText: String?
    public var pendingTasks: [CalTask]
    /// The muted connector before the tasks part (English only, and only after events).
    public var andWord: String?
    /// "1 task." · "할 일 1개."; nil without open tasks.
    public var tasksText: String?

    public init(agenda: DayAgenda, clock: Clock) {
        let copy = CalendarCopy(locale: clock.locale)
        let f = clock.format
        let today = clock.today
        let isPast = agenda.day < today
        let name = f.relativeDayName(agenda.day, today: today)
        let isWeekday = abs(clock.daysBetween(today, agenda.day)) > 1
        dayLine = copy.dayLine(name: name, isPast: isPast, load: DayLoad(busy: agenda.busy), isWeekday: isWeekday)
        events = agenda.events
        pendingTasks = agenda.pending
        emptyLine = events.isEmpty && pendingTasks.isEmpty ? copy.emptyLine(isPast: isPast) : nil
        eventsText = events.isEmpty || emptyLine != nil ? nil
            : copy.eventsPart(f.count(events.count, .event), followedByTasks: !pendingTasks.isEmpty)
        andWord = events.isEmpty || pendingTasks.isEmpty ? nil : copy.andWord
        tasksText = pendingTasks.isEmpty ? nil : copy.tasksPart(f.count(pendingTasks.count, .task))
    }
}

/// An event row of the day agenda: category cap, title, time line.
public struct AgendaEventRow: Equatable, Identifiable {
    public var event: CalEvent
    /// Keyed per occurrence (QA TC-2).
    public var id: String { event.occurrenceKey }
    /// "All day" / "9:00 – 9:45 AM" / dates for multi-day events (QA TC-3).
    public var meta: String
    public var spokenLabel: String
    public var hint: String
    /// Opens this occurrence in the editor.
    public var request: EditorRequest { .edit(event.itemID, occurrenceStart: event.start) }

    public init(event: CalEvent, category: CalCategory, clock: Clock) {
        let copy = CalendarCopy(locale: clock.locale)
        self.event = event
        meta = event.isAllDay ? copy.allDay : clock.format.eventRange(event)
        spokenLabel = [event.title, meta, category.localizedName(locale: clock.locale), event.isReadOnly ? copy.readOnly : nil]
            .compactMap { $0 }.joined(separator: ", ")
        hint = event.isReadOnly ? copy.viewHint : copy.openEventHint
    }
}

/// A task row of the day agenda: ring, title, time ("Yesterday 9:00" in coral when it's late).
public struct AgendaTaskRow: Equatable, Identifiable {
    public var task: CalTask
    public var id: UUID { task.id }
    public var time: String?
    /// Not done and on a past day.
    public var isLate: Bool
    public var ringLabel: String
    public var spokenLabel: String
    public var hint: String
    public var request: EditorRequest { .edit(task.itemID) }

    public init(task: CalTask, day: Date, category: CalCategory, clock: Clock) {
        let copy = CalendarCopy(locale: clock.locale)
        let f = clock.format
        self.task = task
        isLate = !task.isDone && day < clock.today
        let clockTime = task.dueMinutes.map { f.time(minutes: $0) }
        if isLate {
            let label = f.lateLabel(day, today: clock.today)
            time = clockTime.map { "\(label) \($0)" } ?? label
        } else {
            time = clockTime
        }
        ringLabel = copy.markDone(task.title, isDone: task.isDone)
        spokenLabel = [task.title, time, category.localizedName(locale: clock.locale)].compactMap { $0 }.joined(separator: ", ")
        hint = copy.openTaskHint
    }

    /// Ticks or unticks the task (success haptic when ticking). Ticking an overdue task gives the
    /// Done toast with Undo, as on Today and Tasks (TC-1, EL-15a).
    public static func toggle(_ task: CalTask, store: any CalendarStore, clock: Clock, effects: EngineEffects) {
        let wasDone = task.isDone
        effects.animate(.toggle) { _ = store.toggleDone(task) }
        effects.haptic(wasDone ? .tap : .success)
        guard !wasDone, TodayActions.isOverdue(task, today: clock.today) else { return }
        let copy = TodayCopy(clock: clock)
        effects.showToast(Toast(copy.doneToast, subject: task.title, actionTitle: copy.undo, categoryID: task.categoryID) {
            effects.animate(.toggle) { _ = store.save(task) }
        })
    }
}
