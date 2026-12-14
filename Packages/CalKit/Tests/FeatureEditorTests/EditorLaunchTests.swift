import Foundation
import SwiftUI
import Testing
import CalCore
import CalDesign
@testable import FeatureEditor

/// Launch-round logic: icon search, the "all events" scope, read-only, titles, light fills.
@MainActor
@Suite struct IconSearchTests {
    @Test func emptyQueryShowsGroups() {
        #expect(IconCatalog.search("") == nil)
        #expect(IconCatalog.search("   ") == nil)
    }

    @Test func matchesEnglishNamesAndKeywords() throws {
        L.use(Locale(identifier: "en_US"))
        let coffee = try #require(IconCatalog.search("coffee"))
        #expect(coffee.contains("cup"))
        // A title keyword the auto guess knows, not an icon name.
        #expect(IconCatalog.search("lunch")?.contains("fork") == true)
        #expect(IconCatalog.search("DENT")?.contains("tooth") == true)
        #expect(IconCatalog.search("qqqq") == [])
    }

    @Test func matchesKoreanNamesWhilePartlyTyped() {
        L.use(Locale(identifier: "ko_KR"))
        defer { L.use(Locale(identifier: "en_US")) }
        #expect(IconCatalog.search("커피")?.contains("cup") == true)
        // First syllable only, as the IME commits it.
        #expect(IconCatalog.search("커")?.contains("cup") == true)
        #expect(IconCatalog.search("점심")?.contains("fork") == true)
        // English still works in a Korean sheet.
        #expect(IconCatalog.search("gym")?.contains("dumbbell") == true)
    }

    @Test func resultsKeepDisplayOrder() throws {
        L.use(Locale(identifier: "en_US"))
        let hits = try #require(IconCatalog.search("c"))
        let order = IconCatalog.all
        let indices = hits.compactMap { order.firstIndex(of: $0) }
        #expect(indices == indices.sorted())
        #expect(Set(IconCatalog.all) == Set(IconGuesser.pickable))
    }

    /// The icon sheet applies on tap and leaves everything else in the draft as it was.
    @Test func pickingKeepsTheRestOfTheDraft() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 9, minute: 0)))
        m.draft.setTitle("Coffee with Ana")
        m.draft.setCategory(CalCategory.workID)
        m.draft.alert = 600
        m.toggle(.category)
        let before = m.draft
        m.isIconSheetOpen = true
        m.draft.setIcon("music")
        m.isIconSheetOpen = false
        #expect(m.draft.resolvedIcon == "music")
        #expect(m.draft.title == before.title && m.draft.categoryID == before.categoryID)
        #expect(m.draft.alert == 600 && m.draft.start == before.start && m.panel == .category)
        // Auto goes back to the guess from the title.
        m.draft.setAutoIcon()
        #expect(m.draft.iconIsAuto && m.draft.resolvedIcon == "cup")
    }

    @Test func pickedIconSurvivesSaveAndKindRoundTrip() throws {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.new(kind: .event, day: Fixture.day(2), time: DateComponents(hour: 18, minute: 0)), store: store)
        m.draft.setTitle("Rehearsal")
        m.draft.setIcon("music")
        m.draft.convert(to: .task, clock: Fixture.clock, prefs: Fixture.prefs)
        m.draft.convert(to: .event, clock: Fixture.clock, prefs: Fixture.prefs)
        _ = m.requestSave()
        let saved = try #require(store.events(on: Fixture.day(2)).first { $0.title == "Rehearsal" })
        #expect(saved.iconName == "music" && !saved.iconIsAuto)
    }
}

@MainActor
@Suite struct LaunchEdgeTests {
    @Test func allEventsScopeGoesThroughSeriesAPI() throws {
        let store = SeriesSpyStore()
        let e = Fixture.event("Team sync", in: store)
        let m = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        m.draft.setTitle("Team standup")
        #expect(m.requestSave() == .askScope)
        m.commit(scope: .allEvents)
        #expect(store.scopedSaves == [.allEvents])
        #expect(m.prompt == nil)

        let m2 = EditorModel(request: .edit(e.itemID, occurrenceStart: e.start), store: store, clock: Fixture.clock, prefs: .preview)
        #expect(m2.requestDelete() == .askScope)
        let toast = try #require(m2.remove(scope: .allEvents))
        #expect(store.scopedDeletes == [.allEvents])
        toast.action?()
        // Undo hands back this delete's own series value (EL-3), never "the last series edit".
        #expect(store.seriesUndoCalls == 0)
        #expect(store.savedEvents.last?.id == e.id)
    }

    /// A read-only calendar's event: its EventKit fields never change here; only Cal's own
    /// extras (category, icon) can, and they're written as Cal metadata (EL-1).
    @Test func readOnlyNeverAsksOrWrites() {
        let store = InMemoryStore.preview()
        var e = Fixture.event("Team sync", in: store)
        e.isReadOnly = true
        e.recurrence = nil
        store.save(e)
        let m = Fixture.model(.edit(e.itemID), store: store)
        m.draft.setTitle("Changed")
        #expect(!m.isDirty)
        #expect(m.requestClose() == .close)
        m.toggle(.time)
        #expect(m.panel == nil)
        m.toggle(.category)
        #expect(m.panel == .category)
        m.draft.setIcon("music")
        #expect(m.isDirty && m.canSave)
        guard case .saved = m.requestSave() else { Issue.record("expected a save"); return }
        #expect(store.event(id: e.id)?.title == "Team sync")
        #expect(store.event(id: e.id)?.iconName == "music")
        #expect(m.requestDelete() == .nothing)
    }

    @Test func longTitlesAreCappedAndFlattened() {
        var d = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil)).draft
        d.setTitle(String(repeating: "가나다라마바사 ", count: 40))
        #expect(d.title.count == EditorDraft.maxTitleLength)
        d.setTitle("Line one\nline two")
        #expect(d.title == "Line one line two")
    }

    /// Hangul as an IME hands it over: composed syllables and stray jamo come through untouched.
    @Test func koreanTitleIsKeptExactly() {
        var d = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil)).draft
        for partial in ["ㅎ", "회", "회ㅇ", "회의", "회의 ㅈ", "회의 준비"] {
            d.setTitle(partial)
            #expect(d.title == partial)
        }
        #expect(d.trimmedTitle == "회의 준비")
        // Return while composing commits, then ends editing without a stray newline.
        d.setTitle("회의 준비\n")
        #expect(d.trimmedTitle == "회의 준비")
    }

    @Test func endBeforeStartCrossesMidnightAndSaves() throws {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 22, minute: 30)), store: store)
        m.draft.setTitle("Night shift")
        m.draft.setEnd(1 * 60 + 30)
        #expect(m.draft.endsNextDay && m.draft.length == 180)
        _ = m.requestSave()
        let e = try #require(store.events(on: Fixture.today).first { $0.title == "Night shift" })
        #expect(e.duration == 3 * 3600)
        #expect(Fixture.clock.startOfDay(e.end) == Fixture.day(1))
    }

    @Test func allDayToggleRoundTrip() throws {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.new(kind: .event, day: Fixture.day(3), time: DateComponents(hour: 9, minute: 0)), store: store)
        m.draft.setTitle("Offsite")
        m.draft.setAllDay(true, prefs: Fixture.prefs)
        #expect(m.timeChip == "All day")
        #expect(m.alertOptions == [nil, EditorDraft.allDayAlert])
        _ = m.requestSave()
        let e = try #require(store.events(on: Fixture.day(3)).first { $0.title == "Offsite" })
        #expect(e.isAllDay && e.start == Fixture.day(3) && e.end == Fixture.day(4))
    }

    @Test func somedayTaskHasNoTimeOrAlert() throws {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.new(kind: .task, day: Fixture.today, time: DateComponents(hour: 17, minute: 0)), store: store)
        m.draft.setTitle("Read the lease")
        m.draft.alert = 600
        m.draft.toggleNoDate(clock: Fixture.clock)
        #expect(!m.showsTimeChip && !m.showsAlertChip)
        _ = m.requestSave()
        let t = try #require(store.somedayTasks.first { $0.title == "Read the lease" })
        #expect(t.dueDay == nil && t.dueTime == nil && t.alertOffset == nil)
    }

    @Test func dirtyNewSheetAsksBeforeClosing() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: nil))
        m.draft.setTitle("Something")
        #expect(m.requestClose() == .ask)
        #expect(m.prompt == .discard)
    }

    @Test func clockFormatsBothHourCycles() {
        let h12 = Clock.fixed(at: SampleData.previewNow, prefs: Prefs(name: "Noor", weekStart: 1, hour24: false))
        let h24 = Clock.fixed(at: SampleData.previewNow, prefs: Prefs(name: "Noor", weekStart: 1, hour24: true))
        let a = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 14, minute: 30)), clock: h12)
        let b = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 14, minute: 30)), clock: h24)
        #expect(a.timeChip.contains("2:30"))
        #expect(b.timeChip.contains("14:30"))
    }
}

@MainActor
@Suite struct EditorLightModeTests {
    func resolve(_ color: Color, _ scheme: ColorScheme) -> Color.Resolved {
        var env = EnvironmentValues()
        env.colorScheme = scheme
        return color.resolve(in: env)
    }

    @Test func fillsAdaptToTheScheme() {
        for fill in [EditorFill.on, EditorFill.day, EditorFill.well, EditorFill.knobShadow] {
            #expect(resolve(fill, .light) != resolve(fill, .dark))
        }
        // Light fills are dark tints (never white on the daylight glass).
        let lightOn = resolve(EditorFill.on, .light)
        #expect(lightOn.red < 0.1 && lightOn.opacity < 0.2)
    }

    @Test func modelHasNoForcedScheme() {
        // The sheet follows the app's appearance: nothing in the module pins a scheme.
        // (Guards against `.preferredColorScheme(.dark)` creeping back.)
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/FeatureEditor")
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        #expect(!files.isEmpty)
        for file in files where file.pathExtension == "swift" {
            let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            #expect(!text.contains(".preferredColorScheme(.dark)"), "\(file.lastPathComponent) forces dark")
        }
    }
}

@MainActor
@Suite struct NextDayChipTests {
    @Test func timeChipSaysWhenTheEndIsTomorrow() {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 22, minute: 0)))
        #expect(!m.timeChip.contains("+1"))
        m.draft.setEnd(1 * 60)
        #expect(m.timeChip.hasSuffix("(+1 day)"))
    }
}
