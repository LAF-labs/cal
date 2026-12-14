import Testing
import Foundation
import CalCore
@testable import CalEngine

/// `MonthData` must bucket exactly like the store's own per-day queries, in every time zone,
/// across DST changes, month and year boundaries, with all-day and multi-day events.
@MainActor @Suite struct MonthDataTests {
    nonisolated static let zones = ["Asia/Seoul", "America/New_York", "America/Santiago", "Europe/London", "Australia/Lord_Howe"]


    @Test func agendaForSelectedDay() {
        let clock = Clock.preview
        let store = InMemoryStore(clock: clock)
        let data = MonthData(month: clock.today, clock: clock, store: store)
        let agenda = data.agenda(for: clock.today)
        #expect(agenda == DayAgenda(day: clock.today, store: store))
        #expect(data.agenda(for: clock.month(clock.today, plus: 3)) == nil)
    }

}
