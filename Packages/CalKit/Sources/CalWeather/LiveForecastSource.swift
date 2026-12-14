import Foundation
import CoreLocation
import WeatherKit
import CalCore
import CalEngine

/// The Today headline's forecast from Apple Weather (WeatherKit) for where the phone is.
///
/// - Location: When-In-Use, asked the first time a forecast is fetched (Today on screen). One fix,
///   then location stops. Approximate is enough (`NSLocationDefaultAccuracyReduced`), and the
///   coordinates are rounded to 0.01° (about 1 km) before they reach WeatherKit. They're never saved.
/// - Saved: the last daily forecast (no location) in UserDefaults, so the next launch shows it at
///   once while a fresh one loads.
/// - Needs the WeatherKit capability (App/Cal.entitlements) and WeatherKit enabled for the App ID;
///   without them `fetch` throws `.unavailable` and the headline says the schedule instead.
public final class LiveForecastSource: ForecastSource {
    public static let defaultsKey = "weather.dailyForecast.v1"
    /// Long enough to cover the location prompt the first time.
    public static let locationTimeout: Duration = .seconds(60)

    private let defaultsKey: String

    public init(defaultsKey: String = LiveForecastSource.defaultsKey) {
        self.defaultsKey = defaultsKey
    }

    public func saved() -> ForecastSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return nil }
        return try? JSONDecoder().decode(ForecastSnapshot.self, from: data)
    }

    public func forget() {
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }

    @concurrent
    public func fetch() async throws -> ForecastSnapshot {
        let location = WeatherMapping.coarse(try await Self.currentLocation())
        let service = WeatherService.shared
        let daily: Forecast<DayWeather>
        do {
            daily = try await service.weather(for: location, including: .daily)
        } catch {
            throw ForecastError.unavailable
        }
        let credit = (try? await service.attribution).map(WeatherMapping.credit) ?? .apple
        let calendar = Calendar.autoupdatingCurrent
        let days = daily.forecast.map { day in
            WeatherMapping.day(date: day.date, condition: day.condition,
                               high: day.highTemperature, low: day.lowTemperature,
                               chance: day.precipitationChance, precipitation: day.precipitation,
                               calendar: calendar)
        }
        guard !days.isEmpty else { throw ForecastError.unavailable }
        let snapshot = ForecastSnapshot(days: days, fetchedAt: Date(), credit: credit)
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
        return snapshot
    }

    /// One location fix, When-In-Use. Throws `.notAllowed` when the user said no (or Location
    /// Services are off or restricted), `.unavailable` when there's no fix in time.
    @concurrent
    static func currentLocation() async throws -> CLLocation {
        #if os(iOS)
        // Keeps When-In-Use in force (and asks for it the first time) while the fix comes in.
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        #endif
        return try await withThrowingTaskGroup(of: CLLocation.self) { group in
            group.addTask {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if let location = update.location { return location }
                    if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted {
                        throw ForecastError.notAllowed
                    }
                }
                throw ForecastError.unavailable
            }
            group.addTask {
                try await Task.sleep(for: locationTimeout)
                throw ForecastError.unavailable
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw ForecastError.unavailable }
            return first
        }
    }
}

/// WeatherKit values → CalEngine's `DayForecast` (pure, tested in CalWeatherTests).
public enum WeatherMapping {
    public static func sky(_ condition: WeatherCondition) -> DayForecast.Sky {
        switch condition {
        case .clear, .mostlyClear, .hot, .frigid, .breezy, .windy: .clear
        case .partlyCloudy: .partlyCloudy
        case .cloudy, .mostlyCloudy, .foggy, .haze, .smoky, .blowingDust: .cloudy
        case .drizzle, .rain, .heavyRain, .sunShowers, .freezingDrizzle, .freezingRain, .hail,
             .isolatedThunderstorms, .scatteredThunderstorms, .thunderstorms, .strongStorms,
             .tropicalStorm, .hurricane: .rain
        case .snow, .heavySnow, .flurries, .sunFlurries, .blizzard, .blowingSnow, .sleet, .wintryMix: .snow
        @unknown default: .cloudy
        }
    }

    public static func precipitation(_ precipitation: Precipitation) -> DayForecast.Precipitation {
        switch precipitation {
        case .none: .none
        case .rain, .hail: .rain
        case .snow, .sleet, .mixed: .snow
        @unknown default: .none
        }
    }

    public static func day(date: Date, condition: WeatherCondition,
                           high: Measurement<UnitTemperature>, low: Measurement<UnitTemperature>,
                           chance: Double, precipitation: Precipitation, calendar: Calendar) -> DayForecast {
        DayForecast(on: date, calendar: calendar, sky: sky(condition),
                    highC: high.converted(to: .celsius).value, lowC: low.converted(to: .celsius).value,
                    precipitationChance: min(max(chance, 0), 1),
                    precipitation: self.precipitation(precipitation))
    }

    static func credit(_ attribution: WeatherAttribution) -> WeatherCredit {
        WeatherCredit(serviceName: attribution.serviceName, markLightURL: attribution.combinedMarkLightURL,
                      markDarkURL: attribution.combinedMarkDarkURL, legalPageURL: attribution.legalPageURL)
    }

    /// Rounds to 0.01° (about 1 km): enough for a daily forecast, less precise than the fix.
    public static func coarse(_ location: CLLocation) -> CLLocation {
        func round(_ degrees: CLLocationDegrees) -> CLLocationDegrees { (degrees * 100).rounded() / 100 }
        return CLLocation(latitude: round(location.coordinate.latitude), longitude: round(location.coordinate.longitude))
    }
}
