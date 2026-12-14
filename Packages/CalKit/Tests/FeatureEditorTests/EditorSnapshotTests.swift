import Foundation
import SwiftUI
import Testing
import CalCore
import CalDesign
@testable import FeatureEditor

/// Renders each sheet state with ImageRenderer into `<repo>/.build/snapshots/editor/` for review.
/// Not a pixel diff: a smoke test that every state lays out, plus pictures to look at.
@MainActor
@Suite(.serialized) struct EditorSnapshotTests {
    static let outDir: URL = {
        // …/cal/Packages/CalKit/Tests/FeatureEditorTests/EditorSnapshotTests.swift → …/cal
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let dir = repo.appendingPathComponent(".build/snapshots/editor", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// The sheet floats 8 pt in from the screen edges on a 402 pt phone.
    /// Writes `<name>.png` (dark) and `<name>-light.png`.
    func render(_ name: String, _ model: EditorModel, width: CGFloat = 386,
                dynamicType: DynamicTypeSize = .large, locale: Locale = Locale(identifier: "en_US")) throws {
        for scheme in [ColorScheme.dark, .light] {
            let view = SnapshotSheet(model: model)
                .frame(width: width)
                .environment(\.editorStaticRender, true)
                .environment(\.dynamicTypeSize, dynamicType)
                .environment(\.locale, locale)
                .padding(8)
                .background(CalColor.bg6)
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.uiImage, "\(name) did not render")
            #expect(image.size.width > 100 && image.size.height > 200)
            let data = try #require(image.pngData())
            try data.write(to: Self.outDir.appendingPathComponent(scheme == .dark ? "\(name).png" : "\(name)-light.png"))
        }
    }

    func newEvent(_ store: InMemoryStore = .preview(), clock: Clock = Fixture.clock) -> EditorModel {
        let m = Fixture.model(.new(kind: .event, day: clock.day(clock.today, plus: 1), time: DateComponents(hour: 12, minute: 30)),
                              store: store, clock: clock)
        m.draft.setTitle("Lunch with Idris")
        m.draft.setIcon("fork")
        m.draft.iconIsAuto = true
        return m
    }

    @Test func s01_newEvent() throws { try render("01-new-event", newEvent()) }

    @Test func s02_datePanel() throws {
        let m = newEvent(); m.toggle(.date)
        try render("02-date", m)
    }

    @Test func s03_timePanel() throws {
        let m = newEvent(); m.toggle(.time)
        try render("03-time", m)
    }

    @Test func s04_timeNextDay12h() throws {
        let clock = Clock.fixed(at: SampleData.previewNow, prefs: Prefs(name: "Noor", weekStart: 1, hour24: false))
        let m = newEvent(clock: clock)
        m.draft.setStart(22 * 60 + 30)
        m.draft.setEnd(1 * 60)
        m.toggle(.time)
        m.timeField = .end
        try render("04-time-12h-next-day", m)
    }

    @Test func s05_categoryEvent() throws {
        let m = newEvent(); m.toggle(.category)
        try render("05-category-icon", m)
    }

    @Test func s05k_categoryEventKorean() throws {
        let m = newEvent(clock: .previewKorean); m.toggle(.category)
        try render("05k-category-icon-korean", m, locale: Locale(identifier: "ko_KR"))
    }

    @Test func s05m_categoryPickedIcon() throws {
        let m = newEvent(); m.draft.setIcon("cup"); m.toggle(.category)
        try render("05m-category-picked-icon", m)
    }

    /// The icon sheet on its own, full phone height (874 pt minus the sheet's top inset).
    func renderIconSheet(_ name: String, _ model: EditorModel, width: CGFloat = 402, query: String = "",
                         locale: Locale = Locale(identifier: "en_US")) throws {
        for scheme in [ColorScheme.dark, .light] {
            let view = IconSheet(model: model, query: query)
                .frame(width: width, height: query.isEmpty ? nil : 600)
                .background(SnapshotSheet.glass)
                .clipShape(RoundedRectangle(cornerRadius: CalRadius.sheet, style: .continuous))
                .environment(\.editorStaticRender, true)
                .environment(\.locale, locale)
                .background(CalColor.bg6)
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.uiImage, "\(name) did not render")
            #expect(image.size.width == width && image.size.height >= 600)
            try #require(image.pngData()).write(to: Self.outDir.appendingPathComponent(scheme == .dark ? "\(name).png" : "\(name)-light.png"))
        }
    }

    @Test func s22_iconSearchKorean() throws {
        let m = newEvent(clock: .previewKorean)
        L.use(Locale(identifier: "ko_KR"))
        try renderIconSheet("22-icon-search-korean", m, query: "커", locale: Locale(identifier: "ko_KR"))
    }

    @Test func s23_iconSearchEmpty() throws {
        try renderIconSheet("23-icon-search-none", newEvent(), query: "qqqq")
    }

    @Test func s24_repeatSaveScope() throws {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.edit(Fixture.event("Team sync", in: store).itemID), store: store)
        m.draft.setTitle("Team standup")
        _ = m.requestSave()
        try render("24-repeat-save-scope", m)
    }

    @Test func s25_accessibilityXL() throws {
        let m = newEvent(); m.toggle(.time)
        try render("25-ax-xl-time", m, dynamicType: .accessibility3)
        let c = newEvent(); c.toggle(.category)
        try render("25b-ax-xl-category", c, dynamicType: .accessibility3)
    }

    @Test func s26_seKoreanNew() throws {
        let m = newEvent(clock: .previewKorean)
        try render("26-se-korean", m, width: 359, locale: Locale(identifier: "ko_KR"))
    }

    @Test func s19_iconSheetAuto() throws {
        try renderIconSheet("19-icon-sheet-auto", newEvent())
    }

    @Test func s20_iconSheetPickedKorean() throws {
        let m = newEvent(clock: .previewKorean); m.draft.setIcon("cup")
        try renderIconSheet("20-icon-sheet-picked-korean", m, locale: Locale(identifier: "ko_KR"))
    }

    @Test func s21_iconSheetSE() throws {
        try renderIconSheet("21-icon-sheet-se", newEvent(), width: 375)
    }

    @Test func s06_alert() throws {
        let m = newEvent(); m.toggle(.alert)
        try render("06-alert", m)
    }

    @Test func s07_taskSomeday() throws {
        let m = Fixture.model(.new(kind: .task, day: nil, time: nil))
        m.draft.setTitle("Fix the balcony light")
        m.toggle(.date)
        try render("07-task-someday-date", m)
    }

    @Test func s08_taskTime() throws {
        let m = Fixture.model(.new(kind: .task, day: Fixture.today, time: DateComponents(hour: 17, minute: 0)))
        m.draft.setTitle("Pick up dry cleaning")
        m.toggle(.time)
        try render("08-task-time", m)
    }

    @Test func s09_editEventNow() throws {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.edit(Fixture.event("Team sync", in: store).itemID), store: store)
        try render("09-edit-event-now", m)
    }

    @Test func s10_editTaskDone() throws {
        let store = InMemoryStore.preview()
        let t = try #require(store.tasks(on: Fixture.today).first)
        let m = Fixture.model(.edit(t.itemID), store: store)
        m.draft.toggleDone(now: Fixture.clock.now())
        try render("10-edit-task-done", m)
    }

    @Test func s11_discard() throws {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.edit(Fixture.event("Team sync", in: store).itemID), store: store)
        m.draft.setTitle("Team standup")
        _ = m.requestClose()
        try render("11-discard", m)
    }

    @Test func s12_repeatScope() throws {
        let store = InMemoryStore.preview()
        let m = Fixture.model(.edit(Fixture.event("Team sync", in: store).itemID), store: store)
        _ = m.requestDelete()
        try render("12-repeat-delete-scope", m)
    }

    @Test func s13_readOnly() throws {
        let store = InMemoryStore.preview()
        var e = store.events(on: Fixture.today).first { $0.title == "Mom’s birthday" } ?? Fixture.event("Team sync", in: store)
        e.isReadOnly = true
        store.save(e)
        try render("13-read-only", Fixture.model(.edit(e.itemID), store: store))
    }

    @Test func s14_korean() throws {
        let m = newEvent(clock: .previewKorean)
        m.toggle(.time)
        try render("14-korean-time", m, locale: Locale(identifier: "ko_KR"))
    }

    @Test func s18_korean12h() throws {
        let clock = Clock.fixed(at: SampleData.previewNow, prefs: Prefs(name: "Noor", weekStart: 1, hour24: false),
                                locale: Locale(identifier: "ko_KR"))
        let m = newEvent(clock: clock)
        m.draft.setStart(14 * 60 + 30)
        m.toggle(.time)
        try render("18-korean-12h-time", m, locale: Locale(identifier: "ko_KR"))
    }

    @Test func s15_dynamicType() throws {
        try render("15-accessibility-type", newEvent(), dynamicType: .accessibility2)
    }

    @Test func s16_iPhoneSEDate() throws {
        let m = newEvent(); m.toggle(.date)
        try render("16-se-date", m, width: 359)
    }

    @Test func s17_overlap() throws {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 10, minute: 15)))
        m.draft.setTitle("Dentist")
        try render("17-overlap-well", m)
    }
}

/// The sheet as it looks presented: dark frosted glass with 48 pt corners, body + confirmation.
struct SnapshotSheet: View {
    @Bindable var model: EditorModel
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if model.prompt != nil {
                ConfirmPanel(model: model, actions: .none)
            } else {
                EditorBody(model: model, focus: $focused, actions: .none)
            }
        }
        .background(Self.glass)
        .clipShape(RoundedRectangle(cornerRadius: CalRadius.sheet, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: CalRadius.sheet, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Self.edgeTop, Self.edgeBottom], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
    }

    /// Stand-ins for the Liquid Glass sheet (ImageRenderer can't draw glass).
    static let glass = Color(light: 0xFAF9F6, dark: 0x232326)
    static let edgeTop = Color(light: .black.opacity(0.06), dark: .white.opacity(0.14))
    static let edgeBottom = Color(light: .black.opacity(0.02), dark: .white.opacity(0.03))
}
