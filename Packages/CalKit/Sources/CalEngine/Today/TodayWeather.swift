import Foundation
import Observation
import CalCore

// The Today headline's weather: a daily forecast per day (no location kept), the one word the
// headline says about a day, and the per-day cache with its refresh rule. The forecast itself comes
// from a `ForecastSource`: CalWeather's WeatherKit + CoreLocation service in the app, a fixed one in
// tests, previews and screenshots.

// MARK: - Values

/// One day of a daily forecast, as the weather service hands it over. Keyed by calendar date
/// (year, month, day), so a time-zone change doesn't shift it to another day.
public nonisolated struct DayForecast: Sendable, Equatable, Codable {
    public enum Sky: String, Sendable, Codable {
        case clear, partlyCloudy, cloudy, rain, snow
    }

    public enum Precipitation: String, Sendable, Codable {
        case none, rain, snow
    }

    public var year: Int
    public var month: Int
    public var day: Int
    public var sky: Sky
    /// Degrees Celsius.
    public var highC: Double
    public var lowC: Double
    /// 0…1.
    public var precipitationChance: Double
    public var precipitation: Precipitation

    public init(year: Int, month: Int, day: Int, sky: Sky, highC: Double, lowC: Double,
                precipitationChance: Double = 0, precipitation: Precipitation = .none) {
        self.year = year
        self.month = month
        self.day = day
        self.sky = sky
        self.highC = highC
        self.lowC = lowC
        self.precipitationChance = precipitationChance
        self.precipitation = precipitation
    }

    public init(on date: Date, calendar: Calendar, sky: Sky, highC: Double, lowC: Double,
                precipitationChance: Double = 0, precipitation: Precipitation = .none) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 0, month: c.month ?? 0, day: c.day ?? 0, sky: sky, highC: highC, lowC: lowC,
                  precipitationChance: precipitationChance, precipitation: precipitation)
    }

    public func isOn(_ date: Date, calendar: Calendar) -> Bool {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return c.year == year && c.month == month && c.day == day
    }
}

/// The one thing the headline says about a day's weather.
public nonisolated enum WeatherWord: String, Sendable, CaseIterable {
    /// 맑아요 · sunny
    case clear
    /// 흐려요 · cloudy
    case cloudy
    /// 비 와요 · rain
    case rain
    /// 눈 와요 · snow
    case snow
    /// 추워요 · cold
    case cold
    /// 더워요 · hot
    case hot
}

nonisolated extension DayForecast {
    /// Rain or snow is worth saying from this chance on.
    public static let wetChance = 0.4
    /// "Cold" when the high stays at or below this (°C)…
    public static let coldHigh = 3.0
    /// …or the low drops to this (°C).
    public static let coldLow = -6.0
    /// "Hot" when the high reaches this (°C).
    public static let hotHigh = 30.0

    /// The most salient thing about the day: snow, then rain (when likely), then cold or heat,
    /// then the sky. A rainy sky with a low chance reads as cloudy.
    public var word: WeatherWord {
        let kind: Precipitation = precipitation != .none ? precipitation
            : sky == .snow ? .snow : sky == .rain ? .rain : .none
        if precipitationChance >= Self.wetChance {
            if kind == .snow { return .snow }
            if kind == .rain { return .rain }
        }
        if highC <= Self.coldHigh || lowC <= Self.coldLow { return .cold }
        if highC >= Self.hotHigh { return .hot }
        switch sky {
        case .clear, .partlyCloudy: return .clear
        case .cloudy, .rain, .snow: return .cloudy
        }
    }
}

/// What the weather mark and legal link show (WeatherKit `WeatherService.attribution`).
public nonisolated struct WeatherCredit: Sendable, Equatable, Codable {
    public var serviceName: String
    public var markLightURL: URL?
    public var markDarkURL: URL?
    public var legalPageURL: URL

    public init(serviceName: String, markLightURL: URL?, markDarkURL: URL?, legalPageURL: URL) {
        self.serviceName = serviceName
        self.markLightURL = markLightURL
        self.markDarkURL = markDarkURL
        self.legalPageURL = legalPageURL
    }

    /// Used until WeatherKit's own attribution arrives: the text mark and Apple's legal page.
    public static let apple = WeatherCredit(
        serviceName: "Apple Weather", markLightURL: nil, markDarkURL: nil,
        legalPageURL: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
}

/// A daily forecast as fetched at one moment.
public nonisolated struct ForecastSnapshot: Sendable, Equatable, Codable {
    public var days: [DayForecast]
    public var fetchedAt: Date
    public var credit: WeatherCredit

    public init(days: [DayForecast], fetchedAt: Date, credit: WeatherCredit = .apple) {
        self.days = days
        self.fetchedAt = fetchedAt
        self.credit = credit
    }
}

public nonisolated enum ForecastError: Error, Sendable, Equatable {
    /// Location permission denied or restricted, or Location Services off.
    case notAllowed
    /// Offline, no location fix in time, or the weather service failed.
    case unavailable
}

/// Where forecasts come from.
public nonisolated protocol ForecastSource: Sendable {
    /// The last saved snapshot, read synchronously (cheap; may be stale). Nil when none.
    nonisolated func saved() -> ForecastSnapshot?
    /// A fresh daily forecast for where the phone is. Asks for location permission the first time.
    /// Throws `ForecastError`.
    nonisolated func fetch() async throws -> ForecastSnapshot
    /// Drops the saved snapshot (permission was withdrawn).
    nonisolated func forget()
}

// MARK: - Cache

/// The forecast the Today headline reads, shared by the app (Today's model is recreated on every
/// tab switch; this isn't). Starts from the saved snapshot so the first frame never waits; `refresh`
/// fetches in the background when the snapshot is from another day, older than `maxAge`, or missing,
/// and backs off `retryAfter` after a failure or a "no" to location.
@Observable
public final class TodayWeather {
    public enum Status: Equatable, Sendable {
        case idle, loading, ready, notAllowed, failed
    }

    public private(set) var snapshot: ForecastSnapshot?
    public private(set) var status: Status = .idle
    @ObservationIgnored private let source: (any ForecastSource)?
    @ObservationIgnored private var lastAttempt: Date?
    @ObservationIgnored private var inFlight = false

    /// A forecast older than this is fetched again (daily forecasts barely move within an hour).
    public static let maxAge: TimeInterval = 60 * 60
    /// After a failure or a "no", wait this long before trying again.
    public static let retryAfter: TimeInterval = 10 * 60
    /// A snapshot older than this isn't shown at all (offline for half a day: say the schedule).
    public static let showFor: TimeInterval = 12 * 60 * 60

    public init(source: (any ForecastSource)?) {
        self.source = source
        snapshot = source?.saved()
        if snapshot != nil { status = .ready }
    }

    /// The forecast for `day`, if there's a usable one: today or later, from a snapshot under
    /// `showFor` old. Past days never show weather.
    public func forecast(for day: Date, now: Date, clock: Clock) -> DayForecast? {
        guard let snapshot, now.timeIntervalSince(snapshot.fetchedAt) < Self.showFor,
              clock.startOfDay(day) >= clock.startOfDay(now) else { return nil }
        return snapshot.days.first { $0.isOn(day, calendar: clock.calendar) }
    }

    public var credit: WeatherCredit { snapshot?.credit ?? .apple }

    /// The refresh rule, as a pure function.
    public static func needsRefresh(snapshot: ForecastSnapshot?, status: Status, lastAttempt: Date?,
                                    now: Date, calendar: Calendar) -> Bool {
        if let lastAttempt, status == .failed || status == .notAllowed,
           now.timeIntervalSince(lastAttempt) < retryAfter, now >= lastAttempt {
            return false
        }
        guard let snapshot else { return true }
        if !calendar.isDate(snapshot.fetchedAt, inSameDayAs: now) { return true }
        return now.timeIntervalSince(snapshot.fetchedAt) >= maxAge || now < snapshot.fetchedAt
    }

    /// Fetches when `needsRefresh` says so. Never throws; the headline falls back to the schedule
    /// while there's no forecast.
    public func refresh(now: Date, clock: Clock) async {
        guard let source, !inFlight,
              Self.needsRefresh(snapshot: snapshot, status: status, lastAttempt: lastAttempt,
                                now: now, calendar: clock.calendar) else { return }
        inFlight = true
        defer { inFlight = false }
        lastAttempt = now
        if snapshot == nil { status = .loading }
        do {
            snapshot = try await source.fetch()
            status = .ready
        } catch ForecastError.notAllowed {
            snapshot = nil
            source.forget()
            status = .notAllowed
        } catch {
            status = .failed // a usable snapshot stays
        }
    }
}

// MARK: - Fixed source

/// A source that always answers with the same days (tests, previews, screenshots).
public nonisolated struct FixedForecastSource: ForecastSource {
    public var snapshot: ForecastSnapshot?
    public var error: ForecastError?
    public var savesSnapshot: Bool

    public init(snapshot: ForecastSnapshot?, error: ForecastError? = nil, savesSnapshot: Bool = true) {
        self.snapshot = snapshot
        self.error = error
        self.savesSnapshot = savesSnapshot
    }

    public nonisolated func saved() -> ForecastSnapshot? { savesSnapshot ? snapshot : nil }

    public nonisolated func fetch() async throws -> ForecastSnapshot {
        if let error { throw error }
        guard let snapshot else { throw ForecastError.unavailable }
        return snapshot
    }

    public nonisolated func forget() {}

    /// Mock days from `start`, one per word (screenshots, previews, tests). Values are typical for
    /// each word: rain/snow likely, cold below freezing, hot above 30 °C.
    public static func mock(_ words: [WeatherWord], from start: Date, clock: Clock) -> FixedForecastSource {
        let days = words.enumerated().map { i, word in
            let (sky, high, low, chance, kind): (DayForecast.Sky, Double, Double, Double, DayForecast.Precipitation) =
                switch word {
                case .clear: (.clear, 9, 1, 0.1, .none)
                case .cloudy: (.cloudy, 8, 2, 0.2, .none)
                case .rain: (.rain, 7, 3, 0.8, .rain)
                case .snow: (.snow, 1, -4, 0.7, .snow)
                case .cold: (.clear, -1, -9, 0, .none)
                case .hot: (.clear, 31, 22, 0, .none)
                }
            return DayForecast(on: clock.day(start, plus: i), calendar: clock.calendar, sky: sky, highC: high, lowC: low,
                               precipitationChance: chance, precipitation: kind)
        }
        return FixedForecastSource(snapshot: ForecastSnapshot(days: days, fetchedAt: clock.now()))
    }

    /// The sample week: today sunny, tomorrow cold, then rain, cloudy, snow, hot, sunny.
    public static func sampleWeek(from start: Date, clock: Clock) -> FixedForecastSource {
        mock([.clear, .cold, .rain, .cloudy, .snow, .hot, .clear], from: start, clock: clock)
    }
}
