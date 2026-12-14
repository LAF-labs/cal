import SwiftUI
import Testing
import UIKit
import CalCore
import CalDesign
@testable import FeatureToday

/// Renders the Today screen into PNGs under `Packages/CalKit/.build/snapshots/today/` for visual
/// comparison with the prototype (first phone in `prototype/app.html`). They are not golden
/// images: the test checks that each render produced a non-empty bitmap of the right size.
@MainActor
@Suite(.serialized) struct TodaySnapshotTests {
    static let directory: URL = {
        // …/Packages/CalKit/Tests/FeatureTodayTests/TodaySnapshotTests.swift → …/Packages/CalKit
        let package = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return package.appending(path: ".build/snapshots/today", directoryHint: .isDirectory)
    }()

    struct Variant {
        var name: String
        var size = CGSize(width: 402, height: 874)
        /// Status-bar safe area (62 on iPhone 17 Pro, 20 on iPhone SE).
        var top: CGFloat = 62
        var clock = Clock.preview
        var prefs = Prefs.preview
        var store: InMemoryStore? = nil
        var typeSize = DynamicTypeSize.large
        var expanded = false
        /// A week of mixed sample weather from today (today: sunny); false = no forecast, the
        /// headline falls back to the schedule line.
        var weather = true
    }

    /// Renders `v` in dark (`<name>.png`) and light (`<name>-light.png`).
    @discardableResult
    func render(_ v: Variant) throws -> [URL] {
        try [ColorScheme.dark, .light].map { try render(v, scheme: $0) }
    }

    func render(_ v: Variant, scheme: ColorScheme) throws -> URL {
        try Self.write(png(v, scheme: scheme), name: v.name + (scheme == .light ? "-light" : ""))
    }

    static func write(_ data: Data, name: String) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: name + ".png")
        try data.write(to: url)
        return url
    }

    func png(_ v: Variant, scheme: ColorScheme) throws -> Data {
        let store = v.store ?? InMemoryStore(clock: v.clock)
        let weather = v.weather ? TodayWeather(source: FixedForecastSource.sampleWeek(from: v.clock.today, clock: v.clock)) : nil
        let view = ZStack(alignment: .top) {
            ScreenBackground()
            TodayContent(now: v.clock.now(), expanded: v.expanded)
                .padding(.horizontal, CalMetrics.gutter)
                .padding(.top, v.top + TodaySpacing.top)
                .fixedSize(horizontal: false, vertical: true) // as in the scroll view: ideal height
        }
        .frame(width: v.size.width, height: v.size.height, alignment: .top)
        .clipped()
        .environment(\.calendarStore, store)
        .environment(\.clock, v.clock)
        .environment(\.prefsStore, PrefsStore(v.prefs))
        .environment(\.dynamicTypeSize, v.typeSize)
        .environment(\.todayScale, TodayScale(v.typeSize))
        .environment(\.colorScheme, scheme)
        .environment(\.todayWeather, weather)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(v.size)
        let image = try #require(renderer.uiImage)
        #expect(image.size == v.size)
        return try #require(image.pngData())
    }

    /// No forecast (no permission, offline): the short schedule line, EN and KO.
    @Test func noWeatherFallback() throws {
        try render(Variant(name: "today-402-noweather", weather: false))
        try render(Variant(name: "today-402-noweather-ko", clock: .previewKorean, weather: false))
    }

    /// Owner, 2026-12-14: "Do not disturb 삭제". An event flagged Do not disturb renders exactly
    /// like the same event without the flag (no chip under it).
    @Test func doNotDisturbChipIsGone() throws {
        let clock = Clock.preview
        let today = clock.today
        func store(dnd: Bool) -> InMemoryStore {
            let event = CalEvent(title: "Deep work", start: clock.date(on: today, minutes: 600),
                                 end: clock.date(on: today, minutes: 690), categoryID: CalCategory.workID, doNotDisturb: dnd)
            return InMemoryStore(categories: CalCategory.defaults, events: [event], tasks: [], calendar: clock.calendar)
        }
        let flagged = try png(Variant(name: "dnd", store: store(dnd: true)), scheme: .dark)
        let plain = try png(Variant(name: "dnd", store: store(dnd: false)), scheme: .dark)
        #expect(flagged == plain)
    }

    @Test func prototypeState402() throws {
        try render(Variant(name: "today-402x874"))
    }

    @Test func prototypeState375() throws {
        try render(Variant(name: "today-375x667", size: CGSize(width: 375, height: 667), top: 20))
    }

    @Test func expanded() throws {
        try render(Variant(name: "today-402-expanded", size: CGSize(width: 402, height: 1100), expanded: true))
    }

    @Test func korean() throws {
        try render(Variant(name: "today-402-ko", clock: .previewKorean))
    }

    @Test func noNameTwelveHourAfternoon() throws {
        let at = Clock.preview.date(on: Clock.preview.today, minutes: 14 * 60 + 40)
        let prefs = Prefs(name: "", weekStart: 1, hour24: false)
        let clock = Clock.fixed(at: at, prefs: prefs)
        try render(Variant(name: "today-402-afternoon-12h", clock: clock, prefs: prefs,
                               store: InMemoryStore(clock: .preview)))
    }

    @Test func emptyDay() throws {
        let store = InMemoryStore(clock: .preview, sample: false)
        try render(Variant(name: "today-402-empty", store: store))
    }

    @Test func busyDayWithAllDayAndOverlaps() throws {
        let clock = Clock.preview
        let today = clock.today
        func ev(_ t: String, _ s: Int, _ e: Int, _ c: CalCategory.ID, allDay: Bool = false) -> CalEvent {
            CalEvent(title: t, start: clock.date(on: today, minutes: s), end: clock.date(on: today, minutes: e),
                     isAllDay: allDay, categoryID: c)
        }
        let events = [
            ev("Mom’s birthday", 0, 1440, CalCategory.homeID, allDay: true),
            ev("Public holiday", 0, 1440, CalCategory.personalID, allDay: true),
            ev("Standup", 540, 555, CalCategory.workID),
            ev("Design review", 545, 600, CalCategory.workID),
            ev("Dentist", 560, 590, CalCategory.healthID),
            ev("Lunch with Sam", 750, 810, CalCategory.personalID),
        ]
        let store = InMemoryStore(categories: CalCategory.defaults, events: events,
                                  tasks: SampleData.tasks(anchor: clock.now(), calendar: clock.calendar),
                                  calendar: clock.calendar)
        try render(Variant(name: "today-402-busy", store: store))
    }

    /// After ticking "Reply to Mateo’s email": its ring leaves the headline (5 → 4 tasks) and the
    /// row stays on the card, struck through.
    @Test func afterTicking() throws {
        let store = InMemoryStore(clock: .preview)
        let task = try #require(store.tasks(on: Clock.preview.today).first { !$0.isDone })
        store.toggleDone(task)
        try render(Variant(name: "today-402-ticked", store: store))
    }

    @Test func accessibilityXXXLarge() throws {
        try render(Variant(name: "today-402-xxxLarge", size: CGSize(width: 402, height: 1500), typeSize: .xxxLarge))
    }

    @Test func accessibilityXL375() throws {
        try render(Variant(name: "today-375-axXL", size: CGSize(width: 375, height: 2200), top: 20, typeSize: .accessibility3))
    }

    /// Long titles, an all-day multi-day trip, a read-only holiday, an overnight event that began
    /// yesterday, a crowded evening, 24-hour time and a Sunday week start.
    @Test func crowdedDay() throws {
        let prefs = Prefs(name: "Noor", weekStart: 1, hour24: true)
        let clock = Clock.fixed(at: SampleData.previewNow, prefs: prefs)
        let today = clock.today
        let store = InMemoryStore(clock: clock)
        store.save(CalEvent(title: "Quarterly planning offsite with the whole product and design team",
                            start: clock.date(on: today, minutes: 13 * 60), end: clock.date(on: today, minutes: 17 * 60),
                            categoryID: CalCategory.workID))
        store.save(CalEvent(title: "Family trip", start: clock.day(today, plus: -1), end: clock.day(today, plus: 3),
                            isAllDay: true, categoryID: CalCategory.homeID))
        store.save(CalEvent(title: "Public holiday", start: today, end: clock.day(today, plus: 1), isAllDay: true,
                            categoryID: CalCategory.personalID, isReadOnly: true))
        store.save(CalEvent(title: "Night shift", start: clock.date(on: clock.day(today, plus: -1), minutes: 22 * 60),
                            end: clock.date(on: today, minutes: 2 * 60), categoryID: CalCategory.healthID))
        for i in 0..<5 {
            store.save(CalEvent(title: "Check-in \(i + 1)", start: clock.date(on: today, minutes: 18 * 60 + i * 20),
                                end: clock.date(on: today, minutes: 18 * 60 + i * 20 + 30), categoryID: CalCategory.workID))
        }
        try render(Variant(name: "today-375-crowded", size: CGSize(width: 375, height: 1500), top: 20,
                           clock: clock, prefs: prefs, store: store))
        try render(Variant(name: "today-402-crowded-ko", size: CGSize(width: 402, height: 1500),
                           clock: .fixed(at: SampleData.previewNow, prefs: prefs, locale: Locale(identifier: "ko_KR")),
                           prefs: prefs, store: store))
    }

    @Test func accessibilityXXXLarge375() throws {
        try render(Variant(name: "today-375-xxxLarge", size: CGSize(width: 375, height: 1500), top: 20, typeSize: .xxxLarge))
    }
}

