import Foundation
import Testing
import CalCore
@testable import CalEngine

// The Today headline: weather plus the number of events (owner, 2026-12-14, threads 99d51697,
// 162b8d42, e24acad9; phrase bank in docs/weather-copy.md) and its schedule-line fallback. Live WeatherKit isn't reachable from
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

@Suite struct WeatherMomentTests {
    func day(_ kind: MockDay) -> DayForecast { kind.forecast(on: Clock.preview.today, calendar: Clock.preview.calendar) }
    func moment(_ kind: MockDay, ahead: Int = 0, hour: Int = 9, before: Double? = nil, first: Bool = false,
                fahrenheit: Bool = false) -> WeatherMoment {
        WeatherMoment.resolve(WeatherContext(forecast: day(kind), previousHighC: before, firstSnow: first),
                              daysAhead: ahead, hour: hour, fahrenheit: fahrenheit)
    }

    /// First match wins: first snow, snow, rain (timed), big change, extremes, mild, the sky.
    @Test func order() {
        #expect(moment(.firstSnow, first: true) == .firstSnow)
        #expect(moment(.snow) == .snow)
        #expect(moment(.rain, before: -10) == .rain(.afternoon))   // rain beats a big change
        #expect(moment(.colder, before: 9) == .colder(8))
        #expect(moment(.warmer, before: 9) == .warmer(8))
        #expect(moment(.warmer, before: 9, fahrenheit: true) == .warmer(14))
        #expect(moment(.bitter) == .bitterCold)
        #expect(moment(.cold) == .cold)
        #expect(moment(.heatWave) == .heatWave)
        #expect(moment(.hot) == .hot)
        #expect(moment(.mild) == .mild)
        #expect(moment(.clear) == .clear)
        #expect(moment(.cloudy) == .cloudy)
    }

    /// Rain timing from the hourly parts; today drops windows that are over.
    @Test func rainTiming() {
        #expect(moment(.rainMorning) == .rain(.morning))
        #expect(moment(.rain) == .rain(.afternoon))
        #expect(moment(.rainEvening) == .rain(.evening))
        #expect(moment(.rainEvening, hour: 20) == .rain(.night))
        #expect(moment(.rainAllDay) == .rain(.allDay))
        #expect(moment(.rainAllDay, hour: 19) == .rain(.night))     // only the evening is left
        #expect(moment(.rainMorning, hour: 13) == .rain(.over))
        #expect(moment(.rainMaybe) == .rain(.maybe))
        #expect(moment(.heavyRain) == .rain(.heavy))
        #expect(moment(.rain, ahead: 1) == .rain(.afternoon))   // tomorrow keeps its timing
        #expect(moment(.rain, ahead: 3) == .rain(.day))         // later days: no timing
    }

    /// Night lines today only.
    @Test func nightToday() {
        #expect(moment(.clear, hour: 21) == .clearNight)
        #expect(moment(.cloudy, hour: 23) == .cloudyNight)
        #expect(moment(.clear, ahead: 1, hour: 21) == .clear)
    }

    @Test func firstSnowNeedsAWatchedSeason() {
        let clock = Clock.preview
        let cal = clock.calendar
        let snow = MockDay.snow.forecast(on: clock.today, calendar: cal)   // 23 Jan 2026
        var snap = ForecastSnapshot(days: [snow], fetchedAt: clock.now(), lastSnow: nil, trackingSince: 20250901)
        #expect(WeatherContext.isFirstSnow(snow, in: snap, now: clock.now(), calendar: cal, southern: false))
        snap.lastSnow = 20251220
        #expect(!WeatherContext.isFirstSnow(snow, in: snap, now: clock.now(), calendar: cal, southern: false))
        snap.lastSnow = 20250301   // last season
        #expect(WeatherContext.isFirstSnow(snow, in: snap, now: clock.now(), calendar: cal, southern: false))
        snap.trackingSince = 20251215   // set up in midwinter: never "first"
        #expect(!WeatherContext.isFirstSnow(snow, in: snap, now: clock.now(), calendar: cal, southern: false))
    }

    @Test func historyCarriesOver() {
        let clock = Clock.preview
        let cal = clock.calendar
        let yesterday = MockDay.snow.forecast(on: clock.day(clock.today, plus: -1), calendar: cal)
        let today = MockDay.snow.forecast(on: clock.today, calendar: cal)
        let fresh = ForecastSnapshot(days: [yesterday, today], fetchedAt: clock.now())
        let carried = fresh.carryingHistory(from: ForecastSnapshot(days: [], fetchedAt: clock.now(), trackingSince: 20251001),
                                            now: clock.now(), calendar: cal)
        #expect(carried.trackingSince == 20251001)
        #expect(carried.lastSnow == 20260122)   // yesterday counts, today doesn't yet
        #expect(fresh.carryingHistory(from: nil, now: clock.now(), calendar: cal).trackingSince == 20260123)
    }

    /// Every reachable moment × day has a full and a short template.
    @Test func everyCellHasLines() {
        let moments: [WeatherMoment] = [.firstSnow, .snow, .colder(8), .warmer(8), .bitterCold, .cold, .heatWave, .hot,
                                        .mild, .clear, .cloudy] + [.morning, .afternoon, .evening, .allDay, .maybe, .heavy, .day].map { .rain($0) }
        let f = MockDay.clear.forecast(on: Clock.preview.today, calendar: Clock.preview.calendar)
        for m in moments {
            for ahead in [0, 1, 2, 6] {
                if ahead > 1, case .rain(let r) = m, [.morning, .afternoon, .evening, .allDay].contains(r) { continue }
                #expect(WeatherCopy.fullKey(m, daysAhead: ahead, hour: 9, day: f) != nil, "\(m) +\(ahead)")
                #expect(WeatherCopy.shortKey(m, daysAhead: ahead, hour: 9) != nil, "\(m) +\(ahead)")
            }
        }
        for m: WeatherMoment in [.clearNight, .cloudyNight, .warmNight, .rain(.night), .rain(.over)] {
            #expect(WeatherCopy.fullKey(m, daysAhead: 0, hour: 21, day: f) != nil)
            #expect(WeatherCopy.shortKey(m, daysAhead: 0, hour: 21) != nil)
        }
    }

    /// The same day and cell always pick the same variant.
    @Test func variantIsStable() {
        let f = MockDay.clear.forecast(on: Clock.preview.today, calendar: Clock.preview.calendar)
        let a = WeatherCopy.variant(of: 3, cell: "clear.today", day: f)
        #expect((0..<20).allSatisfy { _ in WeatherCopy.variant(of: 3, cell: "clear.today", day: f) == a })
        #expect((0..<3).contains(a))
    }
}

@Suite struct WeatherLineTests {
    let en = TodayCopy(clock: .preview)          // Fri 23 Jan 2026, en_US (°F)
    let ko = TodayCopy(clock: .previewKorean)
    let clock = Clock.preview
    var today: Date { clock.today }

    func ctx(_ kind: MockDay, plus days: Int = 0, before: Double? = nil, first: Bool = false) -> WeatherContext {
        WeatherContext(forecast: kind.forecast(on: clock.day(today, plus: days), calendar: clock.calendar),
                       previousHighC: before, firstSnow: first)
    }
    func short(_ copy: TodayCopy, _ c: WeatherContext, plus days: Int = 0, hour: Int = 9) -> String {
        TodayCopy.plainText(copy.weatherShort(c, day: clock.day(today, plus: days), today: today, hour: hour))
    }
    func full(_ copy: TodayCopy, _ c: WeatherContext, plus days: Int = 0, hour: Int = 9) -> String {
        let pieces = copy.weatherFull(c, day: clock.day(today, plus: days), today: today, hour: hour)
        return TodayCopy.plainText(Array(pieces.prefix { $0 != .lineBreak }))
    }

    /// The owner's favourite, word for word (thread 162b8d42).
    @Test func rainThisAfternoon() {
        #expect(full(ko, ctx(.rain)) == "오후에 비 소식이 있어요. 우산 챙기세요.")
        #expect(full(en, ctx(.rain)) == "Rain this afternoon — bring an umbrella.")
        #expect(short(ko, ctx(.rain)) == "오후에 비 소식이 있어요.")
        #expect(short(en, ctx(.rain)) == "Rain this afternoon.")
    }

    @Test func shortLinesKorean() {
        #expect(short(ko, ctx(.clear)) == "오늘은 맑아요.")
        #expect(short(ko, ctx(.cloudy, plus: 1), plus: 1) == "내일은 흐려요.")
        #expect(short(ko, ctx(.rain, plus: 2), plus: 2) == "모레는 비가 와요.")
        #expect(short(ko, ctx(.snow, plus: 5), plus: 5) == "28일은 눈이 와요.")
        #expect(short(ko, ctx(.colder, before: 9)) == "어제보다 8도 낮아요.")
        #expect(short(ko, ctx(.firstSnow, first: true)) == "첫눈이 와요!")
        #expect(short(ko, ctx(.clear), hour: 21) == "맑은 밤이에요.")
    }

    @Test func shortLinesEnglish() {
        #expect(short(en, ctx(.clear)) == "Sunny today.")
        #expect(short(en, ctx(.cloudy, plus: 1), plus: 1) == "Cloudy tomorrow.")
        #expect(short(en, ctx(.rain, plus: 2), plus: 2) == "Rain on Sunday.")
        #expect(short(en, ctx(.colder, before: 9)) == "14° colder than yesterday.")   // °F
        #expect(short(en, ctx(.rainMorning, plus: 1), plus: 1) == "Rain tomorrow morning.")
    }

    @Test func fullLinesKorean() {
        #expect(full(ko, ctx(.colder, before: 9)) == "어제보다 8도 낮아요. 겉옷 챙기세요.")
        #expect(full(ko, ctx(.firstSnow, first: true)) == "첫눈이 와요!")
        #expect(full(ko, ctx(.snow, plus: 1), plus: 1).hasPrefix("내일"))
        #expect(full(ko, ctx(.heatWave)) == "폭염이에요. 한낮엔 무리하지 마세요.")
        #expect(full(ko, ctx(.rain, plus: 5), plus: 5).hasPrefix("28일은"))
    }

    /// Strong first sentence, muted rest; the full line ends with the high and low.
    @Test func fullLineShape() {
        let pieces = ko.weatherFull(ctx(.rain), day: today, today: today, hour: 9)
        #expect(pieces.first == .words("오후에 비 소식이 있어요.", muted: false))
        #expect(pieces.contains(.lineBreak))
        #expect(pieces.last == .words(ko.temperatures(ctx(.rain).forecast), muted: true))
    }

    @Test func eventsLines() {
        func line(_ copy: TodayCopy, _ n: Int, plus days: Int = 0) -> String {
            TodayCopy.plainText(copy.eventsLine(events: n, day: clock.day(today, plus: days), today: today))
        }
        #expect(line(ko, 2) == "일정 2개 있어요.")
        #expect(line(ko, 3) == "일정 3개, 바쁜 하루예요.")
        #expect(line(ko, 4, plus: 1) == "일정 4개, 바쁜 하루가 되겠어요.")
        #expect(line(en, 1) == "1 event on the calendar.")
        #expect(line(en, 5) == "5 events — a full day.")
        #expect(line(en, 5, plus: 2) == "5 events — a full day ahead.")
    }

    /// Line 2 of the full line: high and low in the locale's unit (°C in Korea, °F in the US).
    @Test func temperatureLine() {
        let f = DayForecast(year: 2026, month: 1, day: 23, sky: .cloudy, highC: 4, lowC: -3)
        #expect(ko.temperatures(f) == "최고 4° · 최저 -3°" || ko.temperatures(f) == "최고 4° · 최저 −3°")
        #expect(en.temperatures(f) == "High 39° · Low 27°")
    }
}

@Suite struct ScheduleLineTests {
    let en = TodayCopy(clock: .preview)
    let ko = TodayCopy(clock: .previewKorean)
    let clock = Clock.preview
    var today: Date { clock.today }

    func text(_ copy: TodayCopy, plus days: Int = 0, _ events: Int) -> String {
        TodayCopy.plainText(copy.scheduleLine(day: clock.day(today, plus: days), today: today, events: events))
    }

    @Test func korean() {
        #expect(text(ko, 4) == "오늘은 일정 4개, 바쁜 하루예요.")
        #expect(text(ko, 2) == "오늘은 일정 2개 있어요.")
        #expect(text(ko, 0) == "오늘은 비어 있어요. 여유롭게 보내세요.")
        #expect(text(ko, plus: 1, 1) == "내일은 일정 1개 있어요.")
        #expect(text(ko, plus: 1, 3) == "내일은 일정 3개, 바쁜 하루가 되겠어요.")
        #expect(text(ko, plus: 2, 0) == "모레는 아직 비어 있어요.")
        #expect(text(ko, plus: -1, 2) == "어제는 일정 2개 있었어요.")
        #expect(text(ko, plus: -3, 0) == "20일은 일정이 없었어요.")
    }

    @Test func english() {
        #expect(text(en, 3) == "3 events today — a full day.")
        #expect(text(en, 1) == "1 event today.")
        #expect(text(en, 0) == "Nothing on the calendar today — enjoy the breathing room.")
        #expect(text(en, plus: 1, 2) == "2 events tomorrow.")
        #expect(text(en, plus: -1, 0) == "Nothing planned yesterday.")
        #expect(text(en, plus: 3, 0) == "Nothing planned on Monday — wide open.")
    }

    /// One line; the bead group stays with its count.
    @Test func keepsBeadsWithCountsAndHasNoBreak() {
        for copy in [en, ko] {
            let pieces = copy.scheduleLine(day: today, today: today, events: 3)
            #expect(!pieces.contains(.lineBreak))
            let groups = TodayHeadline.grouped(pieces)
            #expect(groups.filter { if case .pair = $0 { true } else { false } }.count == 1)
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
        // No events: the fuller cloudy line (one of the day's variants), then the high and low.
        #expect(["Cloudy today.", "Gray skies all day.", "Not much sun today."].contains { h.spoken.hasPrefix($0) })
        #expect(!h.spoken.contains("Noor") && !h.spoken.contains("Good morning"))
    }

    /// With events: one short weather line, then the count (no tasks).
    @Test func eventsDayIsShortWeatherThenCount() {
        let store = InMemoryStore(clock: clock)
        let events = store.events(on: today)
        let h = TodayHeadline(day: today, now: clock.now(), forecast: cloudy(on: today), dayEvents: events,
                              dayTasks: store.tasks(on: today), clock: clock, copy: copy)
        #expect(!events.isEmpty)
        #expect(h.spoken.hasPrefix("Cloudy today."))
        #expect(h.pieces.filter { $0 == .lineBreak }.count == 1)
        #expect(!h.pieces.contains(.taskRings))
        #expect(h.countPiece("events") != nil && h.countPiece("tasks") == nil)
    }

    @Test func noForecastFallsBackToTheScheduleLine() {
        let store = InMemoryStore(clock: clock)
        let h = TodayHeadline(day: today, now: clock.now(), forecast: nil, dayEvents: store.events(on: today),
                              dayTasks: store.tasks(on: today), clock: clock, copy: copy)
        #expect(h.forecast == nil && !h.showsWeatherCredit)
        #expect(h.icon == .sun)
        #expect(h.spoken.contains("today"))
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

    /// A tap picks a day for the headline; a tap on the picked day keeps it picked (owner,
    /// 2026-12-15: the strip never opens Calendar, so there's no other outcome to return).
    @Test func tapAgainKeepsSelection() {
        let model = TodayModel()
        model.startSession(day: today, now: clock.now(), calendar: clock.calendar)
        model.tapDay(today, today: today, calendar: clock.calendar)
        #expect(model.selectedDay == nil)
        let tomorrow = clock.day(today, plus: 1)
        model.tapDay(tomorrow, today: today, calendar: clock.calendar)
        #expect(model.selectedDay == tomorrow)
        model.tapDay(tomorrow, today: today, calendar: clock.calendar)
        #expect(model.selectedDay == tomorrow)
        #expect(model.weekOffset == 0)
        model.tapDay(today, today: today, calendar: clock.calendar)
        #expect(model.selectedDay == nil)
    }

    /// The screen's headline follows the picked day and its forecast, with the weather credit.
    @Test func screenHeadlineFollowsSelectedDay() {
        let store = InMemoryStore(clock: clock)
        let weather = TodayWeather(source: FixedForecastSource.sampleWeek(from: today, clock: clock))
        let model = TodayModel()
        model.startSession(day: today, now: clock.now(), calendar: clock.calendar)
        var screen = model.screen(now: clock.now(), store: store, clock: clock, prefs: .preview, weather: weather)
        // The sample day has events: the short weather line, then the count.
        #expect(screen.headline.spoken.hasPrefix("Sunny today."))
        #expect(screen.headline.spoken.contains("event"))
        #expect(screen.weatherCredit != nil)
        #expect(screen.week.filter(\.isSelected).map(\.isToday) == [true])

        model.tapDay(clock.day(today, plus: 2), today: today, calendar: clock.calendar)
        screen = model.screen(now: clock.now(), store: store, clock: clock, prefs: .preview, weather: weather)
        #expect(screen.headline.spoken.contains("Sunday"))
        #expect(screen.headline.spoken.localizedCaseInsensitiveContains("rain"))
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
        #expect(!screen.headline.spoken.contains("할 일"))
        #expect(screen.weatherCredit == nil)
    }

    /// A new day clears the pick and brings the strip back to this week.
    @Test func newDayClearsSelection() {
        let model = TodayModel()
        model.startSession(day: today, now: clock.now(), calendar: clock.calendar)
        model.tapDay(clock.day(today, plus: 1), today: today, calendar: clock.calendar)
        model.showWeek(2)
        let tomorrow = clock.day(today, plus: 1)
        model.startSession(day: tomorrow, now: tomorrow, calendar: clock.calendar)
        #expect(model.selectedDay == nil)
        #expect(model.weekOffset == 0)
    }
}

/// The week strip pages one week at a time (owner, 2026-12-15: "스와이프해서 캐러셀처럼 다음 주").
@MainActor
@Suite struct TodayWeekPagingTests {
    let clock = Clock.preview
    var today: Date { clock.today }

    /// Paging shows another week's seven days, from the week-start day, without moving the pick.
    @Test func pagingShowsOtherWeeksAndKeepsPick() {
        let store = InMemoryStore(clock: clock)
        let model = TodayModel()
        model.startSession(day: today, now: clock.now(), calendar: clock.calendar)
        let thisWeek = clock.week(containing: today)
        #expect(model.screen(now: clock.now(), store: store, clock: clock, prefs: .preview).week.map(\.day) == thisWeek)

        model.showWeek(1)
        var screen = model.screen(now: clock.now(), store: store, clock: clock, prefs: .preview)
        #expect(screen.weekOffset == 1)
        #expect(screen.weeks.map(\.offset) == [0, 1, 2])   // the shown week and its neighbours
        #expect(screen.weeks[0].label == screen.copy.thisWeek)
        #expect(screen.weeks[0].days.map(\.day) == thisWeek)
        #expect(screen.week.map(\.day) == thisWeek.map { clock.day($0, plus: 7) })
        #expect(!screen.week.contains { $0.isToday })
        #expect(!screen.week.contains { $0.isPast })
        #expect(!screen.week.contains { $0.isSelected })   // today stays picked, on the page before
        #expect(clock.isSameDay(screen.selectedDay, today))

        model.showWeek(-1)
        screen = model.screen(now: clock.now(), store: store, clock: clock, prefs: .preview)
        #expect(screen.week.map(\.day) == thisWeek.map { clock.day($0, plus: -7) })
        #expect(screen.week.allSatisfy { $0.isPast })
    }

    /// A day picked in another week is the headline's day, as a day of this week is, and stays
    /// picked on its own page after paging back.
    @Test func pickInAnotherWeek() {
        let store = InMemoryStore(clock: clock)
        let model = TodayModel()
        model.startSession(day: today, now: clock.now(), calendar: clock.calendar)
        model.showWeek(1)
        let nextWeekDay = clock.week(containing: clock.day(today, plus: 7))[2]
        model.tapDay(nextWeekDay, today: today, calendar: clock.calendar)
        var screen = model.screen(now: clock.now(), store: store, clock: clock, prefs: .preview)
        #expect(screen.selectedDay == nextWeekDay)
        #expect(screen.week.filter(\.isSelected).map(\.day) == [nextWeekDay])
        let expected = TodayHeadline(day: nextWeekDay, now: clock.now(), weather: nil,
                                     dayEvents: store.events(on: nextWeekDay), dayTasks: store.tasks(on: nextWeekDay),
                                     clock: clock, copy: TodayCopy(clock: clock))
        #expect(screen.headline.spoken == expected.spoken)

        // Paging back home: the pick stays (no disc this week; the headline keeps its day).
        model.showWeek(0)
        screen = model.screen(now: clock.now(), store: store, clock: clock, prefs: .preview)
        #expect(screen.selectedDay == nextWeekDay)
        #expect(!screen.week.contains { $0.isSelected })
        let page = TodayWeekDay.week(offset: 1, today: today, selected: screen.selectedDay,
                                     store: store, clock: clock, copy: screen.copy)
        #expect(page.filter(\.isSelected).map(\.day) == [nextWeekDay])

        // A tap on it again doesn't leave Today or unpick it.
        model.tapDay(nextWeekDay, today: today, calendar: clock.calendar)
        #expect(model.selectedDay == nextWeekDay)
    }

    /// The Today tab re-selected: this week, today picked.
    @Test func backToToday() {
        let model = TodayModel()
        model.startSession(day: today, now: clock.now(), calendar: clock.calendar)
        model.showWeek(-3)
        model.tapDay(clock.day(today, plus: -20), today: today, calendar: clock.calendar)
        model.backToToday()
        #expect(model.weekOffset == 0)
        #expect(model.selectedDay == nil)
    }

    /// Offsets stay inside the strip's range.
    @Test func showWeekClamps() {
        let model = TodayModel()
        model.showWeek(10_000)
        #expect(model.weekOffset == TodayModel.weekRange.upperBound)
        model.showWeek(-10_000)
        #expect(model.weekOffset == TodayModel.weekRange.lowerBound)
        #expect(TodayModel.weekRange.contains(0))
    }

    /// Every page starts on the week-start pref's day, across month and year ends.
    @Test(arguments: [1, 2, 7])
    func pagesFollowWeekStart(weekStart: Int) {
        var prefs = Prefs.preview
        prefs.weekStart = weekStart
        let clock = Clock.fixed(at: SampleData.previewNow, prefs: prefs)
        let store = InMemoryStore(clock: clock)
        let copy = TodayCopy(clock: clock)
        var previousLast: Date?
        for offset in -2...6 {
            let page = TodayWeekDay.week(offset: offset, today: clock.today, selected: clock.today,
                                         store: store, clock: clock, copy: copy)
            #expect(page.count == 7)
            #expect(clock.calendar.component(.weekday, from: page[0].day) == weekStart)
            if let previousLast { #expect(clock.day(previousLast, plus: 1) == page[0].day) }
            previousLast = page[6].day
        }
    }

    /// VoiceOver names pages: "This week", else the dates.
    @Test func weekLabels() {
        let copy = TodayCopy(clock: clock)
        #expect(TodayWeekDay.weekLabel(offset: 0, today: today, clock: clock, copy: copy) == copy.thisWeek)
        let next = TodayWeekDay.weekLabel(offset: 1, today: today, clock: clock, copy: copy)
        let firstDay = clock.week(containing: clock.day(today, plus: 7))[0]
        #expect(next.contains("\(clock.calendar.component(.day, from: firstDay))"))
        #expect(next != copy.thisWeek)
        let ko = Clock.previewKorean
        #expect(TodayWeekDay.weekLabel(offset: 0, today: ko.today, clock: ko, copy: TodayCopy(clock: ko)) == "이번 주")
        #expect(TodayWeekDay.weekLabel(offset: 1, today: ko.today, clock: ko, copy: TodayCopy(clock: ko)).contains("월"))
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
