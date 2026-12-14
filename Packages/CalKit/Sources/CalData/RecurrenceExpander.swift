import Foundation
import CalCore

/// Expands an app-owned series into concrete occurrences.
///
/// Occurrences keep the series' wall-clock time across DST (dates are stepped with the calendar,
/// not by adding seconds) and carry the series id. Monthly series on the 29th–31st skip months
/// that don't have that day, like EventKit.
///
/// **Which zone.** A timed series steps in its own zone (`CalEvent.timeZoneID`; the store stamps
/// one on every timed series), so "Mondays 09:00 Seoul" stays 09:00 Seoul after the phone moves
/// to London or LA, the same on every device. All-day series (and timed ones with no zone) are
/// floating: they step in the device's calendar.
///
/// **Day labels.** Excluded days and "until" days are *labels*: start-of-day dates in the
/// device calendar (`dayCalendar`) naming a calendar date. For a timed series that date is the
/// occurrence's date in the series' zone, so an excluded Monday-in-Seoul occurrence stays the one
/// excluded whatever zone the phone is in (DS-2).
public enum RecurrenceExpander {
    /// The calendar `event`'s series steps in: its own zone for a timed event that has one, else
    /// `calendar` (floating).
    public static func seriesCalendar(for event: CalEvent, calendar: Calendar) -> Calendar {
        guard !event.isAllDay, let zone = event.timeZone else { return calendar }
        return calendar.inZone(zone)
    }

    /// Start dates of the occurrences of a series that overlap `interval`.
    /// - Parameters:
    ///   - start, duration: the first occurrence. For all-day series pass `days` too: each
    ///     occurrence then lasts that many calendar days (23 or 25 h across DST), not `duration`.
    ///   - excludedDays: day labels (in `dayCalendar`) of removed occurrences.
    ///   - calendar: the calendar the series steps in (`seriesCalendar(for:calendar:)`).
    ///   - dayCalendar: the calendar the labels (excluded days, the "until" day) are midnights of;
    ///     nil = `calendar`.
    public static func occurrenceStarts(
        start: Date,
        duration: TimeInterval,
        days: Int? = nil,
        recurrence: Recurrence,
        excludedDays: [Date] = [],
        in interval: DateInterval,
        calendar: Calendar,
        dayCalendar: Calendar? = nil
    ) -> [Date] {
        let labels = dayCalendar ?? calendar
        let excluded = Set(excludedDays.map { DayKey($0, in: labels) })
        let lastDay: DayKey? = if case .on(let day) = recurrence.end { DayKey(day, in: labels) } else { nil }
        let maxCount: Int? = if case .afterOccurrences(let n) = recurrence.end { max(0, n) } else { nil }
        // Anything starting before this can't overlap the interval (a calendar day is at most 25 h).
        let reach = days.map { TimeInterval($0) * 86_400 + 7_200 } ?? max(duration, 0)
        let earliest = interval.start.addingTimeInterval(-reach)

        var result: [Date] = []
        // Jump close to the interval instead of walking from the first occurrence.
        var (index, ordinal) = skipAhead(start: start, recurrence: recurrence, to: earliest, calendar: calendar)
        var guardCount = 0
        while guardCount < 10_000 {
            guardCount += 1
            if let maxCount, ordinal >= maxCount { break }
            guard let date = nthStep(start: start, frequency: recurrence.frequency, index: index, calendar: calendar) else {
                index += 1
                continue
            }
            if let lastDay, DayKey(date, in: calendar) > lastDay { break }
            if date >= interval.end { break }
            index += 1
            if recurrence.frequency == .weekdays, calendar.isWeekendDay(date) { continue }
            ordinal += 1
            if !excluded.isEmpty, excluded.contains(DayKey(date, in: calendar)) { continue }
            let end = days.flatMap { calendar.date(byAdding: .day, value: $0, to: date) } ?? date.addingTimeInterval(duration)
            let isZeroLength = days == nil && duration == 0
            if end > interval.start || (isZeroLength && date >= interval.start) {
                result.append(date)
            }
        }
        return result
    }

    /// Occurrences of `event` (a series master) overlapping `interval`, each with its own start/end.
    /// - Parameters:
    ///   - excludedDays: day labels in `calendar`.
    ///   - calendar: the device calendar (a timed series with a zone steps in that zone).
    public static func occurrences(
        of event: CalEvent,
        excludedDays: [Date] = [],
        in interval: DateInterval,
        calendar: Calendar
    ) -> [CalEvent] {
        guard let recurrence = event.recurrence else {
            // Zero-length events belong to the interval they start in.
            let overlaps = event.start < interval.end && (event.end > interval.start || (event.start == event.end && event.start >= interval.start))
            return overlaps ? [event] : []
        }
        let series = seriesCalendar(for: event, calendar: calendar)
        let duration = occurrenceDuration(of: event, calendar: series)
        return occurrenceStarts(
            start: event.start, duration: duration.seconds, days: duration.days, recurrence: recurrence,
            excludedDays: excludedDays, in: interval, calendar: series, dayCalendar: calendar
        ).map { s in
            var copy = event
            copy.start = s
            copy.end = duration.days.flatMap { series.date(byAdding: .day, value: $0, to: s) } ?? s.addingTimeInterval(duration.seconds)
            return copy
        }
    }

    /// Number of occurrences that start before the day labelled `day`. Used to split
    /// count-limited series.
    /// - Parameters:
    ///   - calendar: the series' calendar; `dayCalendar`: the label's (nil = `calendar`).
    public static func count(
        before day: Date, start: Date, recurrence: Recurrence, calendar: Calendar, dayCalendar: Calendar? = nil
    ) -> Int {
        let limit = DayKey(day, in: dayCalendar ?? calendar).midnight(in: calendar)
        guard start < limit else { return 0 }
        return occurrenceStarts(
            start: start, duration: 0, recurrence: Recurrence(recurrence.frequency, end: recurrence.end),
            in: DateInterval(start: start, end: limit), calendar: calendar, dayCalendar: dayCalendar
        ).count
    }

    // MARK: - Steps

    /// All-day events span whole calendar days (DST-proof; `seconds` is only a nominal
    /// days × 24 h); timed ones a fixed number of seconds.
    static func occurrenceDuration(of event: CalEvent, calendar: Calendar) -> (seconds: TimeInterval, days: Int?) {
        if event.isAllDay {
            let days = max(1, calendar.dateComponents([.day], from: calendar.startOfDay(for: event.start), to: calendar.startOfDay(for: event.end)).day ?? 1)
            return (TimeInterval(days) * 86_400, days)
        }
        return (event.end.timeIntervalSince(event.start), nil)
    }

    /// The index-th raw step of the series (for `.weekdays`, every calendar day; weekends are
    /// filtered by the caller). Nil when that step doesn't exist (e.g. 31 Feb).
    static func nthStep(start: Date, frequency: RecurrenceFrequency, index: Int, calendar: Calendar) -> Date? {
        switch frequency {
        case .daily, .weekdays:
            return calendar.date(byAdding: .day, value: index, to: start)
        case .weekly:
            return calendar.date(byAdding: .day, value: 7 * index, to: start)
        case .biweekly:
            return calendar.date(byAdding: .day, value: 14 * index, to: start)
        case .monthly:
            guard let date = calendar.date(byAdding: .month, value: index, to: start) else { return nil }
            // `byAdding: .month` clamps 31 Jan + 1 → 28 Feb; EventKit skips such months instead.
            return calendar.component(.day, from: date) == calendar.component(.day, from: start) ? date : nil
        }
    }

    /// Step index and occurrence ordinal to start walking from so the first produced date is at
    /// most one step before `target`.
    static func skipAhead(start: Date, recurrence: Recurrence, to target: Date, calendar: Calendar) -> (index: Int, ordinal: Int) {
        guard target > start else { return (0, 0) }
        switch recurrence.frequency {
        case .daily:
            let days = calendar.dateComponents([.day], from: start, to: target).day ?? 0
            let k = max(0, days - 1)
            return (k, k)
        case .weekly, .biweekly:
            let step = recurrence.frequency == .weekly ? 7 : 14
            let days = calendar.dateComponents([.day], from: start, to: target).day ?? 0
            let k = max(0, days / step - 1)
            return (k, k)
        case .weekdays:
            // Whole weeks hold exactly as many weekdays as a week does (5), whatever weekday the
            // series starts on, as long as we skip in multiples of 7 days.
            let days = calendar.dateComponents([.day], from: start, to: target).day ?? 0
            let weeks = max(0, days / 7 - 1)
            guard weeks > 0 else { return (0, 0) }
            return (weeks * 7, weeks * 5)
        case .monthly:
            let months = calendar.dateComponents([.month], from: start, to: target).month ?? 0
            let k = max(0, months - 1)
            guard k > 0 else { return (0, 0) }
            // Count how many of the skipped months actually had the day (31st etc.).
            let day = calendar.component(.day, from: start)
            let ordinal = day <= 28 ? k : (0..<k).filter { nthStep(start: start, frequency: .monthly, index: $0, calendar: calendar) != nil }.count
            return (k, ordinal)
        }
    }

}

/// A calendar date (era, year, month, day) as one comparable value.
struct DayKey: Hashable, Comparable, Sendable {
    let era: Int, value: Int

    /// The date `instant` falls on in `calendar`'s zone.
    init(_ instant: Date, in calendar: Calendar) {
        let p = calendar.dateComponents([.era, .year, .month, .day], from: instant)
        era = p.era ?? 1
        value = (p.year ?? 0) * 10_000 + (p.month ?? 0) * 100 + (p.day ?? 0)
    }

    static func < (a: DayKey, b: DayKey) -> Bool { (a.era, a.value) < (b.era, b.value) }

    /// The start of this date in `calendar`'s zone.
    func midnight(in calendar: Calendar) -> Date {
        let parts = DateComponents(era: era, year: value / 10_000, month: value / 100 % 100, day: value % 100)
        return calendar.date(from: parts).map { calendar.startOfDay(for: $0) } ?? .distantPast
    }
}

/// Moves between instants of a series and their day labels (see `RecurrenceExpander`).
struct SeriesDays {
    /// Where labels are midnights (the device's calendar).
    let device: Calendar
    /// Where the series steps (its own zone for a timed series).
    let series: Calendar

    init(_ event: CalEvent, device: Calendar) {
        self.device = device
        self.series = RecurrenceExpander.seriesCalendar(for: event, calendar: device)
    }

    /// The label of the occurrence starting at `instant`: its date in the series' zone.
    func label(_ instant: Date) -> Date { DayKey(instant, in: series).midnight(in: device) }

    /// Midnight, in the series' zone, of the date `label` names.
    func seriesMidnight(_ label: Date) -> Date { DayKey(label, in: device).midnight(in: series) }

    /// Calendar days from one label to another.
    func days(from a: Date, to b: Date) -> Int {
        device.dateComponents([.day], from: device.startOfDay(for: a), to: device.startOfDay(for: b)).day ?? 0
    }

    func label(_ label: Date, plus days: Int) -> Date {
        device.date(byAdding: .day, value: days, to: label).map { device.startOfDay(for: $0) } ?? label
    }
}

extension Calendar {
    /// "Weekdays" means Monday–Friday everywhere (the prototype's "Every weekday").
    func isWeekendDay(_ date: Date) -> Bool {
        let weekday = component(.weekday, from: date)
        return weekday == 1 || weekday == 7
    }
}
