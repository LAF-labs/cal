import Foundation
import SwiftUI
import Testing
import CalCore
@testable import FeatureEditor

/// The Repeat chip and panel (QA E-2): rule ↔ `Recurrence` mapping, the chip's words, and how a
/// rule change on a stored series goes through the scope prompt.
@MainActor
@Suite(.serialized) struct EditorRepeatTests {
    private func newEvent(_ store: InMemoryStore = .preview(), clock: Clock = Fixture.clock) -> EditorModel {
        EditorModel(request: .new(kind: .event, day: clock.day(clock.today, plus: 2), time: DateComponents(hour: 10, minute: 0)),
                    store: store, clock: clock, prefs: .preview)
    }

    @Test func everyFrequencyMapsToRecurrence() {
        let m = newEvent()
        #expect(m.form.recurrence == nil)
        #expect(m.repeatChip == "Doesn’t repeat")
        let expected: [(RecurrenceFrequency?, String)] = [
            (.daily, "Daily"), (.weekdays, "Weekdays"), (.weekly, "Weekly"),
            (.biweekly, "Every 2 weeks"), (.monthly, "Monthly"), (nil, "Doesn’t repeat"),
        ]
        for (frequency, chip) in expected {
            m.draft.setRepeat(frequency)
            #expect(m.draft.makeEvent(clock: Fixture.clock, id: UUID()).recurrence == frequency.map { Recurrence($0) })
            #expect(m.repeatChip == chip)
        }
        #expect(EditorModel.repeatOptions == [nil, .daily, .weekdays, .weekly, .biweekly, .monthly])
    }

    @Test func endRulesMapAndClamp() {
        let m = newEvent()
        m.draft.setRepeat(.weekly)
        m.draft.setRepeatEnd(.afterOccurrences(10), clock: Fixture.clock)
        #expect(m.form.recurrence == Recurrence(.weekly, end: .afterOccurrences(10)))
        #expect(m.repeatChip == "Weekly · 10 times")
        m.draft.setRepeatEnd(.afterOccurrences(1), clock: Fixture.clock)
        #expect(m.repeatChip == "Weekly · 1 time")
        m.draft.setRepeatEnd(.afterOccurrences(0), clock: Fixture.clock)
        #expect(m.form.recurrence?.end == .afterOccurrences(1))
        m.draft.setRepeatEnd(.afterOccurrences(5_000), clock: Fixture.clock)
        #expect(m.form.recurrence?.end == .afterOccurrences(EditorDraft.maxRepeatCount))

        // A last day before the event's own day becomes that day.
        m.draft.setRepeatEnd(.on(Fixture.day(-3)), clock: Fixture.clock)
        #expect(m.form.recurrence?.end == .on(Fixture.day(2)))
        let last = Fixture.clock.day(Fixture.today, plus: 30)
        m.draft.setRepeatEnd(.on(last.addingTimeInterval(3_600)), clock: Fixture.clock)
        #expect(m.form.recurrence?.end == .on(last))
        #expect(m.repeatChip == "Weekly · until " + m.repeatEndDay(last))
        #expect(m.repeatEndDay(Fixture.clock.date(on: Fixture.today, minutes: 0)).contains("2026") == false)
        #expect(m.repeatEndDay(Fixture.clock.calendar.date(byAdding: .year, value: 1, to: Fixture.today)!).contains("2027"))

        // Changing how often keeps the end; "never" drops the whole rule.
        m.draft.setRepeat(.monthly)
        #expect(m.form.recurrence == Recurrence(.monthly, end: .on(last)))
        m.draft.setRepeatEnd(.never, clock: Fixture.clock)
        #expect(m.form.recurrence == Recurrence(.monthly))
        m.draft.setRepeat(nil)
        #expect(m.form.recurrence == nil)
        // No rule: an end means nothing.
        m.draft.setRepeatEnd(.afterOccurrences(3), clock: Fixture.clock)
        #expect(m.form.recurrence == nil)
    }

    @Test func defaultEndDayIsAMonthOnOrSixForMonthly() {
        let m = newEvent()
        m.draft.setRepeat(.weekly)
        let cal = Fixture.clock.calendar
        #expect(m.form.defaultRepeatEndDay(clock: Fixture.clock) == cal.date(byAdding: .month, value: 1, to: Fixture.day(2)))
        m.draft.setRepeat(.monthly)
        #expect(m.form.defaultRepeatEndDay(clock: Fixture.clock) == cal.date(byAdding: .month, value: 6, to: Fixture.day(2)))
    }

    @Test func newRepeatingEventSavesItsRule() throws {
        let store = InMemoryStore.preview()
        let m = newEvent(store)
        m.draft.setTitle("Piano")
        m.draft.setRepeat(.biweekly)
        m.draft.setRepeatEnd(.afterOccurrences(6), clock: Fixture.clock)
        #expect(m.requestSave() != .askScope) // new: nothing to scope
        let saved = try #require(store.events(in: DateInterval(start: Fixture.day(2), end: Fixture.day(3))).first { $0.title == "Piano" })
        #expect(saved.recurrence == Recurrence(.biweekly, end: .afterOccurrences(6)))
    }

    @Test func openingASeriesShowsItsRule() throws {
        let store = SeriesSpyStore()
        let e = Fixture.event("Team sync", in: store)
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        #expect(m.form.recurrence == Recurrence(.weekdays))
        #expect(m.repeatChip == "Weekdays")
        #expect(m.isDirty == false)
        #expect(m.repeatRuleChanged == false)
    }

    @Test func changingASeriesRuleAsksScopeWithoutThisEventOnly() throws {
        let store = SeriesSpyStore()
        let e = Fixture.event("Team sync", in: store)
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        m.draft.setRepeat(.weekly)
        #expect(m.isDirty && m.canSave)
        #expect(m.repeatRuleChanged)
        #expect(m.requestSave() == .askScope)
        #expect(m.prompt == .repeatSave)
        m.commit(scope: .futureEvents)
        #expect(store.scopedSaves == [.futureEvents])
        #expect(store.event(id: e.id)?.recurrence == Recurrence(.weekly))
    }

    @Test func otherSeriesEditsKeepAllThreeScopes() {
        let store = SeriesSpyStore()
        let e = Fixture.event("Team sync", in: store)
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        m.draft.setTitle("Team standup")
        #expect(m.requestSave() == .askScope)
        #expect(m.repeatRuleChanged == false)
    }

    @Test func addingARuleToAPlainEventSavesWithoutScope() throws {
        let store = InMemoryStore.preview()
        let e = try #require(store.events(on: Fixture.today).first { $0.recurrence == nil && !$0.isReadOnly && !$0.isAllDay })
        let m = Fixture.model(.edit(e.itemID), store: store)
        m.draft.setRepeat(.daily)
        #expect(m.canSave)
        guard case .saved = m.requestSave() else { Issue.record("expected a plain save"); return }
        #expect(store.event(id: e.id)?.recurrence == Recurrence(.daily))
    }

    @Test func tasksNeverRepeat() {
        let t = Fixture.model(.new(kind: .task, day: Fixture.today, time: nil))
        #expect(t.showsRepeatChip == false)
        let m = newEvent()
        #expect(m.showsRepeatChip)
        m.panel = .recurrence
        m.draft.setRepeat(.weekly)
        m.draft.convert(to: .task, clock: Fixture.clock, prefs: .preview)
        #expect(m.panel == nil)
        #expect(m.showsRepeatChip == false)
        #expect(m.draft.snapshot.recurrence == nil)
    }

    @Test func koreanRepeatWords() {
        let ko = Clock.previewKorean
        let m = newEvent(clock: ko)
        #expect(m.repeatChip == "반복 안 함")
        m.draft.setRepeat(.weekdays)
        #expect(m.repeatChip == "평일마다")
        m.draft.setRepeat(.weekly)
        m.draft.setRepeatEnd(.afterOccurrences(10), clock: ko)
        #expect(m.repeatChip == "매주 · 10회")
        m.draft.setRepeat(.biweekly)
        m.draft.setRepeatEnd(.on(ko.day(ko.today, plus: 40)), clock: ko)
        #expect(m.repeatChip.hasPrefix("2주마다 · ") && m.repeatChip.hasSuffix("까지"))
        #expect(m.repeatOptionLabel(nil) == "안 함")
        #expect(m.repeatOptionLabel(.monthly) == "매월")
        L.use(Fixture.clock.locale)
    }

    @Test func repeatPanelRenders() {
        let m = newEvent()
        m.panel = .recurrence
        for end in [RecurrenceEnd.never, .afterOccurrences(4), .on(Fixture.day(20))] {
            m.draft.setRepeat(.weekly)
            m.draft.setRepeatEnd(end, clock: Fixture.clock)
            let r = ImageRenderer(content: RepeatPanel(model: m).frame(width: 375 - 40).environment(\.editorStaticRender, true))
            #expect(r.uiImage != nil)
        }
        let glyph = RepeatGlyphShape().path(in: CGRect(x: 0, y: 0, width: 24, height: 24))
        #expect(!glyph.isEmpty)
    }
}
