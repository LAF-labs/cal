import Testing
import SwiftUI
import UIKit
import CalCore
import CalDesign
@testable import FeatureToday

@MainActor @Observable final class NowModel {
    var now: Date
    init(_ now: Date) { self.now = now }
}

private struct TodayHarness: View {
    var model: NowModel
    var body: some View { TodayContent(now: model.now) }
}

/// Timings on the heavy seed (5,000 events, 2,000 tasks over three years). Prints `PERF` lines.
@MainActor @Suite(.serialized) struct TodayPerfTests {
    let clock = Clock.preview
    let store = CountingStore(HeavySeed.store())

    private func env<V: View>(_ v: V) -> some View {
        v.environment(\.calendarStore, store)
            .environment(\.clock, clock)
            .environment(\.prefsStore, PrefsStore(.preview))
    }

    @Test func openToday() {
        var queries = 0
        let ms = Perf.median(runs: 7) {
            store.queries = 0
            _ = PerfHost(env(TodayView()))
            queries = store.queries
        }
        print(Perf.line("today open (tab switch)", ms: ms, queries: queries))
        #expect(queries <= 8)
    }

    @Test func minuteTick() {
        let model = NowModel(clock.now())
        let h = PerfHost(env(TodayHarness(model: model)))
        var queries = 0
        let ms = Perf.median(runs: 9) {
            store.queries = 0
            model.now = model.now.addingTimeInterval(60)
            h.layout()
            queries = store.queries
        }
        print(Perf.line("today minute tick", ms: ms, queries: queries))
        #expect(queries <= 8)
    }

    @Test func tickTask() {
        let h = PerfHost(env(TodayHarness(model: NowModel(clock.now()))))
        let task = store.inner.tasks(on: clock.today).first ?? store.inner.tasks[0]
        var queries = 0
        let ms = Perf.median(runs: 9) {
            store.queries = 0
            _ = store.toggleDone(task)
            h.layout()
            queries = store.queries
        }
        print(Perf.line("today tick a task", ms: ms, queries: queries))
        #expect(queries <= 8)
    }
}
