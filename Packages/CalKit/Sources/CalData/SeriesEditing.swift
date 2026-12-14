import Foundation
import CalCore

/// How a scope maps onto EventKit: the span to save with, and whether to save through the
/// series' first occurrence (EventKit has no "all events" span; `.futureEvents` on the first
/// occurrence is the same thing).
public struct EventKitSpanPlan: Hashable, Sendable {
    public var span: ExternalSpan
    public var targetsFirstOccurrence: Bool

    public init(_ scope: RecurrenceScope) {
        switch scope {
        case .thisEvent: span = .thisEvent; targetsFirstOccurrence = false
        case .futureEvents: span = .futureEvents; targetsFirstOccurrence = false
        case .allEvents: span = .futureEvents; targetsFirstOccurrence = true
        }
    }
}

/// Result of a series edit on app-owned events: the new master (nil = delete it) and any
/// events split off from it.
struct SeriesEditResult: Hashable, Sendable {
    var master: StoredEvent?
    var created: [StoredEvent] = []
}

/// Pure rules for editing app-owned recurring series.
///
/// Day values (excluded days, "until" days, `occurrenceDay`) are day labels in `calendar`, the
/// device's; a timed series' occurrences are read in its own zone (see `RecurrenceExpander`).
enum SeriesEditor {
    /// - Parameters:
    ///   - edited: the occurrence as the editor returns it (series id, the occurrence's new values).
    ///   - occurrenceStart: the tapped occurrence's original start.
    static func save(
        _ edited: CalEvent,
        master: StoredEvent,
        scope: RecurrenceScope,
        occurrenceStart: Date,
        calendar: Calendar,
        newID: () -> UUID = { UUID() }
    ) -> SeriesEditResult {
        guard let oldRecurrence = master.event.recurrence else {
            return SeriesEditResult(master: StoredEvent(event: withID(edited, master.event.id), excludedDays: master.excludedDays))
        }
        let old = SeriesDays(master.event, device: calendar)
        let new = SeriesDays(edited, device: calendar)
        let occurrenceDay = old.label(occurrenceStart)
        let masterDay = old.label(master.event.start)
        // How many days the occurrence moved (its date in the series' zone).
        let dayShift = old.days(from: occurrenceDay, to: new.label(edited.start))
        let shifted = { (days: [Date]) -> [Date] in
            dayShift == 0 ? days : days.map { old.label($0, plus: dayShift) }
        }

        switch scope {
        case .thisEvent:
            var updated = master
            updated.excludedDays = addDay(occurrenceDay, to: master.excludedDays)
            var single = withID(edited, newID())
            single.recurrence = nil
            return SeriesEditResult(master: updated, created: [StoredEvent(event: single)])

        case .futureEvents where occurrenceDay > masterDay:
            var head = master
            let before = RecurrenceExpander.count(before: occurrenceDay, start: master.event.start, recurrence: oldRecurrence,
                                                  calendar: old.series, dayCalendar: calendar)
            head.event.recurrence = truncated(oldRecurrence, before: occurrenceDay, countBefore: before, calendar: calendar)
            head.excludedDays = master.excludedDays.filter { $0 < occurrenceDay }

            var tail = withID(edited, newID())
            if var r = tail.recurrence {
                // Same count-limited rule as before: the tail gets what's left of it.
                if r == oldRecurrence, case .afterOccurrences(let n) = r.end {
                    r.end = .afterOccurrences(max(1, n - before))
                }
                tail.recurrence = r
            }
            // The tail's removed occurrences move with it, as for "All events" (DS-3): a deleted
            // day stays deleted, and a detached edit doesn't get a twin.
            let tailExcluded = tail.recurrence == nil ? [] : shifted(master.excludedDays.filter { $0 >= occurrenceDay })
            return SeriesEditResult(master: head, created: [StoredEvent(event: tail, excludedDays: tailExcluded)])

        case .futureEvents, .allEvents:
            // Move the series by the same number of days the occurrence moved, at the new time.
            var updated = withID(edited, master.event.id)
            let newFirstDay = new.seriesMidnight(old.label(masterDay, plus: dayShift))
            if edited.isAllDay {
                let days = RecurrenceExpander.occurrenceDuration(of: edited, calendar: calendar).days ?? 1
                updated.start = newFirstDay
                updated.end = calendar.date(byAdding: .day, value: days, to: newFirstDay)!
            } else if dayShift == 0, edited.start == occurrenceStart, edited.duration == occurrenceLength(master.event),
                      edited.timeZoneID == master.event.timeZoneID {
                // Time untouched (a rename, a new category…): the series keeps its exact times.
                updated.start = master.event.start
                updated.end = master.event.end
            } else {
                // The occurrence's new wall-clock time, in the series' zone, on the new first day.
                let time = new.series.dateComponents([.hour, .minute, .second], from: edited.start)
                updated.start = new.series.wallClock(hour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0, on: newFirstDay)
                updated.end = updated.start.addingTimeInterval(edited.duration)
            }
            // Removed occurrences move with the series, so a deleted day stays deleted (and a
            // detached edit doesn't get a twin) instead of hiding some other day.
            return SeriesEditResult(master: StoredEvent(event: updated, excludedDays: shifted(master.excludedDays)))
        }
    }

    static func delete(
        master: StoredEvent,
        scope: RecurrenceScope,
        occurrenceStart: Date,
        calendar: Calendar
    ) -> SeriesEditResult {
        guard let recurrence = master.event.recurrence else { return SeriesEditResult(master: nil) }
        let days = SeriesDays(master.event, device: calendar)
        let occurrenceDay = days.label(occurrenceStart)
        let masterDay = days.label(master.event.start)
        switch scope {
        case .allEvents:
            return SeriesEditResult(master: nil)
        case .futureEvents:
            guard occurrenceDay > masterDay else { return SeriesEditResult(master: nil) }
            var head = master
            let before = RecurrenceExpander.count(before: occurrenceDay, start: master.event.start, recurrence: recurrence,
                                                  calendar: days.series, dayCalendar: calendar)
            head.event.recurrence = truncated(recurrence, before: occurrenceDay, countBefore: before, calendar: calendar)
            head.excludedDays = master.excludedDays.filter { $0 < occurrenceDay }
            return SeriesEditResult(master: head)
        case .thisEvent:
            var updated = master
            updated.excludedDays = addDay(occurrenceDay, to: master.excludedDays)
            return SeriesEditResult(master: updated)
        }
    }

    /// The series rule ending just before the day labelled `day`.
    static func truncated(_ r: Recurrence, before day: Date, countBefore: Int, calendar: Calendar) -> Recurrence {
        if case .afterOccurrences = r.end { return Recurrence(r.frequency, end: .afterOccurrences(max(1, countBefore))) }
        let lastDay = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -1, to: day)!)
        if case .on(let old) = r.end, old < lastDay { return r }
        return Recurrence(r.frequency, end: .on(lastDay))
    }

    /// Length of each occurrence of a timed series.
    private static func occurrenceLength(_ e: CalEvent) -> TimeInterval { e.end.timeIntervalSince(e.start) }

    private static func addDay(_ day: Date, to days: [Date]) -> [Date] {
        days.contains(day) ? days : (days + [day]).sorted()
    }

    private static func withID(_ event: CalEvent, _ id: UUID) -> CalEvent {
        var e = event
        e.id = id
        return e
    }
}
