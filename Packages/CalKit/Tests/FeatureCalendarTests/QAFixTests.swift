import Foundation
import Testing
import CalCore
@testable import FeatureCalendar

/// Regression tests for docs/qa-report.md TC-2 and TC-3 (Calendar side).
@Suite struct CalendarQAFixTests {
    let clock = Clock.preview

    /// TC-2: the agenda keys rows by occurrence, so two occurrences of one series on a day
    /// (a daily 22:00–06:00 event) are two rows.
    @Test func agendaRowKeysAreUniquePerOccurrence() {
        let id = UUID(), today = clock.today
        let a = CalEvent(id: id, title: "Night shift", start: clock.date(on: clock.day(today, plus: -1), minutes: 1320),
                         end: clock.date(on: today, minutes: 360), categoryID: CalCategory.workID)
        let b = CalEvent(id: id, title: "Night shift", start: clock.date(on: today, minutes: 1320),
                         end: clock.date(on: clock.day(today, plus: 1), minutes: 360), categoryID: CalCategory.workID)
        #expect(Set([a, b].map(\.occurrenceKey)).count == 2)
    }

    /// TC-3: a multi-day event's meta line carries its dates, not just "9:00 AM – 5:00 PM".
    @Test func multiDayMetaShowsDates() {
        let today = clock.today
        let conf = CalEvent(title: "Conference", start: clock.date(on: clock.day(today, plus: -1), minutes: 540),
                            end: clock.date(on: clock.day(today, plus: 1), minutes: 1020), categoryID: CalCategory.workID)
        let f = clock.format
        #expect(f.eventRange(conf) == f.dayMonth(conf.start) + ", " + f.time(conf.start) + " – "
                + f.dayMonth(conf.end) + ", " + f.time(conf.end))
        let sync = CalEvent(title: "Sync", start: clock.date(on: today, minutes: 540),
                            end: clock.date(on: today, minutes: 585), categoryID: CalCategory.workID)
        #expect(f.eventRange(sync) == f.timeRange(sync.start, sync.end))
        let ko = Clock.previewKorean.format
        #expect(ko.eventRange(conf) == ko.dayMonth(conf.start) + " " + ko.time(conf.start) + " – "
                + ko.dayMonth(conf.end) + " " + ko.time(conf.end))
    }
}
