import Foundation
import CalCore

extension CalFormatter {
    /// An event's time line: "9:00 – 9:45 AM", or with dates when it ends on a later day
    /// ("Dec 7, 9:00 AM – Dec 9, 5:00 PM" · "12월 7일 오전 9:00 – 12월 9일 오후 5:00"), so a
    /// multi-day or overnight event doesn't read as today's hours (QA TC-3). Ending at midnight
    /// counts as the same day. Used on Today and in Calendar.
    public func eventRange(_ event: CalEvent) -> String {
        let lastMoment = max(event.start, event.end.addingTimeInterval(-1))
        guard !calendar.isDate(event.start, inSameDayAs: lastMoment) else {
            return timeRange(event.start, event.end)
        }
        return strings("range.dateTime", dayMonth(event.start), time(event.start)) + " – "
            + strings("range.dateTime", dayMonth(event.end), time(event.end))
    }
}

extension CalEvent {
    /// Unique per occurrence: occurrences of one series share `id` (same key as `BeadMark.event`).
    /// Key list rows by this (QA TC-2).
    public var occurrenceKey: String { id.uuidString + "\(start.timeIntervalSince1970)" }
}

/// Day buckets over consecutive days from one `events(in:)` read: the store's overlap rule
/// (`start < dayEnd && end > dayStart`) with each day's own boundaries, so multi-day events land on
/// every day they touch and DST days (23/25 h) bucket the same as `events(on:)`. Order is kept from
/// `events(in:)` (already `CalSort.events`).
enum DayBuckets {
    /// `bounds` = start of each day plus the end of the last (days + 1 values).
    @MainActor
    static func events(bounds: [Date], store: any CalendarStore) -> [[CalEvent]] {
        let count = max(0, bounds.count - 1)
        var buckets = Array(repeating: [CalEvent](), count: count)
        if let first = bounds.first, let last = bounds.last, first < last {
            for event in store.events(in: DateInterval(start: first, end: last)) {
                var i = index(of: event.start, in: bounds) ?? 0
                while i < count, bounds[i] < event.end {
                    if event.start < bounds[i + 1] { buckets[i].append(event) }
                    i += 1
                }
            }
        }
        return buckets
    }

    /// Binary search over the day boundaries; nil outside them.
    static func index(of date: Date, in bounds: [Date]) -> Int? {
        guard let first = bounds.first, let last = bounds.last, date >= first, date < last else { return nil }
        var lo = 0, hi = bounds.count - 1 // invariant: bounds[lo] <= date < bounds[hi]
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if bounds[mid] <= date { lo = mid } else { hi = mid }
        }
        return lo
    }
}
