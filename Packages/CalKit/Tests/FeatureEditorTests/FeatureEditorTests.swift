import Foundation
import Testing
import CalCore
@testable import FeatureEditor

/// Fri 23 Jan 2026 09:28, Monday start, 24 h, English (the prototype's world).
@MainActor
enum Fixture {
    static let clock = Clock.preview
    static var prefs: Prefs { .preview }
    static var today: Date { clock.today }
    static func day(_ offset: Int) -> Date { clock.day(today, plus: offset) }

    static func model(_ request: EditorRequest, store: InMemoryStore = .preview(), clock: Clock = clock,
                      prefs: Prefs = .preview) -> EditorModel {
        EditorModel(request: request, store: store, clock: clock, prefs: prefs)
    }

    static func event(_ title: String, in store: any CalendarStore, day: Date = today) -> CalEvent {
        store.events(on: day).first { $0.title == title }!
    }
}

@MainActor
@Suite struct DefaultsTests {
    @Test func moduleLoads() {
        #expect(!FeatureEditorModule.title.isEmpty)
    }

    @Test func todayStartsAtNextHalfHourWithDefaultLength() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        #expect(m.draft.kind == .event)
        #expect(m.draft.day == Fixture.today)
        #expect(m.draft.start == 9 * 60 + 30)
        #expect(m.draft.end == 10 * 60 + 30)
        #expect(m.draft.alert == 900)
        #expect(m.draft.categoryID == CalCategory.personalID)
    }

    @Test func otherDayStartsAtNine() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.day(3), time: nil))
        #expect(m.draft.start == 9 * 60)
    }

    @Test func requestedTimeWins() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.day(1), time: DateComponents(hour: 12, minute: 30)))
        #expect(m.timeChip == "12:30 – 13:30")
    }

    @Test func lateNightRollsToTomorrow() {
        let late = Clock.fixed(at: Fixture.clock.date(on: Fixture.today, minutes: 23 * 60 + 40))
        let m = Fixture.model(.new(kind: .event, day: late.today, time: nil), clock: late)
        #expect(m.draft.day == late.day(late.today, plus: 1))
        #expect(m.draft.start == 0)
    }

    @Test func tasksTabMakesTaskTodayWithoutTime() {
        let m = Fixture.model(.new(kind: .task, day: Fixture.today, time: nil))
        #expect(m.draft.isTask)
        #expect(m.draft.taskTime == nil)
        #expect(m.draft.alert == nil)
        #expect(m.timeChip == "Any time")
        #expect(!m.showsAlertChip)
        #expect(m.dayTrack == nil)
    }

    @Test func somedayTask() {
        let m = Fixture.model(.new(kind: .task, day: nil, time: nil))
        #expect(m.draft.day == nil)
        #expect(m.dateChip == "No date")
        #expect(!m.showsTimeChip)
        #expect(m.dayTrack == nil)
    }

    @Test func eventWithoutDayFallsBackToToday() {
        let m = Fixture.model(.new(kind: .event, day: nil, time: nil))
        #expect(m.draft.day == Fixture.today)
    }
}

@MainActor
@Suite struct TimeTests {
    @Test func endFollowsStartKeepingLength() {
        var d = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil)).draft
        d.setEnd(11 * 60)  // 9:30–11:00
        d.setStart(14 * 60)
        #expect(d.start == 14 * 60)
        #expect(d.end == 15 * 60 + 30)
    }

    @Test func endBeforeStartMeansNextDay() {
        var d = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil)).draft
        d.setStart(23 * 60)
        d.setEnd(30)
        #expect(d.end == 24 * 60 + 30)
        #expect(d.endsNextDay)
        d.setEnd(23 * 60 + 30)
        #expect(!d.endsNextDay)
        #expect(d.length == 30)
    }

    @Test func startPastMidnightCarriesEnd() {
        var d = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil)).draft
        d.setStart(23 * 60 + 30)
        #expect(d.end == 24 * 60 + 30)
        #expect(d.endsNextDay)
    }

    @Test func allDaySwapsAlerts() {
        var d = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil)).draft
        d.setAllDay(true, prefs: Fixture.prefs)
        #expect(d.alert == EditorDraft.allDayAlert) // 9 AM the day before (QA E-5)
        d.setAllDay(false, prefs: Fixture.prefs)
        #expect(d.alert == 900)
    }

    @Test func taskTimeSwitch() {
        var d = Fixture.model(.new(kind: .task, day: Fixture.today, time: nil)).draft
        d.setHasTime(true, clock: Fixture.clock)
        #expect(d.taskTime == 9 * 60 + 30)
        d.alert = 600
        d.setHasTime(false, clock: Fixture.clock)
        #expect(d.taskTime == nil)
        #expect(d.alert == nil)
    }

    @Test func noDateClearsTimeAndAlert() {
        var d = Fixture.model(.new(kind: .task, day: Fixture.today, time: DateComponents(hour: 8, minute: 0))).draft
        d.alert = 0
        d.toggleNoDate(clock: Fixture.clock)
        #expect(d.day == nil && d.taskTime == nil && d.alert == nil)
        d.toggleNoDate(clock: Fixture.clock)
        #expect(d.day == Fixture.today)
    }

    @Test func convertingCarriesTime() {
        var d = Fixture.model(.new(kind: .event, day: Fixture.day(1), time: DateComponents(hour: 12, minute: 30))).draft
        d.convert(to: .task, clock: Fixture.clock, prefs: Fixture.prefs)
        #expect(d.taskTime == 12 * 60 + 30)
        #expect(d.alert == 0)
        d.convert(to: .event, clock: Fixture.clock, prefs: Fixture.prefs)
        #expect(d.start == 12 * 60 + 30 && d.end == 13 * 60 + 30)
        #expect(d.alert == 900)
    }
}

@MainActor
@Suite struct EditingTests {
    @Test func editLoadsEventAndSaysNow() {
        let store = InMemoryStore.preview()
        let sync = Fixture.event("Team sync", in: store)
        let m = Fixture.model(.edit(sync.itemID), store: store)
        #expect(m.isEditing)
        #expect(!m.canSave)
        #expect(!m.isDirty)
        #expect(m.dayTrack?.bars.contains(where: \.isFresh) == true)
        m.draft.setTitle("Team standup")
        #expect(m.canSave && m.isDirty)
        #expect(m.requestClose() == .ask)
        #expect(m.prompt == .discard)
    }

    @Test func cleanNewSheetClosesWithoutAsking() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        m.draft.alert = nil
        #expect(m.requestClose() == .close) // no title: nothing to lose
        m.draft.setTitle("Call Mom")
        #expect(m.requestClose() == .ask)
    }

    @Test func saveNewEventAddsAndOffersUndo() throws {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.new(kind: .event, day: Fixture.day(1), time: DateComponents(hour: 12, minute: 30)), store: store)
        m.draft.setTitle("  Lunch   with Idris ")
        guard case let .saved(toast?) = m.requestSave() else { Issue.record("not saved"); return }
        let saved = try #require(store.events(on: Fixture.day(1)).first { $0.title == "Lunch with Idris" })
        #expect(saved.start == Fixture.clock.date(on: Fixture.day(1), minutes: 12 * 60 + 30))
        #expect(saved.alertOffsets == [900])
        #expect(saved.iconIsAuto)
        #expect(toast.text.hasPrefix("Added to ") && toast.text.contains("24"))
        toast.action?()
        #expect(store.event(id: saved.id) == nil)
    }

    @Test func movingADayToastsUndo() throws {
        let store = InMemoryStore.preview()
        let task = try #require(store.tasks(on: Fixture.today).first)
        let m = Fixture.model(.edit(task.itemID), store: store)
        m.draft.setDay(Fixture.day(1), clock: Fixture.clock)
        guard case let .saved(toast?) = m.requestSave() else { Issue.record("no toast"); return }
        #expect(toast.text.hasPrefix("Moved to ") && toast.text.contains("24"))
        #expect(store.task(id: task.id)?.dueDay == Fixture.day(1))
        toast.action?()
        #expect(store.task(id: task.id)?.dueDay == Fixture.today)
    }

    @Test func recurringSaveAsksForScope() {
        let store = InMemoryStore.preview()
        let sync = Fixture.event("Team sync", in: store)
        let m = Fixture.model(.edit(sync.itemID, occurrenceStart: sync.start), store: store)
        m.draft.setTitle("Team standup")
        #expect(m.requestSave() == .askScope)
        #expect(m.prompt == .repeatSave)
        m.commit(scope: .thisEvent)
        #expect(m.prompt == nil)
        #expect(store.event(id: sync.id)?.title == "Team standup")
    }

    @Test func deleteThenUndo() {
        let store = InMemoryStore.preview()
        let market = store.events(on: Fixture.day(1)).first { $0.title == "Farmers market" }!
        let m = Fixture.model(.edit(market.itemID), store: store)
        guard case let .saved(toast?) = m.requestDelete() else { Issue.record("not deleted"); return }
        #expect(store.event(id: market.id) == nil)
        #expect(toast.fullText == "Deleted “Farmers market”")
        #expect(toast.subject == "Farmers market")
        toast.action?()
        #expect(store.event(id: market.id) != nil)
    }

    @Test func convertingKindReplacesItem() throws {
        let store = InMemoryStore.preview()
        let market = store.events(on: Fixture.day(1)).first { $0.title == "Farmers market" }!
        let m = Fixture.model(.edit(market.itemID), store: store)
        m.draft.convert(to: .task, clock: Fixture.clock, prefs: Fixture.prefs)
        _ = m.requestSave()
        #expect(store.event(id: market.id) == nil)
        let task = try #require(store.tasks(on: Fixture.day(1)).first { $0.title == "Farmers market" })
        #expect(task.dueMinutes == 10 * 60)
    }

    @Test func readOnlyIsLocked() {
        let store = InMemoryStore.preview()
        var e = Fixture.event("Team sync", in: store)
        e.isReadOnly = true
        store.save(e)
        let m = Fixture.model(.edit(e.itemID), store: store)
        m.toggle(.date)
        #expect(m.panel == nil)
        m.draft.setTitle("x")
        #expect(!m.canSave)
        #expect(m.requestDelete() == .nothing)
        #expect(m.requestClose() == .close)
    }

    @Test func missingItemFlagsClose() {
        let m = Fixture.model(.edit(.event(UUID())))
        #expect(m.isMissing)
    }

    @Test func dayTrackPlacesTheDraftAmongTheDay() throws {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 10, minute: 15)), store: store)
        let track = try #require(m.dayTrack)
        #expect(track.bars.filter(\.isFresh).map(\.start) == [10 * 60 + 15])
        #expect(track.bars.contains { !$0.isFresh && $0.start < 10 * 60 + 15 + 60 && $0.end > 10 * 60 + 15 })
        let empty = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil), store: InMemoryStore(clock: .preview, sample: false))
        #expect(empty.dayTrack?.bars.count == 1)
        #expect(empty.dayTrack?.range == 8 * 60...20 * 60)
        m.draft.setAllDay(true, prefs: .preview)
        #expect(m.dayTrack == nil)
    }

    @Test func hintSentenceIsGone() {
        // Owner thread 6bccceb2: no "Fits nicely after …" / "Overlaps with …" sentence, in any language.
        for key in ["Fits nicely after %@.", "Overlaps with %@ at %@.", "The day is wide open.", "Lands in today’s list."] {
            #expect(L.s(key) == key)
        }
    }

    @Test func panelsOneAtATime() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        m.toggle(.date)
        #expect(m.panel == .date)
        m.toggle(.alert)
        #expect(m.panel == .alert)
        m.toggle(.alert)
        #expect(m.panel == nil)
    }

    @Test func alertOptionSets() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        #expect(m.alertOptions.count == 8)
        #expect(m.alertOptionLabel(900) == "15 min")
        #expect(m.alertOptionLabel(0) == "At start")
        m.draft.setAllDay(true, prefs: Fixture.prefs)
        #expect(m.alertOptions == [nil, EditorDraft.allDayAlert])
        m.draft.convert(to: .task, clock: Fixture.clock, prefs: Fixture.prefs)
        #expect(m.alertOptions == [nil, 0, 600, 1800, 3600])
    }
}

extension EditorModel.SaveDecision: Equatable {
    public static func == (a: Self, b: Self) -> Bool {
        switch (a, b) {
        case (.askScope, .askScope), (.nothing, .nothing): true
        case let (.saved(x), .saved(y)): x?.id == y?.id
        default: false
        }
    }
}

@MainActor
@Suite struct KoreanCopyTests {
    @Test func roParticle() {
        #expect(CalFormatter.directionParticle("12월 9일 (수)") == "로")
        #expect(CalFormatter.directionParticle("언젠가") == "로")
        #expect(CalFormatter.directionParticle("내일") == "로")
        #expect(CalFormatter.directionParticle("1월 3일 (토)") == "로")
        #expect(CalFormatter.directionParticle("3") == "으로")
    }

    @Test func movedToastInKorean() throws {
        let store = InMemoryStore(clock: .previewKorean)
        let task = try #require(store.tasks(on: Clock.previewKorean.today).first)
        let m = EditorModel(request: .edit(task.itemID), store: store, clock: .previewKorean, prefs: .preview)
        m.draft.setDay(Clock.previewKorean.day(Clock.previewKorean.today, plus: 1), clock: .previewKorean)
        guard case let .saved(toast?) = m.requestSave() else { Issue.record("no toast"); return }
        #expect(toast.fullText == "1월 24일 (토)로 옮겼어요")
        L.use(Locale(identifier: "en_US"))
    }
}

@MainActor
@Suite struct HintTests {
    @Test func alertHintsOnlyWhereTrue() {
        let new = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        #expect(new.alertNote?.hasPrefix("New events start with") == true)
        new.draft.convert(to: .task, clock: Fixture.clock, prefs: Fixture.prefs)
        #expect(new.draft.taskTime != nil)
        #expect(new.alertNote == nil)
        new.draft.setHasTime(false, clock: Fixture.clock)
        #expect(new.alertNote == "Alerts need a time.")

        let store = InMemoryStore.preview()
        let edit = Fixture.model(.edit(Fixture.event("Team sync", in: store).itemID), store: store)
        #expect(edit.alertNote == nil)
    }

    @Test func ampmOrderFollowsLocale() {
        #expect(TimeWheel.ampmFirst(Locale(identifier: "ko_KR")))
        #expect(!TimeWheel.ampmFirst(Locale(identifier: "en_US")))
    }
}

@MainActor
@Suite(.serialized) struct IconSheetTests {
    @Test func catalogCoversEveryPickableIconOnce() {
        let grouped = IconCatalog.groups.flatMap(\.icons)
        #expect(grouped.count == Set(grouped).count)
        #expect(Set(grouped) == Set(IconGuesser.pickable))
        #expect(Set(IconCatalog.names.keys) == Set(IconGuesser.pickable))
    }

    @Test func everyIconHasAKoreanName() {
        _ = Fixture.model(.new(kind: .event, day: nil, time: nil), clock: .previewKorean)
        defer { L.use(Locale(identifier: "en")) }
        for icon in IconGuesser.pickable {
            let name = IconCatalog.name(icon)
            #expect(name != IconCatalog.names[icon], "\(icon) has no Korean name")
            #expect(!name.isEmpty)
        }
        for group in IconCatalog.groups { #expect(group.localizedTitle != group.title) }
        #expect(IconCatalog.name("cup") == "커피")
    }

    @Test func confirmAppliesCancelKeepsDraftAndPanel() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 9, minute: 0)))
        m.draft.setTitle("Coffee with Ana")
        m.toggle(.category)
        m.isIconSheetOpen = true
        // ✕: nothing applied, sheet closes, the item sheet keeps its title and open panel.
        m.isIconSheetOpen = false
        #expect(m.draft.iconIsAuto)
        #expect(m.panel == .category)
        #expect(m.draft.title == "Coffee with Ana")
        // ✓ with a pick: what IconSheet.confirm does.
        m.draft.setIcon("music")
        #expect(m.draft.resolvedIcon == "music" && !m.draft.iconIsAuto)
        m.draft.setAutoIcon()
        #expect(m.draft.iconIsAuto && m.draft.resolvedIcon == "cup")
    }
}
