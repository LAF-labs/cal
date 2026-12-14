import Foundation
import Testing
import SwiftData
import CalCore
@testable import CalData

/// The read index and range cache are updated in place by writes. After any mix of writes, a
/// read must give exactly what a store freshly loaded from the same database gives.
@MainActor
@Suite("Index consistency", .serialized)
struct IndexConsistencyTests {
    typealias LCG = ScaleTests.LCG

    static func fresh(_ store: LiveStore) -> LiveStore {
        LiveStore(container: store.container, clock: store.clock, defaults: UserDefaults(suiteName: "CalDataFresh-\(UUID().uuidString)")!)
    }

    static func probes(_ rng: inout LCG) -> [DateInterval] {
        (0..<6).map { _ in
            let start = cal.date(byAdding: .hour, value: rng.next(730 * 24), to: day(1, year: 2025))!
            return DateInterval(start: start, duration: TimeInterval(1 + rng.next(24 * 40)) * 3_600)
        } + [DateInterval(start: day(1), end: day(1, month: 2)), DateInterval(start: day(23), end: day(24))]
    }

    func expectSame(_ store: LiveStore, _ intervals: [DateInterval], _ note: String) {
        let truth = Self.fresh(store)
        #expect(store.appEvents == truth.appEvents, "appEvents after \(note)")
        for interval in intervals {
            let got = store.events(in: interval)
            let want = truth.events(in: interval)
            #expect(got == want, "events in \(interval) after \(note)")
            // A second read comes from the cache and must not differ.
            #expect(store.events(in: interval) == got)
        }
    }

    @Test func randomWritesKeepReadsExact() throws {
        let store = try ScaleTests.populated(events: 600, tasks: 50)
        var rng = LCG(state: 11)
        var probes = Self.probes(&rng)
        // Warm the index and the cache first, so writes have something to keep up to date.
        for p in probes { _ = store.events(in: p) }
        for step in 0..<80 {
            let events = store.appEvents
            let pick = events[rng.next(events.count)]
            let note: String
            switch rng.next(9) {
            case 0:
                let start = cal.date(byAdding: .minute, value: rng.next(730 * 96) * 15, to: day(1, year: 2025))!
                store.save(CalEvent(title: "New \(step)", start: start, end: start.addingTimeInterval(TimeInterval(rng.next(4)) * 1_800), categoryID: "work"))
                note = "add"
            case 1:
                var moved = pick
                let shift = TimeInterval(rng.next(400) - 200) * 3_600
                moved.start += shift
                moved.end += shift
                store.save(moved, scope: .allEvents, occurrenceStart: pick.start)
                note = "move"
            case 2:
                store.delete(pick)
                note = "delete"
            case 3:
                var series = pick
                series.recurrence = Recurrence(RecurrenceFrequency.allCases[rng.next(RecurrenceFrequency.allCases.count)])
                store.save(series, scope: .allEvents, occurrenceStart: pick.start)
                note = "make series"
            case 4, 5:
                guard let series = events.filter({ $0.recurrence != nil }).randomElement(using: &rng) else { continue }
                let occ = RecurrenceExpander.occurrences(of: series, in: DateInterval(start: series.start, duration: 90 * 86_400), calendar: cal)
                guard let o = occ.randomElement(using: &rng) else { continue }
                let scope = RecurrenceScope.allCases[rng.next(3)]
                if rng.next(2) == 0 {
                    var edit = o
                    edit.title += "*"
                    edit.start += 1_800
                    edit.end += 1_800
                    store.save(edit, scope: scope, occurrenceStart: o.start)
                    note = "series edit \(scope)"
                } else {
                    store.delete(o, scope: scope, occurrenceStart: o.start)
                    note = "series delete \(scope)"
                }
            case 6:
                _ = store.undoLastSeriesEdit()
                note = "undo"
            case 7:
                var e = pick
                e.isAllDay.toggle()
                if e.isAllDay {
                    e.start = cal.startOfDay(for: e.start)
                    e.end = cal.date(byAdding: .day, value: 1 + rng.next(3), to: e.start)!
                }
                store.save(e, scope: .allEvents, occurrenceStart: pick.start)
                note = "all-day toggle"
            default:
                var e = pick
                e.categoryID = ["work", "home", "personal"][rng.next(3)]
                store.save(e, scope: .allEvents, occurrenceStart: pick.start)
                note = "recategorise"
            }
            if step % 8 == 0 { probes = Self.probes(&rng) }
            expectSame(store, probes, "step \(step): \(note)")
        }
    }

    @Test func categoryDeleteAndClockChangeRefreshReads() throws {
        let store = try ScaleTests.populated(events: 300, tasks: 20)
        var rng = LCG(state: 3)
        let probes = Self.probes(&rng)
        for p in probes { _ = store.events(in: p) }
        let work = try #require(store.categories.first { $0.id == "work" })
        let target = try #require(store.categories.first { $0.id != "work" }).id
        #expect(store.deleteCategory(work, moveItemsTo: target) != nil)
        #expect(probes.allSatisfy { store.events(in: $0).allSatisfy { $0.categoryID != "work" } })
        expectSame(store, probes, "category delete")

        var tokyo = store.clock
        tokyo.calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        store.clock = tokyo
        expectSame(store, probes, "time-zone change")
    }

    @Test func remoteChangeIsPickedUpOffTheMainActor() async throws {
        let store = try ScaleTests.populated(events: 200, tasks: 20)
        let month = DateInterval(start: day(1), end: day(1, month: 2))
        let before = store.events(in: month)
        // Another device's edit arrives through CloudKit (a second context on the same store).
        let other = ModelContext(store.container)
        let r = EventRecord(id: UUID())
        r.apply(StoredEvent(event: CalEvent(title: "From iPad", start: at(23, 9), end: at(23, 10), categoryID: "work")), now: at(23, 8), calendar: cal)
        other.insert(r)
        try other.save()
        NotificationCenter.default.post(name: .NSPersistentStoreRemoteChange, object: nil)
        for _ in 0..<40 where store.events(in: month).count == before.count {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(store.events(in: month).contains { $0.title == "From iPad" })
        #expect(store.events(in: month).count == before.count + 1)
    }
}

extension ScaleTests.LCG: RandomNumberGenerator {
    mutating func next() -> UInt64 { UInt64(next(Int.max)) &* 2 &+ UInt64(next(2)) }
}
