import Foundation
import Observation
import CalCore

/// Everything the Today tab shows at one moment, as values. Build with `TodayModel.screen(…)`.
public struct TodayScreen {
    public var today: Date
    /// The day the headline is about (today unless another day is picked in the week strip).
    public var selectedDay: Date
    /// The week the strip shows, in weeks from this week (0 = this week, 1 = next week).
    public var weekOffset: Int
    /// Minutes since the start of the day (the now line, event phases).
    public var nowMinute: Double
    /// The day's real length in minutes (1380 / 1500 on DST change days).
    public var dayMinutes: Double
    public var copy: TodayCopy
    public var headline: TodayHeadline
    /// The strip's pages: the shown week (`weekOffset`) and one either side
    /// (`TodayModel.window(around:)`), week-start pref honoured. Read from the store in one go.
    public var weeks: [TodayWeekPage]
    /// The seven days of the week the strip shows.
    public var week: [TodayWeekDay] { weeks.first { $0.offset == weekOffset }?.days ?? [] }
    public var schedule: TodaySchedule
    /// Nil when there's nothing to tick (no card).
    public var tasks: TodayTasksCard?
    /// The weather mark and legal link, while the headline shows weather (WeatherKit attribution).
    public var weatherCredit: WeatherCredit?
    /// The one-time "See weather here" button under the headline (location not asked yet and
    /// Settings › Weather › Show weather on; canvas board 13).
    public var asksForLocation = false
}

/// One page of the week strip: a week, `offset` weeks from this week.
public struct TodayWeekPage: Equatable, Identifiable {
    public var offset: Int
    public var id: Int { offset }
    /// VoiceOver name: "This week", else its dates ("December 14 – 20").
    public var label: String
    public var days: [TodayWeekDay]
}

/// One day of the week strip.
public struct TodayWeekDay: Equatable, Identifiable {
    public var day: Date
    public var id: Date { day }
    public var weekdayShort: String
    public var number: String
    public var isToday: Bool
    public var isPast: Bool
    /// The headline is about this day.
    public var isSelected: Bool
    /// The day's events in order (the view fits as many mini beads as its circle allows).
    public var events: [CalEvent]
    /// "Today, Monday, December 7, 3 events" · "오늘, 12월 7일 월요일, 일정 3개".
    public var spokenLabel: String

    /// "Today, Monday, December 7, 3 events" · "오늘, 12월 7일 월요일, 일정 3개".
    public static func dayLabel(_ day: Date, isToday: Bool, events: Int, clock: Clock, copy: TodayCopy) -> String {
        let date = day.formatted(Date.FormatStyle(locale: clock.locale, calendar: clock.calendar, timeZone: clock.calendar.timeZone)
            .weekday(.wide).month(.wide).day())
        var parts = [date]
        if isToday { parts.insert(copy.todaySection, at: 0) }
        if events > 0 { parts.append(copy.eventCount(events)) }
        return parts.joined(separator: ", ")
    }

    /// The strip's seven days for the week `offset` weeks from the one holding `today`.
    /// `selected` gets the disc (wherever it is: a picked day stays picked while paging).
    public static func week(offset: Int, today: Date, selected: Date, store: any CalendarStore,
                            clock: Clock, copy: TodayCopy) -> [TodayWeekDay] {
        let days = clock.week(containing: clock.day(today, plus: 7 * offset))
        return week(offset: offset, today: today, selected: selected,
                    events: WeekEvents(days: days, clock: clock, store: store), clock: clock, copy: copy)
    }

    /// The same from events already read (`events` must hold the week's days).
    static func week(offset: Int, today: Date, selected: Date, events: WeekEvents,
                     clock: Clock, copy: TodayCopy) -> [TodayWeekDay] {
        let days = clock.week(containing: clock.day(today, plus: 7 * offset))
        return days.map { day in
            let dayEvents = events.events(on: day) ?? []
            let isToday = clock.isSameDay(day, today)
            return TodayWeekDay(
                day: day, weekdayShort: copy.format.weekdayShort(day),
                number: "\(clock.calendar.component(.day, from: day))",
                isToday: isToday, isPast: day < today, isSelected: clock.isSameDay(day, selected), events: dayEvents,
                spokenLabel: dayLabel(day, isToday: isToday, events: dayEvents.count, clock: clock, copy: copy))
        }
    }

    /// VoiceOver name of a week page: "This week", else its dates ("December 14 – 20").
    public static func weekLabel(offset: Int, today: Date, clock: Clock, copy: TodayCopy) -> String {
        guard offset != 0 else { return copy.thisWeek }
        let days = clock.week(containing: clock.day(today, plus: 7 * offset))
        let style = Date.IntervalFormatStyle(locale: clock.locale, calendar: clock.calendar, timeZone: clock.calendar.timeZone)
            .month(.wide).day()
        return (days[0]..<days[6]).formatted(style)
    }
}

/// Today's schedule card: all-day chips (and timed events that span the day, QA TC-3) above the
/// timeline, or a line saying there's nothing timed.
public struct TodaySchedule {
    public var chips: [Chip]
    public var timeline: TimelineLayout?
    /// Shown instead of the timeline when there is none.
    public var emptyText: String?

    public struct Chip: Identifiable, Equatable {
        public var event: CalEvent
        /// Keyed per occurrence (QA TC-2).
        public var id: String { event.occurrenceKey }
        public var spokenLabel: String
        public var hint: String
    }

    public init(events: [CalEvent], dayStart: Date, dayMinutes: Double, copy: TodayCopy) {
        let allDay = events.filter { $0.isAllDay || TimelineLayout.spansDay($0, dayStart: dayStart, dayMinutes: dayMinutes) }
        chips = allDay.map { event in
            Chip(event: event,
                 spokenLabel: [event.title, event.isAllDay ? copy.allDay : copy.format.eventRange(event),
                               event.isReadOnly ? copy.readOnly : nil].compactMap { $0 }.joined(separator: ", "),
                 hint: event.isReadOnly ? copy.viewHint : copy.openEventHint)
        }
        timeline = TimelineLayout(events: events, dayStart: dayStart, dayMinutes: dayMinutes)
        emptyText = timeline != nil ? nil : allDay.isEmpty ? copy.nothingScheduled : copy.noTimedEvents
    }
}

/// One event's words on the timeline: title, time line ("· 17 min left" while it runs) and what
/// VoiceOver reads.
public struct TodayEventText: Equatable {
    public var phase: EventPhase
    public var meta: String
    public var spoken: String
    public var hint: String
    /// Short events (< 45 min) may put the time beside the title.
    public var isShort: Bool

    public init(item: TimelineLayout.Item, nowMinute: Double, copy: TodayCopy) {
        let event = item.event
        phase = EventPhase(start: item.start, end: item.end, now: nowMinute)
        let range = copy.format.eventRange(event)
        if case .now(_, let left) = phase { meta = range + " · " + copy.minutesLeft(left) } else { meta = range }
        var parts = [event.title, meta]
        if event.isReadOnly { parts.append(copy.readOnly) }
        switch phase {
        case .done: parts.append(copy.doneValue)
        case .now: parts.append(copy.inProgress)
        case .upcoming: break
        }
        spoken = parts.joined(separator: ", ")
        hint = event.isReadOnly ? copy.viewHint : copy.openEventHint
        isShort = event.duration < 45 * 60
    }
}

/// The tasks card: "From earlier" (overdue, plus ones ticked here today) then today's tasks, three
/// rows until "Show N more".
public struct TodayTasksCard {
    public static let visibleLimit = 3

    public struct Row: Identifiable, Equatable {
        public var task: CalTask
        public var id: UUID { task.id }
        public var isLate: Bool
        /// "9:00", or for late rows "Yesterday 18:00" / "Jan 22".
        public var timeLabel: String?
        public var ringLabel: String
        public var spokenLabel: String
        /// Hidden until the card is expanded.
        public var isFolded: Bool
    }

    public var late: [Row]
    public var today: [Row]
    /// "Move all to today" shows only while some overdue task is still open.
    public var showsMoveAll: Bool
    /// "Today" label between the sections (only when both have rows).
    public var showsTodayLabel: Bool
    /// Rows past the limit; 0 = no "Show more" button.
    public var extra: Int
    public var isExpanded: Bool
    public var moreTitle: String
    public var moreValue: String

    public init(late lateTasks: [CalTask], today todayTasks: [CalTask], todayDate: Date, isExpanded: Bool, copy: TodayCopy) {
        func row(_ task: CalTask, isLate: Bool, index: Int) -> Row {
            let time = Self.timeLabel(task, isLate: isLate, today: todayDate, copy: copy)
            var parts = [task.title]
            if let time { parts.append(time) }
            if task.isDone { parts.append(copy.doneValue) }
            return Row(task: task, isLate: isLate, timeLabel: time,
                       ringLabel: copy.markDone(task.title, isDone: task.isDone),
                       spokenLabel: parts.joined(separator: ", "),
                       isFolded: !isExpanded && index >= Self.visibleLimit)
        }
        late = lateTasks.enumerated().map { row($1, isLate: true, index: $0) }
        today = todayTasks.enumerated().map { row($1, isLate: false, index: lateTasks.count + $0) }
        showsMoveAll = lateTasks.contains { !$0.isDone }
        showsTodayLabel = !lateTasks.isEmpty && !todayTasks.isEmpty
        extra = max(0, lateTasks.count + todayTasks.count - Self.visibleLimit)
        self.isExpanded = isExpanded
        moreTitle = isExpanded ? copy.showLess : copy.showMore(extra)
        moreValue = isExpanded ? copy.expanded : copy.collapsed
    }

    public static func timeLabel(_ task: CalTask, isLate: Bool, today: Date, copy: TodayCopy) -> String? {
        let time = task.dueMinutes.map { copy.format.time(minutes: $0) }
        if isLate, let day = task.dueDay {
            return copy.format.lateLabel(day, today: today) + (time.map { " " + $0 } ?? "")
        }
        return time
    }
}

/// The Today tab's state for one day: which ticked tasks stay on the card, whether it's expanded,
/// and the writes behind its buttons. Lives as `@State` in the view.
///
/// Tasks ticked or moved here stay on the card (struck through) until the day ends; tasks already
/// done when the day began are left off, as in the prototype. A ticked overdue task stays under
/// "From earlier" with an Undo toast (QA TC-1). A new day (first appearance or midnight) starts
/// with a fresh card.
@Observable
public final class TodayModel {
    public var isExpanded: Bool
    /// The day picked in the week strip, in any week; nil = today. Cleared when a new day starts.
    public private(set) var selectedDay: Date?
    /// The week the strip shows, in weeks from this week. Back to 0 when a new day starts.
    public private(set) var weekOffset = 0
    /// How far the strip pages either way (ten years), so it never runs out.
    public static let weekRange = -520...520

    /// The weeks the strip lays out: the shown one and one either side, inside `weekRange`.
    /// (A lazy stack over the whole range realizes every page up to the shown one: 500+ reads.)
    public static func window(around week: Int) -> ClosedRange<Int> {
        max(week - 1, weekRange.lowerBound)...min(week + 1, weekRange.upperBound)
    }
    public private(set) var kept: Set<UUID> = []
    private var sessionStart: Date?
    /// The shown day as a calendar date (year, month, day): a time-zone change gives the same day
    /// a new start instant, and that isn't a new day (EL-18).
    private var shownDay: DateComponents?

    public init(expanded: Bool = false) {
        isExpanded = expanded
    }

    // MARK: Output

    public func screen(now: Date, store: any CalendarStore, clock: Clock, prefs: Prefs,
                       weather: TodayWeather? = nil) -> TodayScreen {
        let today = clock.startOfDay(now)
        let copy = TodayCopy(clock: clock)
        // One events read for the week strip's three pages and today's schedule together.
        let window = Self.window(around: weekOffset)
        let first = clock.startOfWeek(clock.day(today, plus: 7 * window.lowerBound))
        let week = WeekEvents(days: (0..<(7 * window.count)).map { clock.day(first, plus: $0) }, clock: clock, store: store)
        let dayEvents = week.events(on: today) ?? store.events(on: today)
        let todayTasks = store.tasks(on: today)
        // Ticked rows stay because they were done *today* (`doneAt`), not because this model saw
        // the tick: the model is recreated on every tab switch or Settings visit (EL-4), and the
        // Tasks tab keeps the same rows by the same rule.
        let late = TodayActions.lateTasks(today: today, kept: kept, in: store, calendar: clock.calendar)
        let started = sessionStart ?? now
        let shown = todayTasks.filter {
            !$0.isDone || kept.contains($0.id) || ($0.doneAt ?? .distantPast) > started
                || $0.doneAt.map { clock.isSameDay($0, today) } == true
        }
        let dayMinutes = clock.day(today, plus: 1).timeIntervalSince(today) / 60
        let selected = selectedDay ?? today
        let isTodaySelected = clock.isSameDay(selected, today)
        // Settings › Weather › Show weather off: no forecast, no button, the schedule line.
        let weather = prefs.showWeather ? weather : nil
        let headline = TodayHeadline(
            day: selected, now: now, weather: weather?.context(for: selected, now: now, clock: clock),
            dayEvents: isTodaySelected ? dayEvents : (week.events(on: selected) ?? store.events(on: selected)),
            dayTasks: isTodaySelected ? todayTasks : store.tasks(on: selected),
            clock: clock, copy: copy)
        let weeks = window.map { offset in
            TodayWeekPage(offset: offset,
                          label: TodayWeekDay.weekLabel(offset: offset, today: today, clock: clock, copy: copy),
                          days: TodayWeekDay.week(offset: offset, today: today, selected: selected,
                                                  events: week, clock: clock, copy: copy))
        }
        return TodayScreen(
            today: today,
            selectedDay: selected,
            weekOffset: weekOffset,
            nowMinute: now.timeIntervalSince(today) / 60,
            dayMinutes: dayMinutes,
            copy: copy,
            headline: headline,
            weeks: weeks,
            schedule: TodaySchedule(events: dayEvents, dayStart: today, dayMinutes: dayMinutes, copy: copy),
            tasks: late.isEmpty && shown.isEmpty ? nil
                : TodayTasksCard(late: late, today: shown, todayDate: today, isExpanded: isExpanded, copy: copy),
            weatherCredit: headline.showsWeatherCredit ? (weather?.credit ?? .apple) : nil,
            asksForLocation: weather?.asksForLocation ?? false)
    }

    // MARK: Intents

    /// Call on appear and whenever the day may have changed. A new day starts a fresh card
    /// (collapsed after a midnight rollover).
    public func startSession(day: Date, now: Date, calendar: Calendar = .current) {
        let key = calendar.dateComponents([.year, .month, .day], from: day)
        guard shownDay != key else { return }
        let isRollover = shownDay != nil
        shownDay = key
        sessionStart = now
        if isRollover { isExpanded = false }
        kept = []
        selectedDay = nil
        weekOffset = 0
    }

    /// A tap on a week-strip day, in this week or another: picks it for the headline (its weather,
    /// or its schedule line). A tap on the day already picked changes nothing (it never leaves
    /// Today; owner, 2026-12-15).
    public func tapDay(_ day: Date, today: Date, calendar: Calendar) {
        selectedDay = calendar.isDate(day, inSameDayAs: today) ? nil : calendar.startOfDay(for: day)
    }

    /// The strip paged to another week (a swipe, or VoiceOver's next/previous week). Only what it
    /// shows: the picked day stays picked.
    public func showWeek(_ offset: Int) {
        weekOffset = min(max(offset, Self.weekRange.lowerBound), Self.weekRange.upperBound)
    }

    /// The Today tab re-selected: back to this week, with today picked.
    public func backToToday() {
        selectedDay = nil
        weekOffset = 0
    }

    /// Ticks or unticks a task; the row stays on the card. Ticking an overdue task also offers Undo,
    /// since Tasks files a done overdue task away from its day.
    public func toggle(_ task: CalTask, today: Date, store: any CalendarStore, clock: Clock, effects: EngineEffects) {
        let copy = TodayCopy(clock: clock)
        effects.haptic(.tap)
        kept.insert(task.id)
        effects.animate(.toggle) { _ = store.toggleDone(task) }
        guard !task.isDone, TodayActions.isOverdue(task, today: today) else { return }
        effects.showToast(Toast(copy.doneToast, subject: task.title, actionTitle: copy.undo, categoryID: task.categoryID) {
            effects.animate(.toggle) { _ = store.save(task) }
        })
    }

    /// "Move all to today": moves the open overdue tasks (date only), with Undo.
    public func moveLateToToday(today: Date, store: any CalendarStore, clock: Clock, effects: EngineEffects) {
        let tasks = TodayActions.lateTasks(today: today, kept: kept, in: store).filter { !$0.isDone }
        guard !tasks.isEmpty else { return }
        let copy = TodayCopy(clock: clock)
        effects.haptic(.tap)
        var snapshot: [CalTask] = []
        effects.animate(.move) { snapshot = TodayActions.moveToToday(tasks, today: today, in: store) }
        kept.formUnion(snapshot.map(\.id))
        let moved = snapshot
        effects.showToast(Toast(copy.movedToToday(tasks.count), actionTitle: copy.undo) { [weak self] in
            effects.animate(.move) {
                TodayActions.restore(moved, in: store)
                self?.kept.subtract(moved.map(\.id))
            }
        })
    }

    /// "Show N more" / "Show less". Returns the new state (the view scrolls with it).
    @discardableResult
    public func toggleExpanded() -> Bool {
        isExpanded.toggle()
        return isExpanded
    }
}

/// Store changes behind Today's buttons, kept apart so they can be tested.
public enum TodayActions {
    /// Moves overdue tasks to `today` (date only; time, order, everything else kept).
    /// Returns the tasks as they were, for Undo.
    @discardableResult
    public static func moveToToday(_ tasks: [CalTask], today: Date, in store: any CalendarStore) -> [CalTask] {
        tasks.map { task in
            var moved = task
            moved.dueDay = today
            store.save(moved)
            return task
        }
    }

    /// "From earlier": open overdue tasks, plus overdue tasks ticked on this card today (`kept`),
    /// which stay struck through in place until the day ends.
    public static func lateTasks(today: Date, kept: Set<UUID>, in store: any CalendarStore) -> [CalTask] {
        let open = store.overdueTasks(today: today)
        let openIDs = Set(open.map(\.id))
        let ticked = kept.subtracting(openIDs).compactMap { store.task(id: $0) }
            .filter { $0.isDone && isOverdue($0, today: today) }
        guard !ticked.isEmpty else { return open }
        return (open + ticked).sorted(by: CalSort.tasksByDue)
    }

    /// "From earlier" as the card shows it: also every overdue task ticked off today, wherever it
    /// was ticked (Today, Tasks, Calendar), so the rows survive the model being recreated (EL-4).
    public static func lateTasks(today: Date, kept: Set<UUID>, in store: any CalendarStore, calendar: Calendar) -> [CalTask] {
        let doneToday = store.overdueTasks(today: today, keepingDoneToday: true, calendar: calendar)
        let ids = Set(doneToday.map(\.id))
        let extra = lateTasks(today: today, kept: kept, in: store).filter { !ids.contains($0.id) }
        guard !extra.isEmpty else { return doneToday }
        return (doneToday + extra).sorted(by: CalSort.tasksByDue)
    }

    public static func isOverdue(_ task: CalTask, today: Date) -> Bool {
        task.dueDay.map { $0 < today } ?? false
    }

    /// Undo of `moveToToday`: saves each task back as it was.
    public static func restore(_ snapshot: [CalTask], in store: any CalendarStore) {
        for task in snapshot { store.save(task) }
    }
}
