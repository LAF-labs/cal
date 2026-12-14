import Testing
import Foundation
import CalCore
@testable import FeatureCalendar

/// `MonthData` must bucket exactly like the store's own per-day queries, in every time zone,
/// across DST changes, month and year boundaries, with all-day and multi-day events.
@MainActor @Suite struct MonthDataTests {
    nonisolated static let zones = ["Asia/Seoul", "America/New_York", "America/Santiago", "Europe/London", "Australia/Lord_Howe"]

    @Test(arguments: zones, [1, 2])
    func bucketsMatchPerDayQueries(zone: String, weekStart: Int) throws {
        var prefs = Prefs.preview
        prefs.weekStart = weekStart
        let tz = try #require(TimeZone(identifier: zone))
        let clock = Clock.fixed(at: SampleData.previewNow, prefs: prefs, timeZone: tz)
        let store = HeavySeed.store(clock: clock)
        // Year boundary, both DST changes (north and south), a short February.
        let months = [(2025, 12), (2026, 1), (2026, 2), (2026, 3), (2026, 4), (2026, 9), (2026, 10), (2026, 11)]
        for (y, m) in months {
            let month = try #require(clock.calendar.date(from: DateComponents(year: y, month: m, day: 1)))
            let data = MonthData(month: month, clock: clock, store: store)
            #expect(data.cells.count % 7 == 0)
            for (i, cell) in data.cells.enumerated() {
                #expect(data.events(at: i).map(\.id) == store.events(on: cell.day).map(\.id), "\(zone) \(y)-\(m) cell \(i)")
                #expect(data.tasks(at: i).map(\.id) == store.tasks(on: cell.day).map(\.id), "\(zone) \(y)-\(m) cell \(i)")
                #expect(data.index(of: cell.day) == i)
                #expect(data.index(of: cell.day.addingTimeInterval(60 * 60 * 12)) == i)
            }
            #expect(data.busyDays == data.cells.filter { $0.isInMonth && store.eventsOrTasksExist(on: $0.day) }.map(\.day))
        }
    }

    @Test func agendaForSelectedDay() {
        let clock = Clock.preview
        let store = InMemoryStore(clock: clock)
        let data = MonthData(month: clock.today, clock: clock, store: store)
        let agenda = data.agenda(for: clock.today)
        #expect(agenda == DayAgenda(day: clock.today, store: store))
        #expect(data.agenda(for: clock.month(clock.today, plus: 3)) == nil)
    }

    @Test func pickerYearsAreBounded() {
        #expect(MonthPicker.years.contains(2026))
        #expect(MonthPicker.years.lowerBound >= 1900 && MonthPicker.years.upperBound <= 2300)
    }
}
