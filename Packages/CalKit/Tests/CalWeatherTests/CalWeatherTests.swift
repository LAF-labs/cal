import Foundation
import Testing
import CoreLocation
import WeatherKit
import CalEngine
@testable import CalWeather

// Live WeatherKit calls need a signed team with WeatherKit enabled, so these tests cover the
// mapping and the saved snapshot only; the headline's logic is tested against a fixed source in
// CalEngineTests (TodayWeatherTests).

@Suite struct WeatherMappingTests {
    @Test(arguments: [
        (WeatherCondition.clear, DayForecast.Sky.clear), (.mostlyClear, .clear), (.partlyCloudy, .partlyCloudy),
        (.cloudy, .cloudy), (.mostlyCloudy, .cloudy), (.foggy, .fog), (.haze, .fog), (.windy, .windy), (.breezy, .windy),
        (.drizzle, .rain), (.rain, .rain), (.heavyRain, .rain), (.thunderstorms, .thunderstorm), (.freezingRain, .rain),
        (.snow, .snow), (.flurries, .snow), (.blizzard, .snow), (.sleet, .snow), (.wintryMix, .snow),
    ])
    func sky(_ condition: WeatherCondition, _ expected: DayForecast.Sky) {
        #expect(WeatherMapping.sky(condition) == expected)
    }

    @Test func precipitation() {
        #expect(WeatherMapping.precipitation(.none) == .none)
        #expect(WeatherMapping.precipitation(.rain) == .rain)
        #expect(WeatherMapping.precipitation(.hail) == .rain)
        #expect(WeatherMapping.precipitation(.snow) == .snow)
        #expect(WeatherMapping.precipitation(.sleet) == .snow)
        #expect(WeatherMapping.precipitation(.mixed) == .snow)
    }

    /// Temperatures arrive in any unit and are kept in °C; the chance is clamped to 0…1; the day is
    /// the calendar date in the given calendar.
    @Test func dayValues() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28))!
        let day = WeatherMapping.day(date: date, condition: .snow,
                                     high: Measurement(value: 32, unit: .fahrenheit),
                                     low: Measurement(value: -5, unit: .celsius),
                                     chance: 1.2, precipitation: .snow, calendar: calendar)
        #expect((day.year, day.month, day.day) == (2026, 12, 28))
        #expect(abs(day.highC) < 0.001)
        #expect(day.lowC == -5)
        #expect(day.precipitationChance == 1)
        #expect(day.word == .snow)
    }

    @Test func coordinatesAreRoundedToAboutAKilometre() {
        let coarse = WeatherMapping.coarse(CLLocation(latitude: 37.566_535, longitude: 126.977_969))
        #expect(coarse.coordinate.latitude == 37.57)
        #expect(coarse.coordinate.longitude == 126.98)
    }
}

@Suite(.serialized) struct LiveForecastSourceTests {
    let key = "test.weather.\(UUID().uuidString)"

    /// The saved snapshot round-trips, holds no location, and `forget` drops it.
    @Test func savedSnapshotRoundTrips() throws {
        let source = LiveForecastSource(defaultsKey: key)
        #expect(source.saved() == nil)
        let snapshot = ForecastSnapshot(
            days: [DayForecast(year: 2026, month: 12, day: 14, sky: .cloudy, highC: 4, lowC: -3, precipitationChance: 0.2)],
            fetchedAt: Date(timeIntervalSince1970: 1_797_000_000))
        UserDefaults.standard.set(try JSONEncoder().encode(snapshot), forKey: key)
        #expect(source.saved() == snapshot)
        let json = String(decoding: try #require(UserDefaults.standard.data(forKey: key)), as: UTF8.self)
        #expect(!json.contains("latitude") && !json.contains("longitude"))
        source.forget()
        #expect(source.saved() == nil)
    }
}
