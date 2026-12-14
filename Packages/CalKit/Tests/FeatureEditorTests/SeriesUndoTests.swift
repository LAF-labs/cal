import Foundation
import Observation
import Testing
import CalCore
@testable import FeatureEditor

/// Forwards to an InMemoryStore and records scoped writes and series undos.
@MainActor
@Observable
final class SeriesSpyStore: CalendarStore {
    let base = InMemoryStore.preview()
    var seriesUndoResult = true
    private(set) var seriesUndoCalls = 0
    private(set) var scopedSaves: [RecurrenceScope] = []
    private(set) var scopedDeletes: [RecurrenceScope] = []
    private(set) var plainSaves = 0
    /// Every event handed to plain `save`, in order.
    private(set) var savedEvents: [CalEvent] = []

    var categories: [CalCategory] { base.categories }
    var tasks: [CalTask] { base.tasks }
    var somedayTasks: [CalTask] { base.somedayTasks }
    func events(in interval: DateInterval) -> [CalEvent] { base.events(in: interval) }
    func events(on day: Date) -> [CalEvent] { base.events(on: day) }
    func tasks(on day: Date) -> [CalTask] { base.tasks(on: day) }
    func overdueTasks(today: Date) -> [CalTask] { base.overdueTasks(today: today) }
    func event(id: UUID) -> CalEvent? { base.event(id: id) }
    func task(id: UUID) -> CalTask? { base.task(id: id) }
    func save(_ event: CalEvent) -> CalEvent? { plainSaves += 1; savedEvents.append(event); return base.save(event) }
    func save(_ task: CalTask) -> CalTask? { base.save(task) }
    func delete(_ event: CalEvent) -> CalEvent? { base.delete(event) }
    func delete(_ task: CalTask) -> CalTask? { base.delete(task) }
    func toggleDone(_ task: CalTask) -> CalTask { base.toggleDone(task) }
    func save(_ category: CalCategory) -> CalCategory? { base.save(category) }
    func delete(_ category: CalCategory) -> CalCategory? { base.delete(category) }
    func save(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent? {
        scopedSaves.append(scope); return base.save(event)
    }
    func delete(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent? {
        scopedDeletes.append(scope); return base.delete(event)
    }
    func undoLastSeriesEdit() -> Bool { seriesUndoCalls += 1; return seriesUndoResult }
    /// Pretends every event repeats daily: the occurrence is the stored event moved to `start`.
    func occurrence(id: UUID, start: Date) -> CalEvent? {
        guard var e = base.event(id: id) else { return nil }
        let length = e.duration
        e.start = start
        e.end = start.addingTimeInterval(length)
        return e
    }
}

@MainActor
@Suite struct SeriesUndoTests {
    func sync(_ store: SeriesSpyStore) -> CalEvent { Fixture.event("Team sync", in: store) }

    /// EL-3: a scoped Undo hands the store back exactly the value its write returned (the store
    /// restores that series by identity) and never asks for "the last series edit", which may be
    /// another series by then.
    @Test func scopedDeleteUndoSavesBackItsOwnSeries() throws {
        let store = SeriesSpyStore()
        let e = sync(store)
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        #expect(m.requestDelete() == .askScope)
        let before = try #require(store.event(id: e.id))
        let toast = try #require(m.remove(scope: .thisEvent))
        #expect(store.scopedDeletes == [.thisEvent])
        toast.action?()
        #expect(store.seriesUndoCalls == 0)
        #expect(store.savedEvents.last == before)
        #expect(store.event(id: e.id) != nil)
    }

    @Test func scopedMoveUndoSavesBackItsOwnSeries() throws {
        let store = SeriesSpyStore()
        let e = sync(store)
        let before = try #require(store.event(id: e.id))
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        m.draft.setDay(Fixture.day(3), clock: Fixture.clock)
        #expect(m.requestSave() == .askScope)
        let toast = try #require(m.commit(scope: .futureEvents))
        #expect(store.scopedSaves == [.futureEvents])
        toast.action?()
        #expect(store.seriesUndoCalls == 0)
        #expect(store.savedEvents.last == before)
    }

    /// EL-3, second path: two series edited back to back; the first toast's Undo reverts the
    /// first series, whatever was edited after it.
    @Test func undoTargetsTheToastsSeries() throws {
        let store = SeriesSpyStore()
        let sync = sync(store)
        let other = try #require(store.events(on: Fixture.day(1)).first)
        let syncBefore = try #require(store.event(id: sync.id))
        let a = EditorModel(request: .edit(sync.itemID, occurrenceStart: sync.start), store: store, clock: Fixture.clock, prefs: .preview)
        a.draft.setDay(Fixture.day(3), clock: Fixture.clock)
        let toast = try #require(a.commit(scope: .futureEvents))
        let b = EditorModel(request: .edit(other.itemID, occurrenceStart: other.start), store: store, clock: Fixture.clock, prefs: .preview)
        b.draft.setTitle("Edited")
        _ = b.commit(scope: .allEvents)
        toast.action?()
        #expect(store.savedEvents.last?.id == sync.id)
        #expect(store.savedEvents.last == syncBefore)
        #expect(store.event(id: other.id)?.title == "Edited")
    }

    @Test func plainEditsNeverTouchSeriesUndo() throws {
        let store = SeriesSpyStore()
        let market = store.events(on: Fixture.day(1)).first { $0.title == "Farmers market" }!
        let m = EditorModel(request: .edit(market.itemID), store: store, clock: Fixture.clock, prefs: .preview)
        let toast = try #require(m.remove(scope: nil))
        toast.action?()
        #expect(store.seriesUndoCalls == 0)
        #expect(store.event(id: market.id) != nil)

        let t = try #require(store.tasks(on: Fixture.today).first)
        let tm = EditorModel(request: .edit(t.itemID), store: store, clock: Fixture.clock, prefs: .preview)
        tm.draft.setDay(Fixture.day(1), clock: Fixture.clock)
        guard case let .saved(moveToast?) = tm.requestSave() else { Issue.record("no toast"); return }
        moveToast.action?()
        #expect(store.seriesUndoCalls == 0)
    }

    @Test func editOpensOnTappedOccurrence() {
        let store = SeriesSpyStore()
        let e = sync(store)
        let later = Fixture.clock.day(e.start, plus: 3).addingTimeInterval(9 * 3600)
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: later), store: store, clock: Fixture.clock, prefs: .preview)
        #expect(m.draft.day == Fixture.day(3))
        #expect(m.draft.start == 9 * 60)
        #expect(m.draft.length == 45)
        // Without an occurrence the stored event loads as before.
        let plain = EditorModel(request: .edit(e.itemID), store: store, clock: Fixture.clock, prefs: .preview)
        #expect(plain.draft.day == Fixture.today)
    }
}
