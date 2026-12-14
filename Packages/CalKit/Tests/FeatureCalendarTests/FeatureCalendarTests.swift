import Testing
import SwiftUI
import UIKit
import CalCore
import CalDesign
@testable import FeatureCalendar

@Suite struct FeatureCalendarTests {
    @Test func moduleLoads() {
        #expect(!FeatureCalendarModule.title.isEmpty)
    }

    // MARK: Copy

    @Test func dayLoadBuckets() {
        #expect(DayLoad(busy: 0) == .open)
        #expect(DayLoad(busy: 1) == .light)
        #expect(DayLoad(busy: 3) == .light)
        #expect(DayLoad(busy: 4) == .full)
    }

    @Test func englishDayLines() {
        let copy = CalendarCopy(language: .english)
        #expect(copy.dayLine(name: "Tuesday", isPast: false, load: .light) == "Tuesday looks easy.")
        #expect(copy.dayLine(name: "Tuesday", isPast: false, load: .open) == "Tuesday is wide open.")
        #expect(copy.dayLine(name: "Monday", isPast: true, load: .light) == "Monday was light.")
        #expect(copy.dayLine(name: "Monday", isPast: true, load: .open) == "Monday was quiet.")
        #expect(copy.eventsPart("2 events", followedByTasks: true) == "2 events")
        #expect(copy.eventsPart("2 events", followedByTasks: false) == "2 events.")
        #expect(copy.andWord == "and")
        #expect(copy.dayLine(name: "Today", isPast: false, load: .full) == "Today is full.")
    }

    @Test func koreanParticles() {
        let copy = CalendarCopy(language: .korean)
        #expect(copy.dayLine(name: "화요일", isPast: false, load: .light) == "화요일은 여유로워요.")
        #expect(copy.dayLine(name: "어제", isPast: true, load: .open) == "어제는 조용했어요.")
        #expect(copy.eventsPart("일정 2개", followedByTasks: true) == "일정 2개,")
        #expect(copy.dayLine(name: "오늘", isPast: false, load: .full) == "오늘은 바빠요.")
        #expect(CalendarCopy.topicParticle(after: "오늘") == "은")
        #expect(copy.andWord == nil)
    }

    /// Every Calendar string comes from `CalendarCopy` (clock.locale), in 해요체, with "종일".
    @Test func screenStrings() {
        let en = CalendarCopy(language: .english), ko = CalendarCopy(locale: Locale(identifier: "ko_KR"))
        #expect(ko.allDay == "종일")
        #expect(en.allDay == "All day")
        #expect(ko.markDone("A", isDone: true) == "완료 취소: A")
        #expect(en.markDone("A", isDone: false) == "Mark done: A")
        #expect([ko.openEventHint, ko.openTaskHint, ko.viewHint, ko.monthPickerHint]
                == ["일정을 열어요", "할 일을 열어요", "자세히 보여 줘요", "월 선택 창을 열어요"])
        #expect(!([ko.openEventHint, ko.openTaskHint, ko.viewHint, ko.monthPickerHint].contains { $0.hasSuffix("니다") }))
        #expect([en.today, en.previousYear, en.nextYear, en.nothingPlanned] == ["Today", "Previous year", "Next year", "Nothing planned"])
        #expect([ko.today, ko.previousYear, ko.nextYear, ko.nothingPlanned] == ["오늘", "이전 해", "다음 해", "계획 없음"])
    }

    @MainActor @Test func sentenceForSampleDays() {
        let clock = Clock.preview
        let store = InMemoryStore(clock: clock)
        let color: (CalCategory.ID) -> Color = { _ in .white }

        let today = DayAgenda(day: clock.today, store: store)
        let text = plain(DaySentence.tokens(for: today, clock: clock, color: color))
        #expect(text.hasPrefix("Today "))

        // A day far from the sample data is empty.
        let empty = DayAgenda(day: clock.day(clock.today, plus: 300), events: [], tasks: [])
        let emptyText = plain(DaySentence.tokens(for: empty, clock: clock, color: color))
        #expect(emptyText.hasSuffix("is wide open. Tap + to plan something."))

        let past = DayAgenda(day: clock.day(clock.today, plus: -300), events: [], tasks: [])
        #expect(plain(DaySentence.tokens(for: past, clock: clock, color: color)).hasSuffix("was quiet. Nothing was planned."))
    }

    /// The day sentence stays within two lines (and never wider than the screen) on every sample
    /// day around today, in English and Korean, at 402 and 375 pt.
    @MainActor @Test(arguments: [402.0, 375.0], ["en", "ko"])
    func sentenceFitsTwoLines(screen: Double, language: String) {
        let clock = language == "ko" ? Clock.previewKorean : Clock.preview
        let store = InMemoryStore(clock: clock)
        let width = CGFloat(screen) - 2 * CalMetrics.gutter
        for offset in -7...14 {
            let agenda = DayAgenda(day: clock.day(clock.today, plus: offset), store: store)
            let size = Self.measure(DaySentence(agenda: agenda), width: width, clock: clock, store: store)
            #expect(size.height <= 2 * 36 + 1, "\(language) \(screen) day \(offset): \(size.height)")
            #expect(size.width <= width + 0.5)
            // Which ladder step each variant needs (for the report).
            let heights = DaySentence.ladder.map { step in
                Self.measure(SentenceHeadline(DaySentence.tokens(for: agenda, clock: clock, beads: step.beads,
                                                                 color: { _ in .white }), style: step.style),
                             width: width, clock: clock, store: store).height
            }
            let chosen = heights.indices.first { DaySentence.ladder[$0].style.lineHeight * 2 + 1 >= heights[$0] } ?? -1
            if chosen != 0 {
                print("SENTENCE \(language) \(Int(screen)) day \(offset): step \(chosen) heights \(heights)")
            }
        }
    }

    /// Worst cases: every weekday name (past, today, tomorrow, future), crowded counts up to three
    /// digits, at 375 and 402 pt, English and Korean, default to xxxLarge text. The sentence never
    /// runs wider than the screen or past two lines.
    @MainActor @Test(arguments: [375.0, 402.0], ["en", "ko"])
    func crowdedSentenceNeverOverflows(screen: Double, language: String) {
        let clock = language == "ko" ? Clock.previewKorean : Clock.preview
        let store = InMemoryStore(clock: clock, sample: false)
        let width = CGFloat(screen) - 2 * CalMetrics.gutter
        let cats = CalCategory.defaults.map(\.id)
        func agenda(_ offset: Int, events: Int, tasks: Int) -> DayAgenda {
            let day = clock.day(clock.today, plus: offset)
            let evs = (0..<events).map { i in
                CalEvent(title: "Event \(i)", start: clock.date(on: day, minutes: 480 + i * 5),
                         end: clock.date(on: day, minutes: 480 + i * 5 + (i % 3 + 1) * 30),
                         categoryID: cats[i % cats.count])
            }
            let tks = (0..<tasks).map { i in CalTask(title: "Task \(i)", dueDay: day, categoryID: cats[i % cats.count]) }
            return DayAgenda(day: day, events: evs, tasks: tks)
        }
        let loads = [(1, 0), (0, 1), (3, 5), (8, 8), (12, 0), (0, 12), (12, 12), (25, 40), (120, 140)]
        for size in [DynamicTypeSize.large, .xLarge, .xxxLarge] {
            let cap = 2 * CalTextStyle.headline.scaled(for: size).lineHeight + 1
            for offset in [-9, -8, -7, -6, -5, -4, -3, -1, 0, 1, 2, 3, 4, 5, 6, 30] {
                for (e, t) in loads {
                    let a = agenda(offset, events: e, tasks: t)
                    let measured = Self.measure(DaySentence(agenda: a).environment(\.dynamicTypeSize, size),
                                                width: width, clock: clock, store: store)
                    #expect(measured.height >= CalTextStyle.headline.lineHeight * 0.7)
                    #expect(measured.height <= cap, "\(language) \(screen) \(size) day \(offset) \(e)/\(t): \(measured.height) > \(cap)")
                    #expect(measured.width <= width + 0.5, "\(language) \(screen) \(size) day \(offset) \(e)/\(t): width \(measured.width)")
                }
            }
        }
    }

    /// The last rung drops beads and rings but keeps every word.
    @MainActor @Test func wordsOnlyRungKeepsTheCounts() {
        let clock = Clock.preview
        let cat = CalCategory.defaults[0].id
        let day = clock.today
        let a = DayAgenda(day: day,
                          events: [CalEvent(title: "A", start: clock.date(on: day, minutes: 600),
                                            end: clock.date(on: day, minutes: 660), categoryID: cat)],
                          tasks: [CalTask(title: "B", dueDay: day, categoryID: cat)])
        let tokens = DaySentence.tokens(for: a, clock: clock, beads: .none, color: { _ in .white })
        #expect(plain(tokens) == "Today looks easy. 1 event and 1 task.")
        #expect(!tokens.contains { if case .beads = $0 { true } else { false } })
        #expect(DaySentence.ladder.last?.beads == DaySentence.BeadStyle.none)
    }

    @MainActor static func measure<V: View>(_ view: V, width: CGFloat, clock: Clock, store: InMemoryStore) -> CGSize {
        let host = UIHostingController(rootView: view
            .environment(\.clock, clock)
            .environment(\.calendarStore, store)
            .environment(\.locale, clock.locale))
        return host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
    }

    @Test func monthGridHonoursWeekStart() {
        var prefs = Prefs.preview
        prefs.weekStart = 1
        let sunday = Clock.fixed(at: SampleData.previewNow, prefs: prefs)
        let monday = Clock.preview
        #expect(sunday.orderedWeekdaySymbols(.veryShort).first == "S")
        #expect(monday.orderedWeekdaySymbols(.veryShort).first == "M")
        // Jan 2026 starts on a Thursday: 3 leading days from Monday, 4 from Sunday.
        #expect(monday.monthGrid(SampleData.previewNow).prefix { !$0.isInMonth }.count == 3)
        #expect(sunday.monthGrid(SampleData.previewNow).prefix { !$0.isInMonth }.count == 4)
    }

    private func plain(_ tokens: [SentenceToken]) -> String {
        tokens.compactMap { token -> String? in
            switch token {
            case .words(let t, _): t
            case .phrase(let inner): plain(inner)
            default: nil
            }
        }
        .joined(separator: " ")
    }
}

// MARK: - Snapshots

/// Renders the Calendar with `ImageRenderer` into `Packages/CalKit/.build/snapshots/calendar/`.
/// Liquid Glass and ScrollView don't render there, so the bar shows without its glass and the
/// content is laid out unscrolled; the test is for layout, type and colour, not for chrome.
@MainActor @Suite struct CalendarSnapshots {
    nonisolated static let outDir: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent(".build/snapshots/calendar", isDirectory: true)

    nonisolated struct Shot: Sendable {
        var name: String
        var size: CGSize
        var dayOffset = 0
        var clock = Clock.preview
        var locale = Locale(identifier: "en_US")
        var typeSize: DynamicTypeSize = .large
        var pickerOpen = false
        /// A crowded today: long titles, all-day + multi-day events, a read-only holiday, many events.
        var crowded = false
    }

    nonisolated static let shots: [Shot] = [
        Shot(name: "402-today", size: CGSize(width: 402, height: 874)),
        Shot(name: "375-today", size: CGSize(width: 375, height: 667)),
        Shot(name: "402-future", size: CGSize(width: 402, height: 874), dayOffset: 4),
        Shot(name: "402-past", size: CGSize(width: 402, height: 874), dayOffset: -3),
        Shot(name: "402-empty", size: CGSize(width: 402, height: 874), dayOffset: 30),
        Shot(name: "402-picker", size: CGSize(width: 402, height: 874), pickerOpen: true),
        Shot(name: "402-korean", size: CGSize(width: 402, height: 874), clock: .previewKorean,
             locale: Locale(identifier: "ko_KR")),
        Shot(name: "375-sunday-start", size: CGSize(width: 375, height: 667),
             clock: .fixed(at: SampleData.previewNow, prefs: Prefs(name: "Noor", weekStart: 1, hour24: false))),
        Shot(name: "375-korean", size: CGSize(width: 375, height: 667), clock: .previewKorean,
             locale: Locale(identifier: "ko_KR")),
        Shot(name: "402-yesterday", size: CGSize(width: 402, height: 874), dayOffset: -1),
        Shot(name: "375-yesterday", size: CGSize(width: 375, height: 667), dayOffset: -1),
        Shot(name: "402-korean-yesterday", size: CGSize(width: 402, height: 874), dayOffset: -1,
             clock: .previewKorean, locale: Locale(identifier: "ko_KR")),
        Shot(name: "375-korean-yesterday", size: CGSize(width: 375, height: 667), dayOffset: -1,
             clock: .previewKorean, locale: Locale(identifier: "ko_KR")),
        Shot(name: "375-korean-plus2", size: CGSize(width: 375, height: 667), dayOffset: 2,
             clock: .previewKorean, locale: Locale(identifier: "ko_KR")),
        Shot(name: "375-ax-xxxl", size: CGSize(width: 375, height: 1100), typeSize: .accessibility2),
        Shot(name: "375-ax-xl", size: CGSize(width: 375, height: 1300), typeSize: .accessibility3),
        Shot(name: "375-crowded", size: CGSize(width: 375, height: 900), crowded: true),
        Shot(name: "375-korean-crowded", size: CGSize(width: 375, height: 900), clock: .previewKorean,
             locale: Locale(identifier: "ko_KR"), crowded: true),
        Shot(name: "402-24h-readonly", size: CGSize(width: 402, height: 874),
             clock: .fixed(at: SampleData.previewNow, prefs: Prefs(name: "Noor", weekStart: 2, hour24: true)),
             crowded: true),
    ]

    /// Extra events for `crowded` shots on top of the sample day.
    static func crowd(_ store: InMemoryStore, clock: Clock) {
        let today = clock.today
        let work = CalCategory.workID, home = CalCategory.homeID
        store.save(CalEvent(title: "Quarterly planning offsite with the whole product and design team",
                            start: clock.date(on: today, minutes: 13 * 60), end: clock.date(on: today, minutes: 17 * 60),
                            categoryID: work))
        store.save(CalEvent(title: "Family trip", start: clock.day(today, plus: -1),
                            end: clock.day(today, plus: 3), isAllDay: true, categoryID: home))
        store.save(CalEvent(title: "Night shift", start: clock.date(on: clock.day(today, plus: -1), minutes: 22 * 60),
                            end: clock.date(on: today, minutes: 2 * 60), categoryID: CalCategory.healthID))
        store.save(CalEvent(title: "Public holiday", start: today, end: clock.day(today, plus: 1), isAllDay: true,
                            categoryID: CalCategory.personalID, isReadOnly: true))
        for i in 0..<4 {
            store.save(CalEvent(title: "Check-in \(i + 1)", start: clock.date(on: today, minutes: 18 * 60 + i * 30),
                                end: clock.date(on: today, minutes: 18 * 60 + i * 30 + 25), categoryID: work))
        }
    }

    @Test(arguments: shots.map(\.name))
    func render(_ name: String) throws {
        let shot = try #require(Self.shots.first { $0.name == name })
        try FileManager.default.createDirectory(at: Self.outDir, withIntermediateDirectories: true)
        for scheme in [ColorScheme.dark, .light] {
            try render(shot, scheme: scheme)
        }
    }

    func render(_ shot: Shot, scheme: ColorScheme) throws {
        let name = shot.name + (scheme == .light ? "-light" : "")
        let store = InMemoryStore(clock: shot.clock)
        if shot.crowded { Self.crowd(store, clock: shot.clock) }
        let day = shot.clock.day(shot.clock.today, plus: shot.dayOffset)

        let view = ZStack(alignment: .top) {
            CalColor.bg
            CalendarView(selection: .constant(day), scrolls: false, pickerOpen: shot.pickerOpen)
                .padding(.top, 62)
        }
        .frame(width: shot.size.width, height: shot.size.height, alignment: .top)
        .clipped()
        .environment(\.calendarStore, store)
        .environment(\.clock, shot.clock)
        .environment(\.locale, shot.locale)
        .environment(\.dynamicTypeSize, shot.typeSize)
        .environment(\.colorScheme, scheme)
        .environment(\.calendarFlatGlass, true)

        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(shot.size)
        let image = try #require(renderer.uiImage)
        let data = try #require(image.pngData())
        try data.write(to: Self.outDir.appendingPathComponent("\(name).png"))
        #expect(image.size == shot.size)
    }
}
