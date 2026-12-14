import Testing
import SwiftUI
import UIKit
import CalCore
import CalDesign
@testable import FeatureCalendar

@MainActor @Observable final class CalendarSelectionModel {
    var day: Date
    init(_ day: Date) { self.day = day }
}

private struct CalendarHarness: View {
    @Bindable var model: CalendarSelectionModel
    var body: some View { CalendarView(selection: $model.day) }
}

/// Timings on the heavy seed (5,000 events, 2,000 tasks over three years). Prints `PERF` lines;
/// the query-count expectations guard against per-cell store queries coming back.
@MainActor @Suite(.serialized) struct CalendarPerfTests {
    let clock = Clock.preview
    let store = CountingStore(HeavySeed.store())

    private func host(_ model: CalendarSelectionModel) -> PerfHost<some View> {
        PerfHost(CalendarHarness(model: model)
            .environment(\.calendarStore, store)
            .environment(\.clock, clock)
            .environment(\.prefsStore, PrefsStore(.preview)))
    }

    @Test func openCalendar() {
        var queries = 0
        let ms = Perf.median(runs: 7) {
            store.queries = 0
            _ = host(CalendarSelectionModel(clock.today))
            queries = store.queries
        }
        print(Perf.line("calendar open (tab switch)", ms: ms, queries: queries))
        #expect(queries <= 12)
    }

    @Test func selectDayInMonth() {
        let model = CalendarSelectionModel(clock.today)
        let h = host(model)
        let days = (0..<10).map { clock.day(clock.today, plus: $0 % 2 == 0 ? 1 : -1) }
        var i = 0, queries = 0
        let ms = Perf.median(runs: 9) {
            store.queries = 0
            model.day = days[i % days.count]; i += 1
            h.layout()
            queries = store.queries
        }
        print(Perf.line("calendar select day", ms: ms, queries: queries))
        #expect(queries <= 12)
    }

    @Test func pageMonths() {
        let model = CalendarSelectionModel(clock.today)
        let h = host(model)
        var step = 0, queries = 0
        let ms = Perf.median(runs: 9) {
            store.queries = 0
            step += 1
            model.day = clock.month(clock.today, plus: step % 2 == 0 ? step : -step)
            h.layout()
            queries = store.queries
        }
        print(Perf.line("calendar page month", ms: ms, queries: queries))
        #expect(queries <= 12)
    }

    @Test func openCrowdedDay() {
        let model = CalendarSelectionModel(clock.today)
        let h = host(model)
        let busy = clock.day(clock.today, plus: 5)
        var flip = false, queries = 0
        let ms = Perf.median(runs: 9) {
            store.queries = 0
            flip.toggle()
            model.day = flip ? busy : clock.today
            h.layout()
            queries = store.queries
        }
        print(Perf.line("calendar open crowded day (40 events)", ms: ms, queries: queries))
        #expect(queries <= 12)
    }

    @Test func storeChangeWhileOpen() {
        let model = CalendarSelectionModel(clock.today)
        let h = host(model)
        let task = store.inner.tasks(on: clock.today).first ?? store.inner.tasks[0]
        var queries = 0
        let ms = Perf.median(runs: 9) {
            store.queries = 0
            _ = store.toggleDone(task)
            h.layout()
            queries = store.queries
        }
        print(Perf.line("calendar tick a task", ms: ms, queries: queries))
        #expect(queries <= 12)
    }
}

/// Where the remaining time goes (printed only).
@MainActor @Suite(.serialized) struct CalendarPerfBreakdown {
    @Test func components() {
        let clock = Clock.preview
        let store = HeavySeed.store()
        let month = clock.today
        let data = MonthData(month: month, clock: clock, store: store)
        print(Perf.line("· MonthData build", ms: Perf.median { _ = MonthData(month: month, clock: clock, store: store) }, queries: 2))
        print(Perf.line("· events(in: grid)", ms: Perf.median {
            _ = store.events(in: DateInterval(start: data.cells[0].day, end: clock.day(data.cells.last!.day, plus: 1)))
        }, queries: 1))
        let agenda = data.agenda(for: clock.today)!
        let sentence = PerfHost(DaySentence(agenda: agenda).environment(\.clock, clock).environment(\.calendarStore, store),
                                size: CGSize(width: 362, height: 200))
        print(Perf.line("· day sentence layout", ms: Perf.median {
            sentence.controller.rootView = DaySentence(agenda: agenda).environment(\.clock, clock).environment(\.calendarStore, store)
            sentence.layout()
        }, queries: 0))
        let grid = PerfHost(MonthGrid(data: data, selection: clock.today, scale: 1, onSelect: { _ in })
            .environment(\.clock, clock).environment(\.calendarStore, store), size: CGSize(width: 368, height: 360))
        var flip = false
        print(Perf.line("· month grid select", ms: Perf.median {
            flip.toggle()
            grid.controller.rootView = MonthGrid(data: data, selection: flip ? clock.day(clock.today, plus: 1) : clock.today,
                                                 scale: 1, onSelect: { _ in })
                .environment(\.clock, clock).environment(\.calendarStore, store)
            grid.layout()
        }, queries: 0))
    }
}
