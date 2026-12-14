import Foundation
import CalCore

/// This week's events per day from one `events(in:)` read (the week strip's beads and today's
/// schedule), instead of one store query per day. Same overlap rule and order as `events(on:)`
/// (`MonthData` does the same for a month).
public struct WeekEvents {
    public let days: [Date]
    private let bounds: [Date]
    private let buckets: [[CalEvent]]

    public init(days: [Date], clock: Clock, store: any CalendarStore) {
        self.days = days
        var bounds = days
        bounds.append(clock.day(days.last ?? clock.today, plus: 1))
        self.bounds = bounds
        self.buckets = DayBuckets.events(bounds: bounds, store: store)
    }

    /// The day's events, nil when `day` isn't in this week.
    public func events(on day: Date) -> [CalEvent]? {
        DayBuckets.index(of: day, in: bounds).map { buckets[$0] }
    }

    public static func index(of date: Date, in bounds: [Date]) -> Int? {
        DayBuckets.index(of: date, in: bounds)
    }
}
