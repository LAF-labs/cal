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
        /// Thunder (a kind of rain for the words), fog or haze (cloudy), strong wind (clear).
        case thunderstorm, fog, windy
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
    /// The highest chance of rain or snow in each part of the day, from the hourly forecast:
    /// `DayPart.morning` (6–12), `.afternoon` (12–18), `.evening` (18–24). Nil beyond the hourly
    /// forecast (and in snapshots saved before it).
    public var partChances: [Double]?
    /// Expected rainfall, millimetres. Nil when unknown.
    public var rainMM: Double?

    public init(year: Int, month: Int, day: Int, sky: Sky, highC: Double, lowC: Double,
                precipitationChance: Double = 0, precipitation: Precipitation = .none,
                partChances: [Double]? = nil, rainMM: Double? = nil) {
        self.year = year
        self.month = month
        self.day = day
        self.sky = sky
        self.highC = highC
        self.lowC = lowC
        self.precipitationChance = precipitationChance
        self.precipitation = precipitation
        self.partChances = partChances
        self.rainMM = rainMM
    }

    public init(on date: Date, calendar: Calendar, sky: Sky, highC: Double, lowC: Double,
                precipitationChance: Double = 0, precipitation: Precipitation = .none,
                partChances: [Double]? = nil, rainMM: Double? = nil) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 0, month: c.month ?? 0, day: c.day ?? 0, sky: sky, highC: highC, lowC: lowC,
                  precipitationChance: precipitationChance, precipitation: precipitation,
                  partChances: partChances, rainMM: rainMM)
    }

    /// The day as one sortable number, 20261214.
    public var stamp: Int { year * 10_000 + month * 100 + day }

    public static func stamp(_ date: Date, calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0)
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
            : sky == .snow ? .snow : sky == .rain || sky == .thunderstorm ? .rain : .none
        if precipitationChance >= Self.wetChance {
            if kind == .snow { return .snow }
            if kind == .rain { return .rain }
        }
        if highC <= Self.coldHigh || lowC <= Self.coldLow { return .cold }
        if highC >= Self.hotHigh { return .hot }
        switch sky {
        case .clear, .partlyCloudy, .windy: return .clear
        case .cloudy, .rain, .snow, .thunderstorm, .fog: return .cloudy
        }
    }

    /// The headline's icon (canvas board 14): the word's icon, refined by the sky (thunder,
    /// fog, wind, a few clouds) and the rain amount; the night versions only `night` (today after
    /// sunset hours, as the night lines).
    public func icon(night: Bool) -> WeatherIcon {
        switch word {
        case .snow: return .snow
        case .rain:
            if sky == .thunderstorm { return .thunderstorm }
            return (rainMM ?? 0) >= WeatherMoment.heavyRainMM ? .heavyRain : .rain
        case .cold: return .cold
        case .hot: return .hot
        case .clear, .cloudy:
            switch sky {
            case .thunderstorm: return .thunderstorm
            case .fog: return .fog
            case .windy: return .wind
            case .partlyCloudy: return night ? .partlyCloudyNight : .partlyCloudy
            case .clear: return night ? .clearNight : .clear
            case .cloudy, .rain, .snow: return .cloudy
            }
        }
    }
}

/// The weather icons the headline draws (SF Symbols in FeatureToday).
public nonisolated enum WeatherIcon: String, Sendable, CaseIterable {
    case clear, clearNight, partlyCloudy, partlyCloudyNight, cloudy
    case rain, heavyRain, thunderstorm, snow, fog, wind, cold, hot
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

/// A daily forecast as fetched at one moment (from yesterday on, so "colder than yesterday" works),
/// plus the little history "first snow" needs. No location.
public nonisolated struct ForecastSnapshot: Sendable, Equatable, Codable {
    public var days: [DayForecast]
    public var fetchedAt: Date
    public var credit: WeatherCredit
    /// The last past day that had snow (`DayForecast.stamp`), as far as the app has seen.
    public var lastSnow: Int?
    /// The first day the app kept a forecast (`DayForecast.stamp`): "first snow" is only claimed
    /// when it has watched the season from its start.
    public var trackingSince: Int?

    public init(days: [DayForecast], fetchedAt: Date, credit: WeatherCredit = .apple,
                lastSnow: Int? = nil, trackingSince: Int? = nil) {
        self.days = days
        self.fetchedAt = fetchedAt
        self.credit = credit
        self.lastSnow = lastSnow
        self.trackingSince = trackingSince
    }

    /// This fresh snapshot with the history carried over from `old`: `trackingSince` kept (or
    /// today), `lastSnow` moved to the latest snowy day before today.
    public func carryingHistory(from old: ForecastSnapshot?, now: Date, calendar: Calendar) -> ForecastSnapshot {
        var out = self
        let today = DayForecast.stamp(now, calendar: calendar)
        out.trackingSince = old?.trackingSince ?? old?.days.map(\.stamp).min().map { min($0, today) } ?? today
        let snowed = days.filter { $0.stamp < today && $0.word == .snow }.map(\.stamp).max()
        out.lastSnow = [old?.lastSnow, snowed].compactMap { $0 }.max()
        return out
    }
}

public nonisolated enum ForecastError: Error, Sendable, Equatable {
    /// Location permission denied or restricted, or Location Services off.
    case notAllowed
    /// Location permission not asked yet: Cal asks only from the "See weather here" button or
    /// Settings › Weather, never by itself.
    case notAsked
    /// Offline, no location fix in time, or the weather service failed.
    case unavailable
}

/// Location permission for the weather, as Cal sees it (approximate, When In Use).
public nonisolated enum LocationPermission: String, Sendable, Equatable {
    case notAsked, allowed, denied
}

/// Where forecasts come from.
public nonisolated protocol ForecastSource: Sendable {
    /// The location permission now (cheap, synchronous).
    nonisolated func permission() -> LocationPermission
    /// Shows the system prompt if it hasn't been answered; returns the answer.
    nonisolated func requestPermission() async -> LocationPermission
    /// The last saved snapshot, read synchronously (cheap; may be stale). Nil when none.
    nonisolated func saved() -> ForecastSnapshot?
    /// A fresh daily forecast for where the phone is. Never asks for permission: throws `.notAsked`
    /// until it's been given. Throws `ForecastError`.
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
        case idle, loading, ready, notAsked, notAllowed, failed
    }

    public private(set) var snapshot: ForecastSnapshot?
    public private(set) var status: Status = .idle
    /// Location permission, read from the source at start, on each refresh and after `requestLocation`.
    public private(set) var permission: LocationPermission = .notAsked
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
        permission = source?.permission() ?? .notAsked
        snapshot = permission == .allowed ? source?.saved() : nil
        if snapshot != nil { status = .ready }
    }

    /// Today shows the one-time "See weather here" button while nobody has answered the
    /// location prompt (canvas board 13). Never shown again once answered.
    public var asksForLocation: Bool { source != nil && permission == .notAsked }

    /// The "See weather here" button and Settings › Weather: the system prompt (approximate
    /// location), then a forecast right away if allowed.
    public func requestLocation(now: Date, clock: Clock) async {
        guard let source else { return }
        permission = await source.requestPermission()
        lastAttempt = nil
        status = .idle
        await refresh(now: now, clock: clock)
    }

    /// Re-reads the permission (back from iOS Settings). A withdrawn permission drops the forecast.
    public func checkPermission() {
        guard let source else { return }
        let now = source.permission()
        guard now != permission else { return }
        permission = now
        if now != .allowed {
            snapshot = nil
            source.forget()
            status = now == .notAsked ? .notAsked : .notAllowed
        } else {
            lastAttempt = nil
            status = snapshot == nil ? .idle : .ready
        }
    }

    /// The forecast for `day`, if there's a usable one: today or later, from a snapshot under
    /// `showFor` old. Past days never show weather.
    public func forecast(for day: Date, now: Date, clock: Clock) -> DayForecast? {
        guard let snapshot, now.timeIntervalSince(snapshot.fetchedAt) < Self.showFor,
              clock.startOfDay(day) >= clock.startOfDay(now) else { return nil }
        return snapshot.days.first { $0.isOn(day, calendar: clock.calendar) }
    }

    public var credit: WeatherCredit { snapshot?.credit ?? .apple }

    /// Everything the headline's weather line needs about `day`: its forecast, the day before's
    /// high (for "8° colder than yesterday") and whether its snow would be the season's first.
    public func context(for day: Date, now: Date, clock: Clock) -> WeatherContext? {
        guard let snapshot, let forecast = forecast(for: day, now: now, clock: clock) else { return nil }
        let before = snapshot.days.first { $0.isOn(clock.day(day, plus: -1), calendar: clock.calendar) }
        return WeatherContext(forecast: forecast, previousHighC: before?.highC,
                              firstSnow: WeatherContext.isFirstSnow(forecast, in: snapshot, now: now, calendar: clock.calendar))
    }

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
        guard let source, !inFlight else { return }
        checkPermission()
        guard permission == .allowed else {
            status = permission == .notAsked ? .notAsked : .notAllowed
            return
        }
        guard Self.needsRefresh(snapshot: snapshot, status: status, lastAttempt: lastAttempt,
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
            permission = .denied
        } catch ForecastError.notAsked {
            status = .notAsked
            permission = .notAsked
        } catch {
            status = .failed // a usable snapshot stays
        }
    }
}

// MARK: - Fixed source

/// The fixed source's permission: asked once, then the answer sticks (a class, so copies share it).
nonisolated final class PermissionBox: @unchecked Sendable {
    private let lock = NSLock()
    private var current: LocationPermission
    private let answer: LocationPermission

    init(_ start: LocationPermission, answer: LocationPermission) {
        current = start
        self.answer = answer
    }

    var value: LocationPermission { lock.withLock { current } }

    func ask() -> LocationPermission {
        lock.withLock {
            if current == .notAsked { current = answer }
            return current
        }
    }
}

/// A source that always answers with the same days (tests, previews, screenshots).
public nonisolated struct FixedForecastSource: ForecastSource {
    public var snapshot: ForecastSnapshot?
    public var error: ForecastError?
    public var savesSnapshot: Bool
    private let location: PermissionBox

    /// - Parameters:
    ///   - permission: the location permission at start (`.notAsked`: Today shows the button).
    ///   - answer: what the prompt answers when asked.
    public init(snapshot: ForecastSnapshot?, error: ForecastError? = nil, savesSnapshot: Bool = true,
                permission: LocationPermission = .allowed, answer: LocationPermission = .allowed) {
        self.snapshot = snapshot
        self.error = error
        self.savesSnapshot = savesSnapshot
        location = PermissionBox(permission, answer: answer)
    }

    public nonisolated func permission() -> LocationPermission { location.value }

    public nonisolated func requestPermission() async -> LocationPermission { location.ask() }

    public nonisolated func saved() -> ForecastSnapshot? { savesSnapshot && location.value == .allowed ? snapshot : nil }

    public nonisolated func fetch() async throws -> ForecastSnapshot {
        switch location.value {
        case .notAsked: throw ForecastError.notAsked
        case .denied: throw ForecastError.notAllowed
        case .allowed: break
        }
        if let error { throw error }
        guard let snapshot else { throw ForecastError.unavailable }
        return snapshot
    }

    public nonisolated func forget() {}

    /// Mock days from `start`, one per word (screenshots, previews, tests). Values are typical for
    /// each word: rain/snow likely, cold below freezing, hot above 30 °C.
    public static func mock(_ words: [WeatherWord], from start: Date, clock: Clock) -> FixedForecastSource {
        mock(days: words.map { word in
            switch word {
            case .clear: .clear
            case .cloudy: .cloudy
            case .rain: .rain
            case .snow: .snow
            case .cold: .cold
            case .hot: .hot
            }
        }, from: start, clock: clock)
    }

    /// Mock days from `start`, one per kind, plus a mild, clear yesterday (9°) for the big-change
    /// lines. `-mockWeather` in Debug builds takes these names.
    public static func mock(days kinds: [MockDay], from start: Date, clock: Clock,
                            permission: LocationPermission = .allowed) -> FixedForecastSource {
        let cal = clock.calendar
        let yesterday = DayForecast(on: clock.day(start, plus: -1), calendar: cal, sky: .clear, highC: 9, lowC: 1)
        let days = kinds.enumerated().map { i, kind in kind.forecast(on: clock.day(start, plus: i), calendar: cal) }
        let today = DayForecast.stamp(start, calendar: cal)
        // "First snow" needs a season watched from its start; plain "snow" had snow ten days ago.
        let first = kinds.contains(.firstSnow)
        let snapshot = ForecastSnapshot(
            days: [yesterday] + days, fetchedAt: clock.now(),
            lastSnow: first ? nil : DayForecast.stamp(clock.day(start, plus: -10), calendar: cal),
            trackingSince: today - 20_000)
        return FixedForecastSource(snapshot: snapshot, permission: permission)
    }

    /// The sample week: today sunny, tomorrow cold, then rain, cloudy, snow, hot, sunny.
    public static func sampleWeek(from start: Date, clock: Clock, permission: LocationPermission = .allowed) -> FixedForecastSource {
        mock(days: [.clear, .cold, .rain, .cloudy, .snow, .hot, .clear], from: start, clock: clock, permission: permission)
    }
}

/// Named mock days for screenshots and tests (`-mockWeather rainMorning,colder,…`).
public nonisolated enum MockDay: String, Sendable, CaseIterable {
    case clear, mild, cloudy
    /// Rain in the afternoon (hourly parts: afternoon 80 %).
    case rain
    case rainMorning, rainEvening, rainAllDay, rainMaybe, heavyRain
    case snow, firstSnow, cold, bitter, hot, heatWave
    /// 8° below / above the day before (a 9° yesterday, as `mock(days:)` adds).
    case colder, warmer
    /// For the icon set: a few clouds, thunder, fog, wind.
    case partlyCloudy, thunderstorm, fog, windy

    public func forecast(on date: Date, calendar: Calendar) -> DayForecast {
        func day(_ sky: DayForecast.Sky, _ high: Double, _ low: Double, _ chance: Double = 0,
                 _ kind: DayForecast.Precipitation = .none, parts: [Double]? = nil, mm: Double? = nil) -> DayForecast {
            DayForecast(on: date, calendar: calendar, sky: sky, highC: high, lowC: low, precipitationChance: chance,
                        precipitation: kind, partChances: parts, rainMM: mm)
        }
        return switch self {
        case .clear: day(.clear, 9, 1, 0.1)
        case .mild: day(.clear, 21, 12, 0.05)
        case .cloudy: day(.cloudy, 8, 2, 0.2)
        case .rain: day(.rain, 7, 3, 0.8, .rain, parts: [0.1, 0.8, 0.3], mm: 4)
        case .rainMorning: day(.rain, 8, 3, 0.7, .rain, parts: [0.7, 0.2, 0.1], mm: 3)
        case .rainEvening: day(.rain, 9, 4, 0.7, .rain, parts: [0.1, 0.2, 0.7], mm: 3)
        case .rainAllDay: day(.rain, 6, 3, 0.9, .rain, parts: [0.8, 0.9, 0.8], mm: 8)
        case .rainMaybe: day(.cloudy, 8, 3, 0.5, .rain, parts: [0.2, 0.5, 0.3], mm: 1)
        case .heavyRain: day(.rain, 7, 4, 0.95, .rain, parts: [0.9, 0.95, 0.9], mm: 25)
        case .snow, .firstSnow: day(.snow, 1, -4, 0.7, .snow, parts: [0.7, 0.6, 0.3])
        case .cold: day(.clear, -1, -9)
        case .bitter: day(.clear, -6, -13)
        case .hot: day(.clear, 31, 22)
        case .heatWave: day(.clear, 35, 26)
        case .colder: day(.cloudy, 1, -3, 0.2)
        case .warmer: day(.clear, 17, 6, 0.1)
        case .partlyCloudy: day(.partlyCloudy, 11, 3, 0.1)
        case .thunderstorm: day(.thunderstorm, 24, 18, 0.8, .rain, parts: [0.2, 0.8, 0.5], mm: 9)
        case .fog: day(.fog, 10, 5, 0.1)
        case .windy: day(.windy, 12, 4, 0.1)
        }
    }
}
