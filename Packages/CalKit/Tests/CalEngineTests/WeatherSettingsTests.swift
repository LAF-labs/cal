import Foundation
import Testing
import CalCore
@testable import CalEngine

/// Canvas boards 12–15, approved 2026-12-14: °C/°F, the location button and Settings › Weather,
/// the richer icon set, the new-event second line.
@MainActor
@Suite struct TemperatureUnitTests {
    @Test func prefsDecodeOldDataWithDefaults() throws {
        let old = try JSONEncoder().encode(Prefs.preview)
        var json = try #require(JSONSerialization.jsonObject(with: old) as? [String: Any])
        json.removeValue(forKey: "temperatureUnit")
        json.removeValue(forKey: "showWeather")
        let decoded = try JSONDecoder().decode(Prefs.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.temperatureUnit == .system)
        #expect(decoded.showWeather)

        var prefs = Prefs.preview
        prefs.temperatureUnit = .fahrenheit
        prefs.showWeather = false
        let round = try JSONDecoder().decode(Prefs.self, from: JSONEncoder().encode(prefs))
        #expect(round.temperatureUnit == .fahrenheit)
        #expect(!round.showWeather)
    }

    @Test func systemFollowsTheRegion() {
        let us = Locale(identifier: "en_US"), kr = Locale(identifier: "ko_KR")
        #expect(TemperatureUnit.system.usesFahrenheit(locale: us))
        #expect(!TemperatureUnit.system.usesFahrenheit(locale: kr))
        #expect(!TemperatureUnit.celsius.usesFahrenheit(locale: us))
        #expect(TemperatureUnit.fahrenheit.usesFahrenheit(locale: kr))
    }

    @Test func degreesFollowThePick() {
        func copy(_ unit: TemperatureUnit, _ id: String) -> TodayCopy {
            var prefs = Prefs.preview
            prefs.temperatureUnit = unit
            return TodayCopy(clock: Clock.fixed(at: SampleData.previewNow, prefs: prefs, locale: Locale(identifier: id)))
        }
        #expect(copy(.system, "ko_KR").degrees(10) == "10°")
        #expect(copy(.fahrenheit, "ko_KR").degrees(10) == "50°")
        #expect(copy(.system, "en_US").degrees(10) == "50°")
        #expect(copy(.celsius, "en_US").degrees(10) == "10°")
        #expect(copy(.celsius, "en_US").degrees(-0.4) == "-0°" || copy(.celsius, "en_US").degrees(-0.4) == "0°")
    }

    @Test func settingsLabels() {
        let ko = Copy(Locale(identifier: "ko_KR")), en = Copy(Locale(identifier: "en_US"))
        #expect(TemperatureUnit.allCases.map { SettingsHomeModel.temperatureLabel($0, copy: ko) } == ["시스템 설정", "섭씨 (°C)", "화씨 (°F)"])
        #expect(SettingsHomeModel.temperatureLabel(.fahrenheit, copy: en) == "Fahrenheit (°F)")
        var prefs = Prefs.preview
        #expect(SettingsHomeModel.weatherValue(prefs, copy: ko) == "켜짐")
        prefs.showWeather = false
        #expect(SettingsHomeModel.weatherValue(prefs, copy: ko) == "꺼짐")
    }
}

@MainActor
@Suite struct LocationPermissionTests {
    let clock = Clock.preview
    var now: Date { clock.now() }

    func source(_ permission: LocationPermission, answer: LocationPermission = .allowed) -> FixedForecastSource {
        let mock = FixedForecastSource.mock(days: [.clear, .cold], from: clock.today, clock: clock)
        return FixedForecastSource(snapshot: mock.snapshot, permission: permission, answer: answer)
    }

    /// Not asked: no prompt, no fetch, the button shows; the button asks, then the forecast comes.
    @Test func notAskedShowsTheButtonAndNeverFetches() async {
        let weather = TodayWeather(source: source(.notAsked))
        #expect(weather.asksForLocation)
        #expect(weather.snapshot == nil)
        await weather.refresh(now: now, clock: clock)
        #expect(weather.snapshot == nil)
        #expect(weather.asksForLocation)

        await weather.requestLocation(now: now, clock: clock)
        #expect(weather.permission == .allowed)
        #expect(!weather.asksForLocation)
        #expect(weather.status == .ready)
        #expect(weather.forecast(for: clock.today, now: now, clock: clock) != nil)
    }

    /// Denied at the prompt: the button goes, the schedule line stays, never asked again.
    @Test func deniedAnswerHidesTheButton() async {
        let weather = TodayWeather(source: source(.notAsked, answer: .denied))
        await weather.requestLocation(now: now, clock: clock)
        #expect(weather.permission == .denied)
        #expect(!weather.asksForLocation)
        #expect(weather.snapshot == nil)
        #expect(weather.status == .notAllowed)
    }

    @Test func allowedLoadsTheSavedForecastAtStart() {
        let weather = TodayWeather(source: source(.allowed))
        #expect(!weather.asksForLocation)
        #expect(weather.status == .ready)
        let denied = TodayWeather(source: source(.denied))
        #expect(denied.snapshot == nil)
        #expect(!denied.asksForLocation)
    }

    @Test func screenShowsTheButtonOnlyWithShowWeatherOn() async {
        let store = InMemoryStore.preview()
        let weather = TodayWeather(source: source(.notAsked))
        var prefs = Prefs.preview
        let model = TodayModel()
        #expect(model.screen(now: now, store: store, clock: clock, prefs: prefs, weather: weather).asksForLocation)
        prefs.showWeather = false
        #expect(!model.screen(now: now, store: store, clock: clock, prefs: prefs, weather: weather).asksForLocation)

        // Show weather off hides an allowed forecast too: the headline says the schedule.
        let allowed = TodayWeather(source: source(.allowed))
        let off = model.screen(now: now, store: store, clock: clock, prefs: prefs, weather: allowed)
        let on = model.screen(now: now, store: store, clock: clock, prefs: .preview, weather: allowed)
        #expect(off.weatherCredit == nil)
        #expect(on.weatherCredit != nil)
        #expect(off.headline.icon != on.headline.icon)
    }

    @Test func settingsCopyAndActions() {
        let ko = Copy(Locale(identifier: "ko_KR"))
        #expect(WeatherSettings.permissionLabel(.notAsked, copy: ko) == "묻지 않음")
        #expect(WeatherSettings.permissionLabel(.allowed, copy: ko) == "허용됨")
        #expect(WeatherSettings.permissionLabel(.denied, copy: ko) == "거부됨")
        #expect(WeatherSettings.permissionDetail(.denied, copy: ko) == "위치 권한이 꺼져 있어 날씨를 보여 줄 수 없어요.")
        #expect(WeatherSettings.action(.notAsked) == .ask)
        #expect(WeatherSettings.action(.denied) == .openSettings)
        #expect(WeatherSettings.action(.allowed) == .none)
        let today = TodayCopy(clock: .previewKorean)
        #expect(today.seeWeatherHere == "내 위치 날씨 보기")
        #expect(today.seeWeatherNote == "대략적인 위치만 쓰고, 저장하지 않아요.")
    }
}

@Suite struct WeatherIconTests {
    let cal = Clock.preview.calendar

    func day(_ sky: DayForecast.Sky, high: Double = 14, low: Double = 6, rain: Double = 0, mm: Double? = nil,
             precipitation: DayForecast.Precipitation = .none) -> DayForecast {
        DayForecast(on: Date(), calendar: cal, sky: sky, highC: high, lowC: low,
                    precipitationChance: rain, precipitation: precipitation, rainMM: mm)
    }

    @Test func skiesMapToIcons() {
        #expect(day(.clear).icon(night: false) == .clear)
        #expect(day(.clear).icon(night: true) == .clearNight)
        #expect(day(.partlyCloudy).icon(night: false) == .partlyCloudy)
        #expect(day(.partlyCloudy).icon(night: true) == .partlyCloudyNight)
        #expect(day(.cloudy).icon(night: true) == .cloudy)
        #expect(day(.fog).icon(night: false) == .fog)
        #expect(day(.windy).icon(night: false) == .wind)
        #expect(day(.thunderstorm, rain: 0.8, mm: 9, precipitation: .rain).icon(night: false) == .thunderstorm)
        #expect(day(.rain, rain: 0.8, mm: 4, precipitation: .rain).icon(night: false) == .rain)
        #expect(day(.rain, rain: 0.9, mm: 14, precipitation: .rain).icon(night: false) == .heavyRain)
        #expect(day(.snow, high: 1, low: -3, rain: 0.8, precipitation: .snow).icon(night: false) == .snow)
    }

    @Test func everyMockDayHasAnIcon() {
        let clock = Clock.preview
        for kind in MockDay.allCases {
            let forecast = kind.forecast(on: clock.today, calendar: clock.calendar)
            _ = forecast.icon(night: false)
        }
        #expect(MockDay.thunderstorm.forecast(on: clock.today, calendar: clock.calendar).icon(night: false) == .thunderstorm)
        #expect(MockDay.fog.forecast(on: clock.today, calendar: clock.calendar).icon(night: false) == .fog)
        #expect(MockDay.windy.forecast(on: clock.today, calendar: clock.calendar).icon(night: false) == .wind)
        #expect(MockDay.partlyCloudy.forecast(on: clock.today, calendar: clock.calendar).icon(night: true) == .partlyCloudyNight)
    }
}

@MainActor
@Suite struct DayTrackOverlapTests {
    func bar(_ start: Int, _ end: Int, fresh: Bool = false) -> EditorModel.TrackBar {
        EditorModel.TrackBar(id: "\(start)-\(end)-\(fresh)", start: start, end: end, categoryID: "work", isFresh: fresh)
    }

    @Test func secondLineOnlyWhenTheNewBarOverlaps() {
        let range = 8 * 60...20 * 60
        let apart = EditorModel.DayTrack(bars: [bar(540, 600), bar(600, 660, fresh: true)], range: range)
        #expect(!apart.freshOverlaps)
        let over = EditorModel.DayTrack(bars: [bar(540, 630), bar(600, 660, fresh: true)], range: range)
        #expect(over.freshOverlaps)
        // Two existing events overlapping each other stay on one line.
        let others = EditorModel.DayTrack(bars: [bar(540, 630), bar(600, 660), bar(700, 760, fresh: true)], range: range)
        #expect(!others.freshOverlaps)
        #expect(!EditorModel.DayTrack(bars: [bar(600, 660, fresh: true)], range: range).freshOverlaps)
    }

    @Test func draftOverSampleEventOverlaps() throws {
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 10, minute: 15)))
        let track = try #require(m.dayTrack)
        #expect(track.freshOverlaps == track.bars.contains { !$0.isFresh && $0.start < 10 * 60 + 75 && $0.end > 10 * 60 + 15 })
    }
}
