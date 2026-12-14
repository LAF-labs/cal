import Foundation
import CalCore

// The Today headline's words about the weather (owner-approved phrase bank, docs/weather-copy.md).
// What matters most about a day is a `WeatherMoment`; the moment, the day and how many events it has
// pick a template in the `Today` table. Every key lives in `WeatherCopy.keys`, so the bank has one
// place in code; the strings themselves are in Today.xcstrings.

// MARK: - Context

/// What the headline knows about a day's weather.
public nonisolated struct WeatherContext: Equatable, Sendable {
    public var forecast: DayForecast
    /// The high of the day before, °C (from the same forecast). Nil when unknown.
    public var previousHighC: Double?
    /// This day's snow would be the season's first the app has seen.
    public var firstSnow: Bool

    public init(forecast: DayForecast, previousHighC: Double? = nil, firstSnow: Bool = false) {
        self.forecast = forecast
        self.previousHighC = previousHighC
        self.firstSnow = firstSnow
    }

    /// Snow on `forecast`'s day and none earlier this season: no snowy past day since the season
    /// began (1 September; 1 March south of the equator) and none in the forecast before it. Only
    /// claimed when the app has watched the season from before 1 November (1 May), so a phone
    /// set up in midwinter never calls the next snow "first".
    public static func isFirstSnow(_ forecast: DayForecast, in snapshot: ForecastSnapshot, now: Date,
                                   calendar: Calendar, southern: Bool = WeatherContext.southernHemisphere) -> Bool {
        guard forecast.word == .snow, let since = snapshot.trackingSince else { return false }
        let startMonth = southern ? 3 : 9
        let seasonYear = forecast.month >= startMonth ? forecast.year : forecast.year - 1
        let seasonStart = seasonYear * 10_000 + startMonth * 100 + 1
        guard since <= seasonStart + 200 else { return false } // watching by 1 Nov / 1 May
        if let last = snapshot.lastSnow, last >= seasonStart { return false }
        let today = DayForecast.stamp(now, calendar: calendar)
        return !snapshot.days.contains { $0.stamp >= today && $0.stamp < forecast.stamp && $0.word == .snow }
    }

    /// From the device's region (no location kept): where the snow season starts in March.
    public static var southernHemisphere: Bool {
        ["AU", "NZ", "AR", "CL", "UY", "PY", "ZA", "LS", "BR"].contains(Locale.current.region?.identifier ?? "")
    }
}

// MARK: - Moments

/// The part of a day: rain timing and night-time lines.
public nonisolated enum DayPart: Int, Sendable, CaseIterable {
    case morning, afternoon, evening

    /// Hours each part covers: 6–12, 12–18, 18–24.
    public var hours: Range<Int> {
        switch self {
        case .morning: 6..<12
        case .afternoon: 12..<18
        case .evening: 18..<24
        }
    }
}

/// The one thing worth saying about a day's weather, most important first.
public nonisolated enum WeatherMoment: Equatable, Sendable {
    public enum Rain: String, Sendable {
        case morning, afternoon, evening, night, allDay, maybe, heavy, over, day
    }

    case firstSnow, snow
    case rain(Rain)
    /// The high is this many degrees (user's unit) below / above the day before.
    case colder(Int), warmer(Int)
    case bitterCold, cold, heatWave, hot, warmNight
    case mild, clear, clearNight, cloudy, cloudyNight

    /// The key segment ("rain.afternoon", "colder").
    public var key: String {
        switch self {
        case .firstSnow: "firstSnow"
        case .snow: "snow"
        case .rain(let r): "rain.\(r.rawValue)"
        case .colder: "colder"
        case .warmer: "warmer"
        case .bitterCold: "bitterCold"
        case .cold: "cold"
        case .heatWave: "heatWave"
        case .hot: "hot"
        case .warmNight: "warmNight"
        case .mild: "mild"
        case .clear: "clear"
        case .clearNight: "clearNight"
        case .cloudy: "cloudy"
        case .cloudyNight: "cloudyNight"
        }
    }

    /// Degrees of change for `{n}`, if any.
    public var degrees: Int? {
        switch self {
        case .colder(let n), .warmer(let n): n
        default: nil
        }
    }

    /// Thresholds, °C.
    public static let bigChange = 7.0
    public static let bitterLow = -10.0
    public static let heatWaveHigh = 33.0
    public static let warmNightLow = 25.0
    public static let mildHighs = 18.0...26.0
    public static let heavyRainMM = 10.0
    /// Below this chance a likely rain day reads "might rain".
    public static let sureRain = 0.6

    /// What matters most about the day, first match wins: first snow, snow, rain (with its timing),
    /// a big change from the day before, bitter cold / cold / heat wave / hot / a warm night, a mild
    /// clear day, then the sky.
    ///
    /// - Parameters:
    ///   - daysAhead: 0 = today.
    ///   - hour: the hour now (today only: past rain windows and night-time lines).
    ///   - fahrenheit: `{n}` in °F (the threshold stays 7 °C).
    public static func resolve(_ context: WeatherContext, daysAhead: Int, hour: Int, fahrenheit: Bool) -> WeatherMoment {
        let f = context.forecast
        let isToday = daysAhead == 0
        let night = isToday && (hour >= 18 || hour < 5)
        switch f.word {
        case .snow:
            return context.firstSnow ? .firstSnow : .snow
        case .rain:
            return .rain(rainTiming(f, isToday: isToday, tomorrow: daysAhead == 1, hour: hour))
        default:
            break
        }
        if let before = context.previousHighC, abs(f.highC - before) >= bigChange {
            let n = Int((abs(f.highC - before) * (fahrenheit ? 1.8 : 1)).rounded())
            return f.highC < before ? .colder(n) : .warmer(n)
        }
        if f.lowC <= bitterLow { return .bitterCold }
        if f.word == .cold { return .cold }
        if night && f.lowC >= warmNightLow { return .warmNight }
        if f.highC >= heatWaveHigh { return .heatWave }
        if f.word == .hot { return .hot }
        if f.word == .clear {
            if night { return .clearNight }
            return f.sky == .clear && mildHighs.contains(f.highC) ? .mild : .clear
        }
        return night ? .cloudyNight : .cloudy
    }

    static func rainTiming(_ f: DayForecast, isToday: Bool, tomorrow: Bool, hour: Int) -> Rain {
        if let mm = f.rainMM, mm >= heavyRainMM { return .heavy }
        if f.precipitationChance < sureRain { return .maybe }
        guard let parts = f.partChances, parts.count == DayPart.allCases.count else { return .day }
        let wet = DayPart.allCases.filter { parts[$0.rawValue] >= DayForecast.wetChance }
        guard !wet.isEmpty else { return .day }
        guard isToday || tomorrow else { return .day }
        // Today: a window that's over doesn't count any more.
        let ahead = isToday ? wet.filter { hour < $0.hours.upperBound } : wet
        if ahead.isEmpty { return .over }
        if ahead.count >= 2 { return .allDay }
        switch ahead[0] {
        case .morning: return .morning
        case .afternoon: return .afternoon
        case .evening: return isToday && hour >= 18 ? .night : .evening
        }
    }
}

// MARK: - Keys

/// The phrase bank's keys and how many variants each has. Template keys in the `Today` table:
///
/// - `weather.full.<moment>.<when>.<i>`: a day with no events (the longer line; `*…*` is strong).
/// - `weather.short.<moment>.<when>`: a day with events (one line), then the events line.
/// - `headline.events.few` / `.busy.today` / `.busy.later`: "▬ 일정 2개 있어요." / "▬ 일정 4개, 바쁜 하루예요."
///
/// `<when>` is `today`, `afternoon` (clear only), `tomorrow` or `later`; a missing cell falls back
/// along `afternoon → today`, `tomorrow → later`.
public nonisolated enum WeatherCopy {
    /// Full lines: (moment key, when) → variant count.
    public static let full: [String: Int] = [
        "clear.today": 3, "clear.afternoon": 2, "clear.tomorrow": 2, "clear.later": 2,
        "clearNight.today": 1,
        "mild.today": 2, "mild.later": 1,
        "cloudy.today": 3, "cloudy.tomorrow": 2, "cloudy.later": 1,
        "cloudyNight.today": 1,
        "rain.morning.today": 1, "rain.afternoon.today": 1, "rain.evening.today": 1, "rain.night.today": 1,
        "rain.allDay.today": 2, "rain.heavy.today": 1, "rain.maybe.today": 1, "rain.over.today": 1, "rain.day.today": 1,
        "rain.morning.tomorrow": 1, "rain.afternoon.tomorrow": 1, "rain.evening.tomorrow": 1,
        "rain.allDay.tomorrow": 1, "rain.day.tomorrow": 1,
        "rain.heavy.later": 1, "rain.maybe.later": 1, "rain.day.later": 2,
        "firstSnow.today": 1, "firstSnow.later": 1,
        "snow.today": 2, "snow.tomorrow": 2, "snow.later": 1,
        "colder.today": 1, "colder.tomorrow": 1, "colder.later": 1,
        "warmer.today": 1, "warmer.tomorrow": 1, "warmer.later": 1,
        "bitterCold.today": 1, "bitterCold.tomorrow": 1, "bitterCold.later": 1,
        "cold.today": 2, "cold.tomorrow": 2, "cold.later": 1,
        "heatWave.today": 1, "heatWave.later": 1,
        "hot.today": 1, "hot.tomorrow": 2, "hot.later": 1,
        "warmNight.today": 1,
    ]

    /// Short lines (one each): moment key + when.
    public static let short: Set<String> = [
        "clear.today", "clear.later", "clearNight.today", "mild.today", "mild.later",
        "cloudy.today", "cloudy.later", "cloudyNight.today",
        "rain.morning.today", "rain.afternoon.today", "rain.evening.today", "rain.night.today",
        "rain.allDay.today", "rain.heavy.today", "rain.maybe.today", "rain.over.today", "rain.day.today",
        "rain.morning.tomorrow", "rain.afternoon.tomorrow", "rain.evening.tomorrow", "rain.allDay.tomorrow",
        "rain.heavy.later", "rain.maybe.later", "rain.day.later",
        "firstSnow.today", "firstSnow.later", "snow.today", "snow.later",
        "colder.today", "colder.tomorrow", "colder.later", "warmer.today", "warmer.tomorrow", "warmer.later",
        "bitterCold.today", "bitterCold.later", "cold.today", "cold.later",
        "heatWave.today", "heatWave.later", "hot.today", "hot.later", "warmNight.today",
    ]

    /// The `<when>` segments to try, best first.
    static func whens(daysAhead: Int, hour: Int) -> [String] {
        switch daysAhead {
        case 0: hour >= 12 && hour < 18 ? ["afternoon", "today"] : ["today"]
        case 1: ["tomorrow", "later"]
        default: ["later"]
        }
    }

    /// The full line's key for the moment on that day; the variant is stable for the day.
    public static func fullKey(_ moment: WeatherMoment, daysAhead: Int, hour: Int, day: DayForecast) -> String? {
        for when in whens(daysAhead: daysAhead, hour: hour) {
            let cell = "\(moment.key).\(when)"
            if let count = full[cell] {
                return "weather.full.\(cell).\(variant(of: count, cell: cell, day: day) + 1)"
            }
        }
        return nil
    }

    /// The one-line key for the moment on that day.
    public static func shortKey(_ moment: WeatherMoment, daysAhead: Int, hour: Int) -> String? {
        let tries = whens(daysAhead: daysAhead, hour: hour).filter { $0 != "afternoon" }
        for when in tries where short.contains("\(moment.key).\(when)") {
            return "weather.short.\(moment.key).\(when)"
        }
        return nil
    }

    /// A stable pick: the same day and cell give the same variant all day, every render.
    public static func variant(of count: Int, cell: String, day: DayForecast) -> Int {
        guard count > 1 else { return 0 }
        var h = UInt64(day.stamp)
        for scalar in cell.unicodeScalars { h = h &* 31 &+ UInt64(scalar.value) }
        return Int(h % UInt64(count))
    }

    /// 3 events or more read as a busy day.
    public static let busyFrom = 3
}
