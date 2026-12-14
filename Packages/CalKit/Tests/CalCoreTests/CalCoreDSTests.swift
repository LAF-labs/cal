import Foundation
import Testing
@testable import CalCore

// Regression tests for docs/engine-qa-report.md DS-19 (d) and DS-21.

private func gregorian(_ zone: String) -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: zone)!
    return c
}

@Suite struct CalCoreDSTests {
    /// DS-21: one rule for a wall-clock time a DST change skips: it moves forward by the gap.
    @Test func skippedTimesMoveForwardByTheGap() throws {
        let ny = gregorian("America/New_York")
        let springForward = ny.date(from: DateComponents(year: 2026, month: 3, day: 8))!
        let t = ny.wallClock(hour: 2, minute: 30, on: springForward)
        #expect(ny.dateComponents([.hour, .minute], from: t) == DateComponents(hour: 3, minute: 30))

        // Tasks and series resolve it the same way.
        let task = CalTask(title: "Due", dueDay: springForward, dueTime: DateComponents(hour: 2, minute: 30), categoryID: "work")
        #expect(task.dueDate(in: ny) == t)
        let clock = Clock.fixed(at: springForward, timeZone: ny.timeZone)
        #expect(clock.date(on: springForward, minutes: 150) == t)

        // A repeated time (fall back) takes its first occurrence.
        let fallBack = ny.date(from: DateComponents(year: 2026, month: 11, day: 1))!
        let r = ny.wallClock(hour: 1, minute: 30, on: fallBack)
        #expect(ny.timeZone.daylightSavingTimeOffset(for: r) > 0)

        // Santiago changes at midnight: 0:30 on that day is 1:30.
        let santiago = gregorian("America/Santiago")
        let start = santiago.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let gapDay = try #require((0..<366).lazy
            .map { santiago.date(byAdding: .day, value: $0, to: start)! }
            .first { santiago.component(.hour, from: santiago.startOfDay(for: $0)) == 1 })
        let s = santiago.wallClock(hour: 0, minute: 30, on: gapDay)
        #expect(santiago.dateComponents([.hour, .minute], from: s) == DateComponents(hour: 1, minute: 30))
        #expect(santiago.isDate(s, inSameDayAs: gapDay))
    }

    /// DS-19 (d): the 12-hour pattern is cached and still follows the locale.
    @Test func twelveHourTimesUseTheLocalesPattern() {
        let date = gregorian("UTC").date(from: DateComponents(year: 2026, month: 1, day: 23, hour: 15, minute: 5))!
        for id in ["en_US", "ko_KR", "ja_JP"] {
            var cal = gregorian("UTC")
            cal.locale = Locale(identifier: id)
            let f = CalFormatter(calendar: cal, locale: Locale(identifier: id), hour24: false)
            let first = f.time(date)
            #expect(first == f.time(date), "\(id)")
            #expect(first.contains("3"), "\(id): \(first)")
            #expect(!first.contains("15"), "\(id): \(first)")
        }
    }
}
