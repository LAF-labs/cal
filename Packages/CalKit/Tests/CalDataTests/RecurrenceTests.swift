import Foundation
import Testing
import EventKit
@testable import CalData
import CalCore

@Suite("Recurrence expansion")
struct RecurrenceTests {
    @Test func weekdaysSkipWeekends() {
        // Mon 19 Jan 2026 09:00, every weekday.
        let starts = RecurrenceExpander.occurrenceStarts(
            start: at(19, 9), duration: 1800, recurrence: Recurrence(.weekdays),
            in: DateInterval(start: day(19), end: day(26)), calendar: cal
        )
        #expect(starts == [at(19, 9), at(20, 9), at(21, 9), at(22, 9), at(23, 9)])
    }

    @Test func monthlyOn31stSkipsShortMonths() {
        let starts = RecurrenceExpander.occurrenceStarts(
            start: at(31, 8), duration: 3600, recurrence: Recurrence(.monthly),
            in: DateInterval(start: day(1), end: day(1, month: 6)), calendar: cal
        )
        #expect(starts == [at(31, 8), at(31, 8, month: 3), at(31, 8, month: 5)])
    }

    @Test func endRules() {
        let count = RecurrenceExpander.occurrenceStarts(
            start: at(19, 9), duration: 3600, recurrence: Recurrence(.daily, end: .afterOccurrences(3)),
            in: DateInterval(start: day(1), end: day(1, month: 3)), calendar: cal
        )
        #expect(count == [at(19, 9), at(20, 9), at(21, 9)])

        let until = RecurrenceExpander.occurrenceStarts(
            start: at(5, 9), duration: 3600, recurrence: Recurrence(.weekly, end: .on(day(19))),
            in: DateInterval(start: day(1), end: day(1, month: 3)), calendar: cal
        )
        #expect(until == [at(5, 9), at(12, 9), at(19, 9)])
    }

    @Test func excludedDaysAreSkipped() {
        let starts = RecurrenceExpander.occurrenceStarts(
            start: at(19, 9), duration: 3600, recurrence: Recurrence(.daily),
            excludedDays: [day(20)], in: DateInterval(start: day(19), end: day(22)), calendar: cal
        )
        #expect(starts == [at(19, 9), at(21, 9)])
    }

    @Test func occurrenceOverlappingIntervalStartIsIncluded() {
        // 23:00–01:00 nightly; the 22nd's occurrence runs into the 23rd.
        let starts = RecurrenceExpander.occurrenceStarts(
            start: at(1, 23), duration: 7200, recurrence: Recurrence(.daily),
            in: DateInterval(start: day(23), end: day(24)), calendar: cal
        )
        #expect(starts == [at(22, 23), at(23, 23)])
    }

    /// The skip-ahead must give exactly what walking from the first occurrence gives.
    @Test(arguments: RecurrenceFrequency.allCases)
    func skipAheadMatchesNaiveWalk(_ frequency: RecurrenceFrequency) {
        let start = at(31, 10, month: 1, year: 2024)
        for end in [RecurrenceEnd.never, .afterOccurrences(400), .on(day(15, month: 3, year: 2026))] {
            let r = Recurrence(frequency, end: end)
            let window = DateInterval(start: day(1), end: day(1, month: 4))
            let fast = RecurrenceExpander.occurrenceStarts(start: start, duration: 3600, recurrence: r, in: window, calendar: cal)
            var naive: [Date] = []
            var ordinal = 0
            for i in 0..<2000 {
                guard let d = RecurrenceExpander.nthStep(start: start, frequency: frequency, index: i, calendar: cal) else { continue }
                if frequency == .weekdays, cal.isWeekendDay(d) { continue }
                if case .afterOccurrences(let n) = end, ordinal >= n { break }
                if case .on(let last) = end, cal.startOfDay(for: d) > last { break }
                ordinal += 1
                if d >= window.end { break }
                if d.addingTimeInterval(3600) > window.start { naive.append(d) }
            }
            #expect(fast == naive, "\(frequency) \(end)")
        }
    }

    @Test func dstKeepsWallClockTime() {
        var ny = Calendar(identifier: .gregorian)
        ny.timeZone = TimeZone(identifier: "America/New_York")!
        let start = ny.date(from: DateComponents(year: 2026, month: 3, day: 6, hour: 9))!
        let starts = RecurrenceExpander.occurrenceStarts(
            start: start, duration: 3600, recurrence: Recurrence(.daily),
            in: DateInterval(start: start, end: start.addingTimeInterval(86_400 * 4)), calendar: ny
        )
        // 8 Mar is the spring-forward day; every occurrence still starts at 9:00 local.
        #expect(starts.count == 5)
        #expect(starts.allSatisfy { ny.component(.hour, from: $0) == 9 })
    }

    @Test func allDayOccurrencesSpanWholeDays() {
        let birthday = CalEvent(title: "Birthday", start: day(25), end: day(26), isAllDay: true, categoryID: "home", recurrence: Recurrence(.monthly))
        let occ = RecurrenceExpander.occurrences(of: birthday, in: DateInterval(start: day(1, month: 2), end: day(1, month: 3)), calendar: cal)
        #expect(occ.count == 1)
        #expect(occ.first?.start == day(25, month: 2))
        #expect(occ.first?.end == day(26, month: 2))
        #expect(occ.first?.id == birthday.id)
    }
}

@Suite("Series edit scopes")
struct SeriesScopeTests {
    let master = StoredEvent(event: CalEvent(
        title: "Standup", start: at(19, 9), end: at(19, 9, 15), categoryID: "work", recurrence: Recurrence(.weekdays)
    ))

    @Test func eventKitSpanMapping() {
        #expect(EventKitSpanPlan(.thisEvent) == EventKitSpanPlan(span: .thisEvent, first: false))
        #expect(EventKitSpanPlan(.futureEvents) == EventKitSpanPlan(span: .futureEvents, first: false))
        #expect(EventKitSpanPlan(.allEvents) == EventKitSpanPlan(span: .futureEvents, first: true))
        #expect(ExternalSpan.thisEvent.ekSpan == .thisEvent)
        #expect(ExternalSpan.futureEvents.ekSpan == .futureEvents)
    }

    @Test func thisEventSplitsOffOneOccurrence() {
        var edited = master.event
        edited.start = at(21, 10)
        edited.end = at(21, 10, 30)
        let fixedID = UUID()
        let r = SeriesEditor.save(edited, master: master, scope: .thisEvent, occurrenceStart: at(21, 9), calendar: cal, newID: { fixedID })
        #expect(r.master?.excludedDays == [day(21)])
        #expect(r.master?.event.start == at(19, 9))
        #expect(r.created.count == 1)
        #expect(r.created[0].event.id == fixedID)
        #expect(r.created[0].event.recurrence == nil)
        #expect(r.created[0].event.start == at(21, 10))
    }

    @Test func futureEventsEndsSeriesAndStartsANewOne() {
        var edited = master.event
        edited.title = "Standup (new room)"
        edited.start = at(22, 9)
        edited.end = at(22, 9, 15)
        let r = SeriesEditor.save(edited, master: master, scope: .futureEvents, occurrenceStart: at(22, 9), calendar: cal)
        #expect(r.master?.event.recurrence == Recurrence(.weekdays, end: .on(day(21))))
        #expect(r.master?.event.title == "Standup")
        #expect(r.created.first?.event.title == "Standup (new room)")
        #expect(r.created.first?.event.recurrence == Recurrence(.weekdays))
        #expect(r.created.first?.event.start == at(22, 9))
    }

    @Test func futureEventsSplitsACountLimitedSeries() {
        var m = master
        m.event.recurrence = Recurrence(.weekdays, end: .afterOccurrences(10))
        var edited = m.event
        edited.start = at(22, 9)
        edited.end = at(22, 9, 15)
        let r = SeriesEditor.save(edited, master: m, scope: .futureEvents, occurrenceStart: at(22, 9), calendar: cal)
        // 19, 20, 21 stay in the old series; 7 left for the new one.
        #expect(r.master?.event.recurrence == Recurrence(.weekdays, end: .afterOccurrences(3)))
        #expect(r.created.first?.event.recurrence == Recurrence(.weekdays, end: .afterOccurrences(7)))
    }

    @Test func futureEventsFromFirstOccurrenceIsAll() {
        var edited = master.event
        edited.title = "Daily"
        let r = SeriesEditor.save(edited, master: master, scope: .futureEvents, occurrenceStart: at(19, 9), calendar: cal)
        #expect(r.created.isEmpty)
        #expect(r.master?.event.title == "Daily")
    }

    @Test func allEventsMovesTheSeriesByTheOccurrencesShift() {
        // Wednesday's occurrence moved to Thursday 11:00 → the series starts a day later at 11:00.
        var edited = master.event
        edited.start = at(22, 11)
        edited.end = at(22, 11, 30)
        let r = SeriesEditor.save(edited, master: master, scope: .allEvents, occurrenceStart: at(21, 9), calendar: cal)
        #expect(r.master?.event.start == at(20, 11))
        #expect(r.master?.event.end == at(20, 11, 30))
        #expect(r.master?.event.id == master.event.id)
    }

    @Test func deleteScopes() {
        #expect(SeriesEditor.delete(master: master, scope: .thisEvent, occurrenceStart: at(20, 9), calendar: cal).master?.excludedDays == [day(20)])
        #expect(SeriesEditor.delete(master: master, scope: .futureEvents, occurrenceStart: at(22, 9), calendar: cal).master?.event.recurrence == Recurrence(.weekdays, end: .on(day(21))))
        #expect(SeriesEditor.delete(master: master, scope: .futureEvents, occurrenceStart: at(19, 9), calendar: cal).master == nil)
        #expect(SeriesEditor.delete(master: master, scope: .allEvents, occurrenceStart: at(22, 9), calendar: cal).master == nil)
    }
}

extension EventKitSpanPlan {
    init(span: ExternalSpan, first: Bool) {
        self.init(.thisEvent)
        self.span = span
        self.targetsFirstOccurrence = first
    }
}
