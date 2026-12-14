import Foundation
import SwiftUI
import Testing
import CalCore
import CalDesign
@testable import FeatureEditor

/// Regression tests for the independent QA pass (docs/qa-report.md › editor, E-1 and E-3 to E-9).
@MainActor
@Suite(.serialized) struct EditorQATests {
    // MARK: E-1 — one occurrence of a repeating event turned into a task

    @Test func convertingRecurringOccurrenceAsksScope() throws {
        let store = SeriesSpyStore()
        let e = Fixture.event("Team sync", in: store)
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        #expect(m.isRecurring)
        m.draft.convert(to: .task, clock: Fixture.clock, prefs: .preview)
        #expect(m.requestSave() == .askScope)
        #expect(m.prompt == .repeatConvert)
        #expect(store.scopedDeletes.isEmpty) // nothing written until a scope is picked
        #expect(store.tasks.contains { $0.title == "Team sync" } == false)
    }

    @Test func convertingOneOccurrenceDeletesOnlyThatScopeAndUndoRestores() throws {
        let store = SeriesSpyStore()
        let e = Fixture.event("Team sync", in: store)
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        m.draft.convert(to: .task, clock: Fixture.clock, prefs: .preview)
        _ = m.requestSave()
        let toast = try #require(m.commit(scope: .thisEvent))
        #expect(store.scopedDeletes == [.thisEvent])
        #expect(store.tasks.contains { $0.title == "Team sync" })
        #expect(toast.text == L.changedToTask)

        toast.action?()
        // The series value this delete returned goes back; the store restores the day from it (EL-3).
        #expect(store.seriesUndoCalls == 0)
        #expect(store.savedEvents.last?.id == e.id)
        #expect(store.tasks.contains { $0.title == "Team sync" } == false)
    }

    @Test func convertUndoFallsBackToSavingTheSeries() throws {
        let store = SeriesSpyStore()
        let e = Fixture.event("Team sync", in: store)
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        m.draft.convert(to: .task, clock: Fixture.clock, prefs: .preview)
        let toast = try #require(m.commit(scope: .allEvents))
        #expect(store.scopedDeletes == [.allEvents])
        #expect(store.event(id: e.id) == nil)
        toast.action?()
        #expect(store.event(id: e.id) != nil)
        #expect(store.tasks.contains { $0.title == "Team sync" } == false)
    }

    @Test func convertingPlainEventSkipsScope() throws {
        let store = InMemoryStore.preview()
        let e = try #require(store.events(on: Fixture.today).first { $0.recurrence == nil && !$0.isReadOnly && !$0.isAllDay })
        let m = Fixture.model(.edit(e.itemID), store: store)
        m.draft.convert(to: .task, clock: Fixture.clock, prefs: .preview)
        guard case let .saved(toast?) = m.requestSave() else { Issue.record("expected a toast"); return }
        #expect(toast.text == L.changedToTask)
        #expect(store.event(id: e.id) == nil)
        toast.action?()
        #expect(store.event(id: e.id) != nil)
    }

    // MARK: E-3 — notifications denied

    @Test func deniedNotificationsShowHintInAlertPanel() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        #expect(m.showsNotificationsOff == false)
        m.notificationStatus = .denied
        #expect(m.showsNotificationsOff)
        m.notificationStatus = .allowed
        #expect(m.showsNotificationsOff == false)
        // A task without a time can't have an alert: no hint there.
        let t = Fixture.model(.new(kind: .task, day: Fixture.today, time: nil))
        t.notificationStatus = .denied
        #expect(t.showsNotificationsOff == false)
    }

    @Test func deniedHintRenders() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        m.notificationStatus = .denied
        let r = ImageRenderer(content: AlertPanel(model: m).frame(width: 402).environment(\.editorStaticRender, true))
        #expect(r.uiImage != nil)
    }

    // MARK: E-4 — capped (opaque) sheet on a small phone

    @Test func cappedSheetGetsGlassBacking() {
        #expect(PresentedEditor.isCapped(content: 700, sheet: 637))
        #expect(PresentedEditor.isCapped(content: 520, sheet: 520) == false)
        #expect(PresentedEditor.isCapped(content: 520, sheet: 0) == false)
        var light = EnvironmentValues(); light.colorScheme = .light
        var dark = EnvironmentValues(); dark.colorScheme = .dark
        // Light: the glass grey (so white chips show); dark: nothing over the system sheet.
        #expect(EditorFill.cappedSheetBacking.resolve(in: light) == CalColor.bg2.resolve(in: light))
        #expect(EditorFill.cappedSheetBacking.resolve(in: dark).opacity == 0)
        #expect(EditorFill.raised.resolve(in: light) != CalColor.bg2.resolve(in: light))
    }

    // MARK: E-5 — all-day alert at 9 AM the day before

    @Test func allDayAlertFiresAtNineTheDayBefore() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.day(2), time: DateComponents(hour: 10, minute: 0)))
        #expect(m.draft.alert == 900)
        m.draft.setAllDay(true, prefs: .preview)
        #expect(m.draft.alert == EditorDraft.allDayAlert)
        #expect(m.alertOptions == [nil, EditorDraft.allDayAlert])
        #expect(m.alertChip == "Day before at 9:00")
        let e = m.draft.makeEvent(clock: Fixture.clock, id: UUID())
        let fire = e.start.addingTimeInterval(-(e.alertOffsets.first ?? 0))
        #expect(Fixture.clock.startOfDay(fire) == Fixture.day(1))
        #expect(Fixture.clock.minutesIntoDay(fire) == 9 * 60)
        m.draft.setAllDay(false, prefs: .preview)
        #expect(m.draft.alert == Prefs.preview.defaultAlert)
    }

    @Test func legacyMidnightAllDayAlertStaysPickable() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.day(2), time: nil))
        m.draft.setAllDay(true, prefs: .preview)
        m.draft.alert = 86_400
        #expect(m.alertOptions == [nil, EditorDraft.allDayAlert, 86_400])
        #expect(m.alertChip == "1 day before")
        m.draft.setAllDay(false, prefs: .preview)
        #expect(m.draft.alert == Prefs.preview.defaultAlert)
    }

    @Test func allDayAlertKoreanLabel() {
        let ko = Clock.previewKorean
        let m = EditorModel(request: .new(kind: .event, day: ko.day(ko.today, plus: 2), time: nil), store: InMemoryStore.preview(), clock: ko, prefs: .preview)
        m.draft.setAllDay(true, prefs: .preview)
        #expect(m.alertChip == "전날 9:00")
        L.use(Fixture.clock.locale) // later suites read English copy
    }

    // MARK: E-6 — permission asked before the first alert-scheduling save

    @Test func permissionAskedBeforeFirstSaveWithAlert() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        m.draft.setTitle("Lunch")
        #expect(m.schedulesAlert)
        #expect(m.asksPermissionBeforeSave == false) // status not read yet
        m.notificationStatus = .notDetermined
        #expect(m.asksPermissionBeforeSave)
        m.notificationStatus = .allowed
        #expect(m.asksPermissionBeforeSave == false)
        m.notificationStatus = .notDetermined
        m.draft.alert = nil
        #expect(m.asksPermissionBeforeSave == false)

        // Tasks schedule an alert only with a day and a time.
        let t = Fixture.model(.new(kind: .task, day: Fixture.today, time: nil))
        t.draft.setTitle("Call")
        t.notificationStatus = .notDetermined
        #expect(t.asksPermissionBeforeSave == false)
        t.draft.setHasTime(true, clock: Fixture.clock)
        t.draft.alert = 0
        #expect(t.asksPermissionBeforeSave)
    }

    // MARK: E-7 — "Set a time" late in the evening

    @Test func setTimeAfter2330MovesToTomorrowMidnight() {
        let late = Clock.fixed(at: Fixture.clock.date(on: Fixture.today, minutes: 23 * 60 + 40), prefs: .preview)
        let m = EditorModel(request: .new(kind: .task, day: late.today, time: nil), store: InMemoryStore.preview(), clock: late, prefs: .preview)
        m.draft.setHasTime(true, clock: late)
        #expect(m.draft.day == late.day(late.today, plus: 1))
        #expect(m.draft.taskTime == 0)

        let evening = Clock.fixed(at: Fixture.clock.date(on: Fixture.today, minutes: 22 * 60 + 10), prefs: .preview)
        var d = EditorDraft.new(kind: .task, day: evening.today, time: nil, clock: evening, prefs: .preview, categories: [])
        d.setHasTime(true, clock: evening)
        #expect(d.day == evening.today)
        #expect(d.taskTime == 22 * 60 + 30)
    }

    // MARK: E-8 — minute wheel shows the real minute

    @Test func minuteWheelIncludesOffGridMinute() {
        #expect(TimeWheel.minuteValues(for: 30) == Array(stride(from: 0, to: 60, by: 5)))
        let odd = TimeWheel.minuteValues(for: 58)
        #expect(odd.count == 13)
        #expect(odd.last == 58)
        #expect(TimeWheel.minuteValues(for: 13).firstIndex(of: 13) == 3)
    }

    // MARK: E-9 — the host builds its model once

    @Test func hostInitDoesNotBuildModel() {
        let store = InMemoryStore.preview()
        let before = EditorHost.ModelHolder.built
        for _ in 0..<5 {
            _ = EditorHost(request: .new(kind: .event, day: Fixture.today, time: nil), store: store, clock: Fixture.clock, prefs: .preview)
        }
        #expect(EditorHost.ModelHolder.built == before)
    }
}
