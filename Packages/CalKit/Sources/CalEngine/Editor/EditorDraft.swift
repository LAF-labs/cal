import Foundation
import CalCore

/// What the sheet is editing, as plain values. Times are minutes from the start of `day`
/// (an event's end may run past 1440 when it ends the next day). Pure logic, no UI: the
/// model and the tests drive it directly.
public struct EditorDraft: Equatable {
    public var kind: ItemKind
    /// The stored item being edited; nil for a new one.
    public var original: ItemID?
    public var title: String
    /// Start of the day. Nil only for a Someday task.
    public var day: Date?
    /// Event start / end in minutes from `day`.
    public var start: Int
    public var end: Int
    public var isAllDay: Bool
    /// Number of days an all-day event covers (kept when editing a multi-day one).
    public var allDaySpan: Int
    /// Task due time in minutes; nil = any time.
    public var taskTime: Int?
    public var categoryID: CalCategory.ID
    /// One alert, seconds before start / due time. Nil = none.
    public var alert: TimeInterval?
    public var iconName: String?
    public var iconIsAuto: Bool
    public var isDone: Bool

    /// Repeat rule (events only; tasks never repeat).
    public var recurrence: Recurrence?
    // Carried through untouched.
    public var isReadOnly: Bool
    public var externalIdentifier: String?
    public var doNotDisturb: Bool
    public var extraAlerts: [TimeInterval]
    public var doneAt: Date?
    public var order: Double
    /// The stored event as the sheet opened it (events only; nil for new items and tasks).
    /// `makeEvent` starts from it and overlays only what the sheet changed (EL-1).
    public var source: EventSource? = nil
    /// The timed alert from before All-day was turned on, put back when it's turned off (EL-12).
    public var timedAlert: TimeInterval? = nil

    public var isNew: Bool { original == nil }
    public var isTask: Bool { kind == .task }
    public var trimmedTitle: String {
        title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
    public var length: Int { end - start }

    /// The icon to show: the picked one, or a guess from the title.
    public var resolvedIcon: String {
        if !iconIsAuto, let iconName { return iconName }
        return IconGuesser.guess(title: title, category: categoryID)
    }
}

/// The stored event an edit started from, plus the sheet's values as they were when it opened.
/// Fields Cal doesn't edit (location, map place, notes, URL, time zone, availability, attendees,
/// a repeat Cal can't express, …) and the exact stored times, title and alerts are written back
/// untouched unless the person changed that part in the sheet, so a category-only edit can't
/// clear an EventKit event's details or move it by a rounding (EL-1).
public struct EventSource: Equatable, Sendable {
    public var event: CalEvent
    var title: String
    var day: Date
    var start: Int
    var end: Int
    var isAllDay: Bool
    var allDaySpan: Int
    var alert: TimeInterval?
    var extraAlerts: [TimeInterval]
    var categoryID: CalCategory.ID
    var iconName: String?
    var iconIsAuto: Bool
    var recurrence: Recurrence?
}

// MARK: - Defaults

extension EditorDraft {
    public static let maxTitleLength = 120

    /// A new item. Today → next half hour; another day → 9:00 (or the requested time);
    /// tasks → the requested day (nil = Someday) and no time unless one was asked for.
    public static func new(kind: ItemKind, day requestedDay: Date?, time: DateComponents?,
                    clock: Clock, prefs: Prefs, categories: [CalCategory]) -> EditorDraft {
        let length = max(5, Int(prefs.defaultLength / 60))
        let requestedMinutes = time.map { ($0.hour ?? 0) * 60 + ($0.minute ?? 0) }
        var day: Date? = requestedDay.map(clock.startOfDay)
        var start: Int
        if let requestedMinutes {
            start = requestedMinutes
        } else if day == nil || day == clock.today {
            start = Int((Double(clock.minutesIntoDay(clock.now()) + 1) / 30).rounded(.up)) * 30
        } else {
            start = 9 * 60
        }
        if kind == .event {
            if day == nil { day = clock.today }
            if start >= 1440, let d = day { day = clock.day(d, plus: 1); start -= 1440 }
        }
        let category = categories.first { $0.id == CalCategory.personalID }?.id
            ?? categories.first?.id ?? CalCategory.personalID
        return EditorDraft(
            kind: kind, original: nil, title: "", day: day,
            start: start, end: start + length, isAllDay: false, allDaySpan: 1,
            taskTime: kind == .task ? requestedMinutes : nil,
            categoryID: category,
            alert: kind == .task ? nil : prefs.defaultAlert,
            iconName: nil, iconIsAuto: true, isDone: false,
            recurrence: nil, isReadOnly: false, externalIdentifier: nil, doNotDisturb: false,
            extraAlerts: [], doneAt: nil, order: 0)
    }

    public init(event: CalEvent, clock: Clock, prefs: Prefs) {
        let day = clock.startOfDay(event.start)
        let start = event.isAllDay ? 9 * 60 : clock.minutesIntoDay(event.start)
        // Wall-clock end (minutes from `day`), as the sheet shows and writes times: across a DST
        // change the elapsed duration is an hour off from what the clock reads.
        let end = clock.daysBetween(day, event.end) * 1440 + clock.minutesIntoDay(event.end)
        self.init(
            kind: .event, original: event.itemID, title: event.title, day: day,
            start: start,
            end: event.isAllDay ? start + Int(prefs.defaultLength / 60) : max(start, end),
            isAllDay: event.isAllDay,
            allDaySpan: event.isAllDay ? max(1, clock.daysBetween(event.start, event.end)) : 1,
            taskTime: nil, categoryID: event.categoryID,
            alert: event.alertOffsets.first, iconName: event.iconName, iconIsAuto: event.iconIsAuto,
            isDone: false, recurrence: event.recurrence, isReadOnly: event.isReadOnly,
            externalIdentifier: event.externalIdentifier, doNotDisturb: event.doNotDisturb,
            extraAlerts: Array(event.alertOffsets.dropFirst()), doneAt: nil, order: 0)
        source = EventSource(
            event: event, title: trimmedTitle, day: day, start: self.start, end: self.end,
            isAllDay: isAllDay, allDaySpan: allDaySpan, alert: alert, extraAlerts: extraAlerts,
            categoryID: categoryID, iconName: iconName, iconIsAuto: iconIsAuto, recurrence: recurrence)
    }

    /// The stored series repeats by a rule Cal can't show or edit (yearly, Mon/Wed/Fri, every
    /// 3 weeks, "2nd Tuesday" …): it is still a series (scope prompts), and its rule is kept (EL-2).
    public var recurrenceIsReadOnly: Bool { source?.event.recurrenceIsReadOnly ?? false }

    /// The event repeats, by a rule Cal can edit or one it keeps as it is.
    public var repeats: Bool { recurrence != nil || recurrenceIsReadOnly }

    /// Only Cal's own extras (category, icon) differ from the stored event.
    public var changesOnlyCalFields: Bool {
        guard let s = source else { return false }
        var plain = self
        plain.categoryID = s.categoryID
        plain.iconName = s.iconName
        plain.iconIsAuto = s.iconIsAuto
        return plain.snapshot == EditorDraft(source: s, keeping: self).snapshot
    }

    /// `draft` with everything but Cal's extras put back as the stored event had it. A read-only
    /// calendar's event can change only those (they live in Cal's store, not in EventKit).
    public func keepingOnlyCalFields() -> EditorDraft {
        guard let s = source else { return self }
        var d = EditorDraft(source: s, keeping: self)
        d.categoryID = categoryID
        d.iconName = iconName
        d.iconIsAuto = iconIsAuto
        return d
    }

    /// An EventKit invitation from someone else (`CalEvent.isInvitation`): its organizer owns the
    /// title, time, details and repeat; alerts and Cal's extras stay the person's.
    public var isInvitation: Bool { source?.event.isInvitation ?? false }

    /// `draft` with what this event lets change: Cal's extras on a read-only calendar, those and
    /// the alerts on an invitation, everything otherwise.
    public func keepingEditableFields() -> EditorDraft {
        guard let s = source else { return self }
        if s.event.isReadOnly { return keepingOnlyCalFields() }
        guard s.event.isInvitation else { return self }
        var d = keepingOnlyCalFields()
        d.alert = alert
        d.extraAlerts = extraAlerts
        d.timedAlert = timedAlert
        return d
    }

    /// `other` with the source's opened values.
    private init(source s: EventSource, keeping other: EditorDraft) {
        self = other
        kind = .event
        title = s.title
        day = s.day
        start = s.start
        end = s.end
        isAllDay = s.isAllDay
        allDaySpan = s.allDaySpan
        alert = s.alert
        extraAlerts = s.extraAlerts
        categoryID = s.categoryID
        iconName = s.iconName
        iconIsAuto = s.iconIsAuto
        recurrence = s.recurrence
        isDone = false
        taskTime = nil
    }

    public init(task: CalTask, clock: Clock, prefs: Prefs) {
        let time = task.dueMinutes
        let start = time ?? 10 * 60
        self.init(
            kind: .task, original: task.itemID, title: task.title, day: task.dueDay.map(clock.startOfDay),
            start: start, end: start + Int(prefs.defaultLength / 60), isAllDay: false, allDaySpan: 1,
            taskTime: time, categoryID: task.categoryID, alert: task.alertOffset,
            iconName: nil, iconIsAuto: true, isDone: task.isDone,
            recurrence: nil, isReadOnly: false, externalIdentifier: nil, doNotDisturb: false,
            extraAlerts: [], doneAt: task.doneAt, order: task.order)
    }
}

// MARK: - Edits

extension EditorDraft {
    public mutating func setTitle(_ text: String) {
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        title = String(flat.prefix(Self.maxTitleLength))
    }

    /// Moves the start and keeps the length (the end follows).
    public mutating func setStart(_ minutes: Int) {
        let len = length
        start = Self.wrap(minutes)
        end = start + len
    }

    /// Sets the end. An end at or before the start means the next day (+1 day); never more than 24 h.
    public mutating func setEnd(_ minutes: Int) {
        var e = Self.wrap(minutes)
        let s = Self.wrap(start)
        if e <= s { e += 1440 }
        end = start - s + e
        if end - start > 1440 { end -= 1440 }
    }

    public var endsNextDay: Bool { end >= 1440 }

    /// The all-day alert: 9 AM the day before (15 h before the day starts), as Calendar stores it.
    /// A plain "1 day before" would fire at midnight.
    public static let allDayAlert: TimeInterval = 15 * 3600
    /// The alerts a timed event's panel offers (seconds before the start).
    public static let timedAlerts: [TimeInterval] = [0, 300, 600, 900, 1800, 3600, 86_400]

    /// Alerts that only make sense on an all-day event: the 9 AM one, the old midnight one, and
    /// any synced time of day ("On the day at 9:00" is -9 h; EL-5).
    public static func isAllDayAlert(_ offset: TimeInterval?) -> Bool {
        guard let offset else { return false }
        return offset == 86_400 || !timedAlerts.contains(offset)
    }

    public mutating func setAllDay(_ on: Bool, prefs: Prefs) {
        guard isAllDay != on else { return }
        isAllDay = on
        if on {
            timedAlert = alert
            alert = alert == nil ? nil : Self.allDayAlert
        } else {
            // Back to timed: the alert it had before (EL-12). A synced all-day time of day would
            // fire hours after a timed start, so it becomes the default.
            if alert != nil, let before = timedAlert, Self.timedAlerts.contains(before) {
                alert = before
            } else if Self.isAllDayAlert(alert) {
                alert = prefs.defaultAlert
            }
            timedAlert = nil
        }
    }

    /// Task "Set a time" switch. Turning it on picks the next half hour (today) or the event start.
    public mutating func setHasTime(_ on: Bool, clock: Clock) {
        if on {
            guard taskTime == nil else { return }
            if let today = day, today == clock.today {
                // At 23:30 or later the next half hour is tomorrow's 00:00, not today's (already past).
                let next = Int((Double(clock.minutesIntoDay(clock.now()) + 1) / 30).rounded(.up)) * 30
                if next >= 1440 { day = clock.day(today, plus: 1) }
                taskTime = Self.wrap(next)
            } else {
                taskTime = Self.wrap(start)
            }
        } else {
            taskTime = nil
            alert = nil
        }
    }

    /// Task "No date" button: toggles between Someday and today.
    public mutating func toggleNoDate(clock: Clock) {
        if day == nil {
            day = clock.today
        } else {
            day = nil
            taskTime = nil
            alert = nil
        }
    }

    public mutating func setDay(_ date: Date, clock: Clock) {
        day = clock.startOfDay(date)
    }

    public mutating func setCategory(_ id: CalCategory.ID) {
        categoryID = id
    }

    public mutating func setIcon(_ name: String) {
        iconName = name
        iconIsAuto = false
    }

    public mutating func setAutoIcon() {
        iconName = nil
        iconIsAuto = true
    }

    /// Switches between event and task, carrying the date, time and alert across.
    public mutating func convert(to newKind: ItemKind, clock: Clock, prefs: Prefs) {
        guard newKind != kind else { return }
        switch newKind {
        case .task:
            taskTime = isAllDay ? nil : Self.wrap(start)
            alert = taskTime == nil ? nil : (alert == nil ? nil : 0)
            isDone = false
        case .event:
            if day == nil { day = clock.today }
            let len = max(5, Int(prefs.defaultLength / 60))
            if let t = taskTime { start = t; end = t + len } else if end <= start { end = start + len }
            isAllDay = false
            alert = prefs.defaultAlert
        }
        kind = newKind
    }

    // MARK: Repeat

    public static let maxRepeatCount = 999

    /// Picks how often the event repeats (nil = never). The end rule is kept across frequencies.
    public mutating func setRepeat(_ frequency: RecurrenceFrequency?) {
        // A rule Cal can't express is kept exactly as it is (EL-2).
        guard !recurrenceIsReadOnly else { return }
        guard let frequency else { recurrence = nil; return }
        recurrence = Recurrence(frequency, end: recurrence?.end ?? .never)
    }

    /// How the repeat ends. A last day before the event's own day becomes that day; counts stay 1…999.
    public mutating func setRepeatEnd(_ end: RecurrenceEnd, clock: Clock) {
        guard !recurrenceIsReadOnly, var r = recurrence else { return }
        switch end {
        case .never: r.end = .never
        case .on(let date):
            let first = day ?? clock.today
            r.end = .on(max(first, clock.startOfDay(date)))
        case .afterOccurrences(let n):
            r.end = .afterOccurrences(min(Self.maxRepeatCount, max(1, n)))
        }
        recurrence = r
    }

    /// The end the "On date" option starts from: a month on (six for monthly repeats).
    public func defaultRepeatEndDay(clock: Clock) -> Date {
        let first = day ?? clock.today
        let months = recurrence?.frequency == .monthly ? 6 : 1
        return clock.startOfDay(clock.calendar.date(byAdding: .month, value: months, to: first) ?? first)
    }

    public static let defaultRepeatCount = 10

    public mutating func toggleDone(now: Date) {
        isDone.toggle()
        doneAt = isDone ? now : nil
    }

    public static func wrap(_ minutes: Int) -> Int { ((minutes % 1440) + 1440) % 1440 }
}

// MARK: - Validity

extension EditorDraft {
    /// Fields that decide whether the sheet has unsaved changes.
    public struct Snapshot: Equatable {
        public var kind: ItemKind, title: String, day: Date?, start: Int, end: Int, isAllDay: Bool
        public var taskTime: Int?, categoryID: String, alert: TimeInterval?, iconName: String?
        public var iconIsAuto: Bool, isDone: Bool
        public var recurrence: Recurrence?
    }

    public var snapshot: Snapshot {
        Snapshot(kind: kind, title: trimmedTitle, day: day,
                 start: isAllDay || isTask ? 0 : start, end: isAllDay || isTask ? 0 : end,
                 isAllDay: isTask ? false : isAllDay, taskTime: isTask ? taskTime : nil,
                 categoryID: categoryID, alert: alert,
                 iconName: iconIsAuto ? nil : iconName, iconIsAuto: iconIsAuto, isDone: isTask && isDone,
                 recurrence: isTask ? nil : recurrence)
    }

    /// Whether the "when" of the item changed (decides "Moved to …" toasts and recurring prompts).
    public func movedDay(from base: EditorDraft) -> Bool { day != base.day || kind != base.kind }
}

// MARK: - Output

extension EditorDraft {
    /// The event to write. An edit starts from the stored event (`source`) and takes from the
    /// sheet only the parts that changed: the time (day, start, end, all-day), the title, the
    /// alerts, the repeat. Category and icon always come from the sheet. Everything else (details
    /// Cal doesn't edit, a repeat it can't express, EventKit flags) is the stored value (EL-1).
    public func makeEvent(clock: Clock, id: UUID) -> CalEvent {
        let fresh = freshEvent(clock: clock, id: id)
        guard let s = source else { return fresh }
        var e = s.event
        e.id = id
        let timing = day != s.day || isAllDay != s.isAllDay
            || (isAllDay ? allDaySpan != s.allDaySpan : (start != s.start || end != s.end))
        if timing {
            e.start = fresh.start
            e.end = fresh.end
            e.isAllDay = fresh.isAllDay
        }
        if trimmedTitle != s.title { e.title = fresh.title }
        e.categoryID = fresh.categoryID
        if iconName != s.iconName || iconIsAuto != s.iconIsAuto {
            e.iconName = fresh.iconName
            e.iconIsAuto = fresh.iconIsAuto
        }
        if alert != s.alert || extraAlerts != s.extraAlerts { e.alertOffsets = fresh.alertOffsets }
        if recurrence != s.recurrence, !s.event.recurrenceIsReadOnly { e.recurrence = fresh.recurrence }
        return e
    }

    /// The draft's values alone, as a new event gets them.
    private func freshEvent(clock: Clock, id: UUID) -> CalEvent {
        let day = day ?? clock.today
        let startDate: Date, endDate: Date
        if isAllDay {
            startDate = day
            endDate = clock.day(day, plus: max(1, allDaySpan))
        } else {
            startDate = clock.date(on: day, minutes: start)
            endDate = clock.date(on: day, minutes: max(end, start))
        }
        return CalEvent(
            id: id, title: trimmedTitle, start: startDate, end: endDate, isAllDay: isAllDay,
            categoryID: categoryID, iconName: iconIsAuto ? nil : iconName, iconIsAuto: iconIsAuto,
            alertOffsets: (alert.map { [$0] } ?? []) + (alert == nil ? [] : extraAlerts),
            recurrence: recurrence, externalIdentifier: externalIdentifier,
            isReadOnly: isReadOnly, doNotDisturb: doNotDisturb)
    }

    public func makeTask(clock: Clock, id: UUID) -> CalTask {
        let time = day == nil ? nil : taskTime
        return CalTask(
            id: id, title: trimmedTitle, dueDay: day,
            dueTime: time.map { DateComponents(hour: $0 / 60, minute: $0 % 60) },
            categoryID: categoryID, isDone: isDone, doneAt: isDone ? (doneAt ?? clock.now()) : nil,
            alertOffset: time == nil ? nil : alert, order: order)
    }
}
