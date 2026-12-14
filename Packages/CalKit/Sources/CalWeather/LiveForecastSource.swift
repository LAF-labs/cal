import Foundation
import CoreLocation
import WeatherKit
import CalCore
import CalEngine

/// The Today headline's forecast from Apple Weather (WeatherKit) for where the phone is.
///
/// - Location: When-In-Use, asked only from Today's one-time "See weather here" button or
///   Settings › Weather (`requestPermission`); `fetch` never asks. One fix, then location stops. Approximate is enough (`NSLocationDefaultAccuracyReduced`), and the
///   coordinates are rounded to 0.01° (about 1 km) before they reach WeatherKit. They're never saved.
/// - Saved: the last daily forecast (no location) in UserDefaults, so the next launch shows it at
///   once while a fresh one loads, with the date of the last snowy day (for "first snow").
/// - One request: daily from yesterday for ten days, hourly for three (rain timing).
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

    public func permission() -> LocationPermission {
        Self.permission(CLLocationManager().authorizationStatus)
    }

    public func requestPermission() async -> LocationPermission {
        Self.permission(await LocationAsker().ask())
    }

    static func permission(_ status: CLAuthorizationStatus) -> LocationPermission {
        switch status {
        case .notDetermined: .notAsked
        case .authorizedWhenInUse, .authorizedAlways: .allowed
        case .denied, .restricted: .denied
        @unknown default: .denied
        }
    }

    @concurrent
    public func fetch() async throws -> ForecastSnapshot {
        switch permission() {
        case .notAsked: throw ForecastError.notAsked
        case .denied: throw ForecastError.notAllowed
        case .allowed: break
        }
        let location = WeatherMapping.coarse(try await Self.currentLocation())
        let service = WeatherService.shared
        let calendar = Calendar.autoupdatingCurrent
        let now = Date()
        let today = calendar.startOfDay(for: now)
        // From yesterday ("8° colder than yesterday"), ten days; hourly for three days (rain timing).
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let dailyEnd = calendar.date(byAdding: .day, value: 10, to: today)!
        let hourlyEnd = calendar.date(byAdding: .day, value: 3, to: today)!
        let daily: Forecast<DayWeather>, hourly: Forecast<HourWeather>
        do {
            (daily, hourly) = try await service.weather(
                for: location,
                including: .daily(startDate: yesterday, endDate: dailyEnd), .hourly(startDate: today, endDate: hourlyEnd))
        } catch {
            throw ForecastError.unavailable
        }
        let credit = (try? await service.attribution).map(WeatherMapping.credit) ?? .apple
        let parts = WeatherMapping.partChances(hourly.forecast.map { ($0.date, $0.precipitationChance) }, calendar: calendar)
        let days = daily.forecast.map { day in
            var forecast = WeatherMapping.day(date: day.date, condition: day.condition,
                                              high: day.highTemperature, low: day.lowTemperature,
                                              chance: day.precipitationChance, precipitation: day.precipitation,
                                              calendar: calendar)
            forecast.partChances = parts[forecast.stamp]
            forecast.rainMM = day.precipitationAmountByType.rainfall.converted(to: .millimeters).value
            return forecast
        }
        guard !days.isEmpty else { throw ForecastError.unavailable }
        let snapshot = ForecastSnapshot(days: days, fetchedAt: now, credit: credit)
            .carryingHistory(from: saved(), now: now, calendar: calendar)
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
        // Keeps When-In-Use in force while the fix comes in (it was granted before `fetch`).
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

/// Shows the When-In-Use prompt and waits for the answer (the manager lives on the main actor).
@MainActor
final class LocationAsker: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var answer: CheckedContinuation<CLAuthorizationStatus, Never>?

    func ask() async -> CLAuthorizationStatus {
        guard manager.authorizationStatus == .notDetermined else { return manager.authorizationStatus }
        return await withCheckedContinuation { continuation in
            answer = continuation
            manager.delegate = self
            manager.requestWhenInUseAuthorization()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        guard status != .notDetermined, let answer else { return }
        self.answer = nil
        answer.resume(returning: status)
    }
}

/// WeatherKit values → CalEngine's `DayForecast` (pure, tested in CalWeatherTests).
public enum WeatherMapping {
    public static func sky(_ condition: WeatherCondition) -> DayForecast.Sky {
        switch condition {
        case .clear, .mostlyClear, .hot, .frigid: .clear
        case .breezy, .windy: .windy
        case .partlyCloudy: .partlyCloudy
        case .cloudy, .mostlyCloudy, .blowingDust: .cloudy
        case .foggy, .haze, .smoky: .fog
        case .drizzle, .rain, .heavyRain, .sunShowers, .freezingDrizzle, .freezingRain, .hail,
             .tropicalStorm, .hurricane: .rain
        case .isolatedThunderstorms, .scatteredThunderstorms, .thunderstorms, .strongStorms: .thunderstorm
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

    /// Hourly chances → each day's highest chance per part (morning 6–12, afternoon 12–18, evening
    /// 18–24), keyed by `DayForecast.stamp`. Days the hours don't fully reach get what they cover.
    public static func partChances(_ hours: [(date: Date, chance: Double)], calendar: Calendar) -> [Int: [Double]] {
        var out: [Int: [Double]] = [:]
        for (date, chance) in hours {
            let hour = calendar.component(.hour, from: date)
            guard let part = DayPart.allCases.first(where: { $0.hours.contains(hour) }) else { continue }
            let key = DayForecast.stamp(date, calendar: calendar)
            var parts = out[key] ?? Array(repeating: 0, count: DayPart.allCases.count)
            parts[part.rawValue] = max(parts[part.rawValue], min(max(chance, 0), 1))
            out[key] = parts
        }
        return out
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
