import Foundation
import Observation
import Testing
import CalCore
@testable import FeatureEditor

/// Performance and bug pass: narrow observation, single writes, DST-safe times.
@MainActor
@Suite struct EditorPassTests {
    /// Whether reading `read` registers a dependency that `change` invalidates.
    private func invalidates(_ m: EditorModel, read: @escaping () -> Void, change: () -> Void) -> Bool {
        let fired = Flag()
        withObservationTracking(read, onChange: { fired.on = true })
        change()
        return fired.on
    }

    private nonisolated final class Flag: @unchecked Sendable { var on = false }

    private func newEvent() -> EditorModel {
        Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 9, minute: 0)))
    }

    // MARK: Observation

    @Test func typingLeavesPickerViewsAlone() {
        let m = newEvent()
        #expect(!invalidates(m, read: { _ = m.form.start }, change: { m.draft.setTitle("C") }))
        #expect(!invalidates(m, read: { _ = m.dateChip; _ = m.timeChip }, change: { m.draft.setTitle("Co") }))
        #expect(!invalidates(m, read: { _ = m.dayTrack }, change: { m.draft.setTitle("Cof") }))
        #expect(invalidates(m, read: { _ = m.title }, change: { m.draft.setTitle("Coff") }))
    }

    @Test func pickerEditsLeaveTheTitleFieldAlone() {
        let m = newEvent()
        m.draft.setTitle("Coffee")
        #expect(!invalidates(m, read: { _ = m.title; _ = m.kind }, change: { m.draft.setStart(10 * 60) }))
        #expect(!invalidates(m, read: { _ = m.title }, change: { m.draft.setDay(Fixture.day(2), clock: Fixture.clock) }))
        #expect(invalidates(m, read: { _ = m.form.start }, change: { m.draft.setStart(11 * 60) }))
        #expect(invalidates(m, read: { _ = m.kind }, change: { m.draft.convert(to: .task, clock: Fixture.clock, prefs: .preview) }))
    }

    /// ✓ and the dismissal guard only change when they flip, not on every keystroke.
    @Test func saveAndDirtyFlagsFlipOnce() {
        let m = newEvent()
        #expect(!m.canSave && !m.isDirty)
        #expect(invalidates(m, read: { _ = m.canSave }, change: { m.draft.setTitle("C") }))
        #expect(m.canSave && m.isDirty)
        #expect(!invalidates(m, read: { _ = m.canSave; _ = m.isDirty }, change: { m.draft.setTitle("Co") }))
        m.draft.setTitle("   ")
        #expect(!m.canSave && !m.isDirty)
    }

    @Test func flagsMatchTheirDefinition() throws {
        let store = InMemoryStore.preview()
        let e = try #require(store.events(on: Fixture.today).first { $0.recurrence == nil && !$0.isReadOnly && !$0.isAllDay })
        let m = Fixture.model(.edit(e.itemID), store: store)
        #expect(!m.canSave && !m.isDirty)
        m.draft.setStart(m.draft.start + 5)
        #expect(m.canSave && m.isDirty && m.hasChanges)
        m.draft.setStart(m.draft.start - 5)
        #expect(!m.canSave && !m.isDirty && !m.hasChanges)
        // Whitespace-only edits to the title aren't changes.
        m.draft.setTitle(e.title + "  ")
        #expect(!m.canSave && !m.isDirty)
    }

    // MARK: Single writes

    @Test func doubleTapOnSaveAddsOneEvent() {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.new(kind: .event, day: Fixture.day(3), time: DateComponents(hour: 9, minute: 0)), store: store)
        m.draft.setTitle("Dentist")
        let before = store.events(on: Fixture.day(3)).count
        guard case .saved = m.requestSave() else { Issue.record("not saved"); return }
        #expect(m.requestSave() == .nothing)
        #expect(m.commit(scope: nil) == nil)
        #expect(store.events(on: Fixture.day(3)).count == before + 1)
    }

    @Test func doubleTapOnDeleteDeletesOnce() throws {
        let store = InMemoryStore.preview()
        let e = try #require(store.events(on: Fixture.today).first { $0.recurrence == nil && !$0.isReadOnly })
        let m = Fixture.model(.edit(e.itemID), store: store)
        guard case .saved(let toast) = m.requestDelete() else { Issue.record("not deleted"); return }
        #expect(toast != nil)
        #expect(m.requestDelete() == .nothing)
        #expect(m.remove(scope: nil) == nil)
    }

    @Test func doubleTapOnAScopeButtonWritesOnce() throws {
        let store = InMemoryStore.preview()
        let base = Fixture.event("Team sync", in: store)
        var series = base
        series.recurrence = Recurrence(.weekly)
        store.save(series)
        let m = Fixture.model(.edit(series.itemID), store: store)
        m.draft.setStart(m.draft.start + 30)
        #expect(m.requestSave() == .askScope)
        _ = m.commit(scope: .allEvents)
        #expect(m.commit(scope: .allEvents) == nil)
        #expect(m.prompt == nil)
    }

    // MARK: DST

    private static let newYork = TimeZone(identifier: "America/New_York")!

    private func nyClock(_ y: Int, _ mo: Int, _ d: Int) -> Clock {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = Self.newYork
        let noon = cal.date(from: DateComponents(year: y, month: mo, day: d, hour: 12))!
        return Clock.fixed(at: noon, prefs: .preview, locale: Locale(identifier: "en_US"), timeZone: Self.newYork)
    }

    /// 1:00 → 3:00 on the spring-forward night is one hour long but reads 1:00–3:00.
    @Test func springForwardKeepsTheWallClockEnd() {
        let clock = nyClock(2026, 3, 8)
        let start = clock.date(on: clock.today, minutes: 60)
        let end = clock.date(on: clock.today, minutes: 180)
        #expect(end.timeIntervalSince(start) == 3600)
        let e = CalEvent(title: "Night shift", start: start, end: end, categoryID: CalCategory.workID)
        let d = EditorDraft(event: e, clock: clock, prefs: .preview)
        #expect(d.start == 60 && d.end == 180)
        let back = d.makeEvent(clock: clock, id: e.id)
        #expect(back.start == start && back.end == end)
    }

    /// 0:30 → 2:30 on the fall-back night is three hours long but reads 0:30–2:30.
    @Test func fallBackKeepsTheWallClockEnd() {
        let clock = nyClock(2026, 11, 1)
        let start = clock.date(on: clock.today, minutes: 30)
        let end = clock.date(on: clock.today, minutes: 150)
        #expect(end.timeIntervalSince(start) == 3 * 3600)
        let e = CalEvent(title: "Late train", start: start, end: end, categoryID: CalCategory.workID)
        let d = EditorDraft(event: e, clock: clock, prefs: .preview)
        #expect(d.start == 30 && d.end == 150)
        let back = d.makeEvent(clock: clock, id: e.id)
        #expect(back.start == start && back.end == end)
    }

    /// An event past midnight keeps its next-day end.
    @Test func overnightEventEndsTheNextDay() {
        let clock = Fixture.clock
        let start = clock.date(on: Fixture.today, minutes: 22 * 60)
        let end = clock.date(on: Fixture.day(1), minutes: 60)
        let e = CalEvent(title: "Night bus", start: start, end: end, categoryID: CalCategory.workID)
        let d = EditorDraft(event: e, clock: clock, prefs: .preview)
        #expect(d.start == 22 * 60 && d.end == 25 * 60 && d.endsNextDay)
    }

    // MARK: Icon search

    @Test func iconSearchFollowsTheLanguage() {
        L.use(Locale(identifier: "ko_KR"))
        #expect(IconCatalog.search("커")?.contains("cup") == true)
        L.use(Locale(identifier: "en_US"))
        // Same query, now English: the cached Korean result must not come back.
        #expect(IconCatalog.search("커")?.contains("cup") == false)
        #expect(IconCatalog.search("coff")?.contains("cup") == true)
    }

    // MARK: Day track

    @Test func dayTrackShowsTheClashingEvent() {
        let store = InMemoryStore.preview()
        let other = Fixture.event("Team sync", in: store)
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil), store: store)
        m.draft.setStart(Fixture.clock.minutesIntoDay(other.start))
        let start = Fixture.clock.minutesIntoDay(other.start)
        #expect(m.dayTrack?.bars.contains { !$0.isFresh && $0.start == start } == true)
    }
}

/// Korean copy from the localization audit: Someday sentences, today's list, the module title.
@MainActor
@Suite(.serialized) struct EditorKoreanCopyTests {
    private let ko = Clock.fixed(at: SampleData.previewNow, prefs: .preview, locale: Locale(identifier: "ko_KR"))

    @Test func somedayToastsNameTheList() throws {
        defer { L.use(Locale(identifier: "en_US")) }
        let store = InMemoryStore.preview()
        let m = EditorModel(request: .new(kind: .task, day: nil, time: nil), store: store, clock: ko, prefs: .preview)
        m.draft.setTitle("책 읽기")
        guard case .saved(let added?) = m.requestSave() else { Issue.record("no toast"); return }
        #expect(added.text == "언젠가 목록에 추가했어요")

        let t = try #require(store.somedayTasks.first { $0.title == "책 읽기" })
        var dated = t
        dated.dueDay = ko.today
        store.save(dated)
        let edit = EditorModel(request: .edit(t.itemID), store: store, clock: ko, prefs: .preview)
        edit.draft.toggleNoDate(clock: ko)
        #expect(edit.draft.day == nil)
        guard case .saved(let moved?) = edit.requestSave() else { Issue.record("no toast"); return }
        #expect(moved.text == "언젠가 목록으로 옮겼어요")
    }

    @Test func moduleTitleFollowsTheSheetLanguage() {
        defer { L.use(Locale(identifier: "en_US")) }
        L.use(Locale(identifier: "ko_KR"))
        #expect(FeatureEditorModule.title == "새 항목")
        L.use(Locale(identifier: "en_US"))
        #expect(FeatureEditorModule.title == "New item")
    }
}
