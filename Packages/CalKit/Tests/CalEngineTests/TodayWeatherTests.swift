import Foundation
import Testing
import CalCore
@testable import CalEngine

// The Today headline's weather sentence (owner, 2026-12-14: "오늘은 흐려요, 내일은 비와요, 28일은
// 눈와요나 추워요", no name) and its schedule-line fallback. Live WeatherKit isn't reachable from
// tests; everything here runs on fixed forecasts.

@Suite struct WeatherWordTests {
    func day(_ sky: DayForecast.Sky, high: Double = 12, low: Double = 4, chance: Double = 0,
             _ precipitation: DayForecast.Precipitation = .none) -> DayForecast {
        DayForecast(year: 2026, month: 1, day: 23, sky: sky, highC: high, lowC: low,
                    precipitationChance: chance, precipitation: precipitation)
    }

    @Test func eachWord() {
        #expect(day(.clear).word == .clear)
        #expect(day(.partlyCloudy).word == .clear)
        #expect(day(.cloudy).word == .cloudy)
        #expect(day(.rain, chance: 0.8, .rain).word == .rain)
        #expect(day(.snow, high: 1, low: -3, chance: 0.7, .snow).word == .snow)
        #expect(day(.clear, high: 2, low: -4).word == .cold)
        #expect(day(.clear, high: 31, low: 23).word == .hot)
    }

    /// Snow beats cold, rain beats heat; a likely shower on a clear-sky day is still rain.
    @Test func mostSalientWins() {
        #expect(day(.snow, high: -5, low: -12, chance: 0.9, .snow).word == .snow)
        #expect(day(.rain, high: 33, low: 25, chance: 0.6, .rain).word == .rain)
        #expect(day(.clear, chance: 0.5, .rain).word == .rain)
        #expect(day(.cloudy, high: -1, low: -8).word == .cold)
        #expect(day(.cloudy, high: 32, low: 24).word == .hot)
    }

    /// A rainy sky with a low chance reads as cloudy, not rain.
    @Test func unlikelyRainIsCloudy() {
        #expect(day(.rain, chance: 0.2, .rain).word == .cloudy)
        #expect(day(.snow, high: 6, low: 1, chance: 0.1, .snow).word == .cloudy)
    }

    @Test func thresholds() {
        #expect(day(.clear, high: DayForecast.coldHigh, low: 0).word == .cold)
        #expect(day(.clear, high: DayForecast.coldHigh + 1, low: DayForecast.coldLow).word == .cold)
        #expect(day(.clear, high: DayForecast.coldHigh + 1, low: DayForecast.coldLow + 1).word == .clear)
        #expect(day(.clear, high: DayForecast.hotHigh, low: 20).word == .hot)
        #expect(day(.clear, high: DayForecast.hotHigh - 1, low: 20).word == .clear)
    }
}

@Suite struct WeatherSentenceTests {
    let en = TodayCopy(clock: .preview)          // Fri 23 Jan 2026, en_US
    let ko = TodayCopy(clock: .previewKorean)
    let clock = Clock.preview
    var today: Date { clock.today }

    func forecast(_ sky: DayForecast.Sky, high: Double = 12, low: Double = 4, chance: Double = 0,
                  _ precipitation: DayForecast.Precipitation = .none) -> DayForecast {
        DayForecast(year: 2026, month: 1, day: 23, sky: sky, highC: high, lowC: low,
                    precipitationChance: chance, precipitation: precipitation)
    }

    var samples: [(WeatherWord, DayForecast)] {
        [(.clear, forecast(.clear)), (.cloudy, forecast(.cloudy)), (.rain, forecast(.rain, chance: 0.8, .rain)),
         (.snow, forecast(.snow, high: 1, low: -3, chance: 0.7, .snow)), (.cold, forecast(.clear, high: 0, low: -8)),
         (.hot, forecast(.clear, high: 32, low: 24))]
    }

    /// Line 1 only (line 2 is the temperatures).
    func firstLine(_ copy: TodayCopy, _ f: DayForecast, plus days: Int) -> String {
        let pieces = copy.weatherSentence(f, day: clock.day(today, plus: days), today: today)
        let line = Array(pieces.prefix { $0 != .lineBreak })
        return TodayCopy.plainText(line)
    }

    @Test func koreanEachWordToday() {
        let expected: [WeatherWord: String] = [
            .clear: "오늘은 맑아요.", .cloudy: "오늘은 흐려요.", .rain: "오늘은 비 와요.",
            .snow: "오늘은 눈 와요.", .cold: "오늘은 추워요.", .hot: "오늘은 더워요.",
        ]
        for (word, f) in samples { #expect(firstLine(ko, f, plus: 0) == expected[word]) }
    }

    @Test func englishEachWordToday() {
        let expected: [WeatherWord: String] = [
            .clear: "It’s sunny today.", .cloudy: "It’s cloudy today.", .rain: "It’ll rain today.",
            .snow: "It’ll snow today.", .cold: "It’s cold today.", .hot: "It’s hot today.",
        ]
        for (word, f) in samples { #expect(firstLine(en, f, plus: 0) == expected[word]) }
    }

    /// 오늘 / 내일 / 모레 / N일 (within the week), M월 N일 beyond; today / tomorrow / weekday / date.
    @Test func relativeDays() {
        let rain = forecast(.rain, chance: 0.8, .rain), cloudy = forecast(.cloudy)
        #expect(firstLine(ko, cloudy, plus: 1) == "내일은 흐려요.")
        #expect(firstLine(ko, rain, plus: 2) == "모레는 비 와요.")
        #expect(firstLine(ko, rain, plus: 5) == "28일은 비 와요.")      // Wed 28 Jan
        #expect(firstLine(ko, rain, plus: 9) == "2월 1일은 비 와요.")
        #expect(firstLine(en, cloudy, plus: 1) == "It’ll be cloudy tomorrow.")
        #expect(firstLine(en, rain, plus: 2) == "It’ll rain on Sunday.")
        #expect(firstLine(en, cloudy, plus: 5) == "It’ll be cloudy on Wednesday.")
        #expect(firstLine(en, cloudy, plus: 9) == "It’ll be cloudy on Feb 1.")
    }

    /// The condition word is the one primary piece; the rest is muted.
    @Test func onlyTheWeatherWordIsPrimary() {
        for copy in [en, ko] {
            let pieces = copy.weatherSentence(forecast(.cloudy), day: today, today: today)
            let primary = pieces.compactMap { if case .words(let t, false) = $0 { t } else { nil } }
            #expect(primary.count == 1)
            #expect(primary[0].contains("흐려요") || primary[0] == "cloudy")
        }
    }

    /// Line 2: high and low in the locale's unit (°C in Korea, °F in the US).
    @Test func temperatureLine() {
        let f = forecast(.cloudy, high: 4, low: -3)
        #expect(ko.temperatures(f) == "최고 4° · 최저 -3°" || ko.temperatures(f) == "최고 4° · 최저 −3°")
        #expect(en.temperatures(f) == "High 39° · Low 27°")
        let pieces = ko.weatherSentence(f, day: today, today: today)
        #expect(pieces.firstIndex(of: .lineBreak) == 2)
        #expect(pieces.last == .words(ko.temperatures(f), muted: true))
    }
}

@Suite struct ScheduleLineTests {
    let en = TodayCopy(clock: .preview)
    let ko = TodayCopy(clock: .previewKorean)
    let clock = Clock.preview
    var today: Date { clock.today }

    func text(_ copy: TodayCopy, plus days: Int = 0, _ events: Int, _ tasks: Int) -> String {
        TodayCopy.plainText(copy.scheduleLine(day: clock.day(today, plus: days), today: today, events: events, openTasks: tasks))
    }

    @Test func korean() {
        #expect(text(ko, 3, 2) == "오늘은 일정 3개, 할 일 2개 있어요.")
        #expect(text(ko, 3, 0) == "오늘은 일정 3개 있어요.")
        #expect(text(ko, 0, 2) == "오늘은 할 일 2개 있어요.")
        #expect(text(ko, 0, 0) == "오늘은 일정이 없어요.")
        #expect(text(ko, plus: 1, 1, 0) == "내일은 일정 1개 있어요.")
        #expect(text(ko, plus: 2, 0, 0) == "모레는 일정이 없어요.")
        #expect(text(ko, plus: -1, 2, 0) == "어제는 일정 2개 있었어요.")
        #expect(text(ko, plus: -3, 0, 0) == "20일은 일정이 없었어요.")
    }

    @Test func english() {
        #expect(text(en, 3, 2) == "3 events and 2 tasks today.")
        #expect(text(en, 1, 0) == "1 event today.")
        #expect(text(en, 0, 1) == "1 task today.")
        #expect(text(en, 0, 0) == "Nothing planned today.")
        #expect(text(en, plus: 1, 2, 0) == "2 events tomorrow.")
        #expect(text(en, plus: -1, 0, 0) == "Nothing planned yesterday.")
        #expect(text(en, plus: 3, 0, 4) == "4 tasks on Monday.")
    }

    /// Short: one line of pieces, beads stay with their counts.
    @Test func keepsBeadsWithCountsAndHasNoBreak() {
        for copy in [en, ko] {
            let pieces = copy.scheduleLine(day: today, today: today, events: 3, openTasks: 5)
            #expect(!pieces.contains(.lineBreak))
            let groups = TodayHeadline.grouped(pieces)
            #expect(groups.filter { if case .pair = $0 { true } else { false } }.count == 2)
        }
    }
}

@MainActor
@Suite struct TodayHeadlineWeatherTests {
    let clock = Clock.preview
    var today: Date { clock.today }
    var copy: TodayCopy { TodayCopy(clock: clock) }

    func cloudy(on day: Date) -> DayForecast {
        DayForecast(on: day, calendar: clock.calendar, sky: .cloudy, highC: 8, lowC: 2)
    }

    @Test func forecastMakesTheWeatherSentenceWithoutAName() {
        let h = TodayHeadline(day: today, now: clock.now(), forecast: cloudy(on: today), dayEvents: [], dayTasks: [],
                              clock: clock, copy: copy)
        #expect(h.icon == .weather(.cloudy))
        #expect(h.showsWeatherCredit)
        #expect(h.spoken.hasPrefix("It’s cloudy today."))
        #expect(!h.spoken.contains("Noor") && !h.spoken.contains("Good morning"))
    }

    @Test func noForecastFallsBackToTheScheduleLine() {
        let store = InMemoryStore(clock: clock)
        let h = TodayHeadline(day: today, now: clock.now(), forecast: nil, dayEvents: store.events(on: today),
                              dayTasks: store.tasks(on: today), clock: clock, copy: copy)
        #expect(h.forecast == nil && !h.showsWeatherCredit)
        #expect(h.icon == .sun)
        #expect(h.spoken.hasSuffix("today."))
        #expect(!h.spoken.contains("Noor"))
    }

    /// Past days never show weather, even with a forecast in hand.
    @Test func pastDayIgnoresForecast() {
        let yesterday = clock.day(today, plus: -1)
        let h = TodayHeadline(day: yesterday, now: clock.now(), forecast: cloudy(on: yesterday), dayEvents: [], dayTasks: [],
                              clock: clock, copy: copy)
        #expect(h.forecast == nil)
        #expect(h.icon == nil)
        #expect(h.spoken == "Nothing planned yesterday.")
    }
}

@MainActor
@Suite struct TodayWeatherCacheTests {
    let clock = Clock.preview
    var now: Date { clock.now() }

    func snapshot(fetched: Date) -> ForecastSnapshot {
        ForecastSnapshot(days: (0..<7).map {
            DayForecast(on: clock.day(clock.today, plus: $0), calendar: clock.calendar, sky: .cloudy, highC: 8, lowC: 2)
        }, fetchedAt: fetched)
    }

    @Test func refreshRule() {
        let cal = clock.calendar
        #expect(TodayWeather.needsRefresh(snapshot: nil, status: .idle, lastAttempt: nil, now: now, calendar: cal))
        let fresh = snapshot(fetched: now.addingTimeInterval(-10 * 60))
        #expect(!TodayWeather.needsRefresh(snapshot: fresh, status: .ready, lastAttempt: nil, now: now, calendar: cal))
        let old = snapshot(fetched: now.addingTimeInterval(-TodayWeather.maxAge - 1))
        #expect(TodayWeather.needsRefresh(snapshot: old, status: .ready, lastAttempt: nil, now: now, calendar: cal))
        // Fetched yesterday evening: a new day refreshes even under maxAge.
        let lastNight = snapshot(fetched: clock.today.addingTimeInterval(-60))
        #expect(TodayWeather.needsRefresh(snapshot: lastNight, status: .ready, lastAttempt: nil,
                                          now: clock.today.addingTimeInterval(60), calendar: cal))
        // Backs off after a failure or a "no".
        #expect(!TodayWeather.needsRefresh(snapshot: nil, status: .failed, lastAttempt: now.addingTimeInterval(-60),
                                           now: now, calendar: cal))
        #expect(!TodayWeather.needsRefresh(snapshot: nil, status: .notAllowed, lastAttempt: now.addingTimeInterval(-60),
                                           now: now, calendar: cal))
        #expect(TodayWeather.needsRefresh(snapshot: nil, status: .failed,
                                          lastAttempt: now.addingTimeInterval(-TodayWeather.retryAfter - 1), now: now, calendar: cal))
    }

    /// The saved snapshot shows at once (first frame); past days and stale snapshots show nothing.
    @Test func savedSnapshotServesDays() {
        let weather = TodayWeather(source: FixedForecastSource(snapshot: snapshot(fetched: now.addingTimeInterval(-60))))
        #expect(weather.status == .ready)
        #expect(weather.forecast(for: clock.today, now: now, clock: clock) != nil)
        #expect(weather.forecast(for: clock.day(clock.today, plus: 6), now: now, clock: clock) != nil)
        #expect(weather.forecast(for: clock.day(clock.today, plus: 7), now: now, clock: clock) == nil)
        #expect(weather.forecast(for: clock.day(clock.today, plus: -1), now: now, clock: clock) == nil)
        #expect(weather.forecast(for: clock.today, now: now.addingTimeInterval(TodayWeather.showFor), clock: clock) == nil)
    }

    @Test func refreshFetchesThenNotAllowedClears() async {
        let weather = TodayWeather(source: FixedForecastSource(snapshot: snapshot(fetched: now), savesSnapshot: false))
        #expect(weather.snapshot == nil)
        await weather.refresh(now: now, clock: clock)
        #expect(weather.status == .ready)
        #expect(weather.forecast(for: clock.today, now: now, clock: clock) != nil)

        let denied = TodayWeather(source: FixedForecastSource(snapshot: snapshot(fetched: now.addingTimeInterval(-2 * 3600)),
                                                              error: .notAllowed))
        await denied.refresh(now: now, clock: clock)
        #expect(denied.status == .notAllowed)
        #expect(denied.snapshot == nil)
    }

    /// Offline: a failed refresh keeps the snapshot it had.
    @Test func failureKeepsUsableSnapshot() async {
        let old = snapshot(fetched: now.addingTimeInterval(-2 * 3600))
        let weather = TodayWeather(source: FixedForecastSource(snapshot: old, error: .unavailable))
        await weather.refresh(now: now, clock: clock)
        #expect(weather.status == .failed)
        #expect(weather.forecast(for: clock.today, now: now, clock: clock) != nil)
    }

    @Test func noSourceNeverShowsWeather() async {
        let weather = TodayWeather(source: nil)
        await weather.refresh(now: now, clock: clock)
        #expect(weather.forecast(for: clock.today, now: now, clock: clock) == nil)
        #expect(weather.status == .idle)
    }
}

@MainActor
@Suite struct TodaySelectionTests {
    let clock = Clock.preview
    var today: Date { clock.today }

    /// First tap picks a day for the headline; a tap on the picked day opens Calendar.
    @Test func tapSelectsThenOpensCalendar() {
        let model = TodayModel()
        model.startSession(day: today, now: clock.now(), calendar: clock.calendar)
        #expect(model.tapDay(today, today: today, calendar: clock.calendar) == .openInCalendar)
        let tomorrow = clock.day(today, plus: 1)
        #expect(model.tapDay(tomorrow, today: today, calendar: clock.calendar) == .selected)
        #expect(model.tapDay(tomorrow, today: today, calendar: clock.calendar) == .openInCalendar)
        #expect(model.tapDay(today, today: today, calendar: clock.calendar) == .selected)
        #expect(model.selectedDay == nil)
    }

    /// The screen's headline follows the picked day and its forecast, with the weather credit.
    @Test func screenHeadlineFollowsSelectedDay() {
        let store = InMemoryStore(clock: clock)
        let weather = TodayWeather(source: FixedForecastSource.sampleWeek(from: today, clock: clock))
        let model = TodayModel()
        model.startSession(day: today, now: clock.now(), calendar: clock.calendar)
        var screen = model.screen(now: clock.now(), store: store, clock: clock, prefs: .preview, weather: weather)
        #expect(screen.headline.spoken.hasPrefix("It’s sunny today."))
        #expect(screen.weatherCredit != nil)
        #expect(screen.week.filter(\.isSelected).map(\.isToday) == [true])

        model.tapDay(clock.day(today, plus: 2), today: today, calendar: clock.calendar)
        screen = model.screen(now: clock.now(), store: store, clock: clock, prefs: .preview, weather: weather)
        #expect(screen.headline.spoken.hasPrefix("It’ll rain on Sunday."))
        #expect(screen.week.first(where: \.isSelected)?.day == clock.day(today, plus: 2))

        // A past day: no weather, the schedule line, no credit.
        model.tapDay(clock.day(today, plus: -1), today: today, calendar: clock.calendar)
        screen = model.screen(now: clock.now(), store: store, clock: clock, prefs: .preview, weather: weather)
        #expect(screen.headline.forecast == nil)
        #expect(screen.weatherCredit == nil)
        #expect(screen.headline.spoken.hasSuffix("yesterday."))
    }

    /// Without a weather source the headline is the short schedule line, never a greeting.
    @Test func noWeatherScreenIsScheduleLine() {
        let store = InMemoryStore(clock: Clock.previewKorean)
        let screen = TodayModel().screen(now: clock.now(), store: store, clock: .previewKorean, prefs: .preview)
        #expect(screen.headline.spoken.hasPrefix("오늘은"))
        #expect(screen.headline.spoken.hasSuffix("있어요.") || screen.headline.spoken.hasSuffix("없어요."))
        #expect(screen.weatherCredit == nil)
    }

    /// A new day clears the pick.
    @Test func newDayClearsSelection() {
        let model = TodayModel()
        model.startSession(day: today, now: clock.now(), calendar: clock.calendar)
        model.tapDay(clock.day(today, plus: 1), today: today, calendar: clock.calendar)
        let tomorrow = clock.day(today, plus: 1)
        model.startSession(day: tomorrow, now: tomorrow, calendar: clock.calendar)
        #expect(model.selectedDay == nil)
    }
}

/// Owner, 2026-12-14: "Do not disturb 삭제". The model field stays (data compatibility); Today
/// neither shows nor speaks it.
@Suite struct DoNotDisturbRemovedTests {
    @Test func timelineTextDoesNotSpeakDoNotDisturb() throws {
        let clock = Clock.preview
        let today = clock.today
        let event = CalEvent(title: "Deep work", start: clock.date(on: today, minutes: 600),
                             end: clock.date(on: today, minutes: 690), isAllDay: false,
                             categoryID: CalCategory.workID, doNotDisturb: true)
        let layout = try #require(TimelineLayout(events: [event], dayStart: today))
        for clock in [Clock.preview, .previewKorean] {
            let text = TodayEventText(item: layout.items[0], nowMinute: 0, copy: TodayCopy(clock: clock))
            #expect(!text.spoken.contains("Do not disturb") && !text.spoken.contains("방해 금지"))
        }
    }
}
