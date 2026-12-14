import SwiftUI
import Testing
import CalCore
import CalDesign
@testable import FeatureTasks

/// Renders the Tasks screen with `ImageRenderer` into `.build/snapshots/tasks/` (package root)
/// for eyeballing. Not a pixel-diff test: it checks that rendering works and writes the PNGs.
@MainActor
@Suite struct TasksSnapshotTests {
    static let outDir: URL = {
        // …/Packages/CalKit/Tests/FeatureTasksTests/TasksSnapshotTests.swift → …/Packages/CalKit
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return root.appending(path: ".build/snapshots/tasks", directoryHint: .isDirectory)
    }()

    static let large = CGSize(width: 402, height: 874)
    static let small = CGSize(width: 375, height: 667)

    func screen(_ model: TasksScreenModel, store: InMemoryStore, size: CGSize, safeTop: CGFloat) -> some View {
        ZStack(alignment: .top) {
            CalColor.bg
            TasksContent(model: model, chipsScroll: false)
                .padding(.top, safeTop)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipped()
        .environment(\.calendarStore, store)
        .environment(\.clock, isKorean ? .previewKorean : .preview)
        .environment(\.prefsStore, PrefsStore(.preview))
    }

    /// Renders the view in dark (`<name>.png`) and light (`<name>-light.png`).
    func render(_ view: some View, size: CGSize, name: String) throws {
        for scheme in [ColorScheme.dark, .light] {
            let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme))
            renderer.proposedSize = ProposedViewSize(size)
            renderer.scale = 2
            let image = try #require(renderer.uiImage, "render \(name)")
            #expect(image.size == size)
            let data = try #require(image.pngData())
            try FileManager.default.createDirectory(at: Self.outDir, withIntermediateDirectories: true)
            let suffix = scheme == .light ? "-light" : ""
            try data.write(to: Self.outDir.appending(path: "\(isKorean ? "ko-" : "")\(name)\(suffix).png"))
        }
    }

    @Test func allTasks() throws {
        let store = InMemoryStore(clock: .preview)
        try render(screen(TasksScreenModel(), store: store, size: Self.large, safeTop: 62), size: Self.large, name: "all-402x874")
        try render(screen(TasksScreenModel(), store: store, size: Self.small, safeTop: 20), size: Self.small, name: "all-375x667")
    }

    /// Largest accessibility text on the smallest phone: rows wrap instead of truncating.
    @Test func accessibilityText() throws {
        let store = InMemoryStore(clock: .preview)
        let size = CGSize(width: 375, height: 1_400)
        try render(screen(TasksScreenModel(), store: store, size: size, safeTop: 20).environment(\.dynamicTypeSize, .accessibility3),
                   size: size, name: "ax3-375")
    }

    @Test func filtered() throws {
        let store = InMemoryStore(clock: .preview)
        try render(screen(TasksScreenModel(filter: CalCategory.workID), store: store, size: Self.large, safeTop: 62),
                   size: Self.large, name: "work-402x874")
        try render(screen(TasksScreenModel(filter: CalCategory.homeID), store: store, size: Self.small, safeTop: 20),
                   size: Self.small, name: "home-375x667")
    }

    @Test func justTickedAndSwipedOpen() throws {
        let store = InMemoryStore(clock: .preview)
        let reply = store.tasks.first { $0.title == "Reply to Mateo’s email" }!
        let flights = store.tasks.first { $0.title == "Book flights to Lisbon" }!
        let call = store.tasks.first { $0.title == "Call Grandma" }!
        let model = TasksScreenModel(openSwipe: .init(id: flights.id, edge: .trailing))
        let ctx = TasksScreenModel.Context(store: store, clock: .preview, showToast: ShowToastAction { _ in },
                                           haptics: false, animate: { $0() })
        model.settleDelay = .seconds(60)
        model.toggleDone(reply, in: ctx)  // stays in place, struck through
        model.openSwipe = .init(id: flights.id, edge: .trailing)
        try render(screen(model, store: store, size: Self.large, safeTop: 62), size: Self.large, name: "ticked-swiped-402x874")
        model.openSwipe = .init(id: call.id, edge: .leading)
        try render(screen(model, store: store, size: Self.large, safeTop: 62), size: Self.large, name: "leading-open-402x874")
        model.settleAll()
    }

    @Test func emptyStates() throws {
        let tasks = InMemoryStore(clock: .preview).tasks.filter { $0.categoryID != CalCategory.healthID }
        let store = InMemoryStore(categories: CalCategory.defaults, events: [], tasks: tasks, calendar: Clock.preview.calendar)
        try render(screen(TasksScreenModel(filter: CalCategory.healthID), store: store, size: Self.large, safeTop: 62),
                   size: Self.large, name: "empty-health-402x874")
        let none = InMemoryStore(categories: CalCategory.defaults, events: [], tasks: [], calendar: Clock.preview.calendar)
        try render(screen(TasksScreenModel(), store: none, size: Self.small, safeTop: 20),
                   size: Self.small, name: "empty-all-375x667")
    }
}
