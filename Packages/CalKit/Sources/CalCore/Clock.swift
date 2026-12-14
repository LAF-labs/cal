import Foundation
import Observation
import SwiftUI

// MARK: - Prefs

/// User preferences. Persisted by CalData (via `PrefsStore.onChange`), read everywhere.
public struct Prefs: Codable, Hashable, Sendable {
    /// First name used in greetings. Empty = no name.
    public var name: String
    /// First weekday, `Calendar` numbering (1 = Sunday … 7 = Saturday). Nil = follow the locale.
    public var weekStart: Int?
    /// 24-hour clock override. Nil = follow the locale.
    public var hour24: Bool?
    /// Length of a new event, in seconds.
    public var defaultLength: TimeInterval
    /// Default alert for new events, seconds before start. Nil = no alert.
    public var defaultAlert: TimeInterval?
    public var haptics: Bool
    /// Settings › Notifications: alerts and the 7:30 morning summary (always part of it, no switch of
    /// its own). Off = Cal schedules nothing. Turning it on asks iOS for permission. Per device (the
    /// permission is), not synced.
    public var notifications: Bool
    /// System / Light / Dark. Per device (like haptics): saved locally, not synced to iCloud.
    public var appearance: Appearance
    /// Settings › Display › Temperature: the region's unit, or always °C / °F. Per device.
    public var temperatureUnit: TemperatureUnit
    /// Settings › Weather › Show weather: the Today headline's forecast. Off = no location, no
    /// fetch, the schedule line only. Per device.
    public var showWeather: Bool

    public init(
        name: String = "",
        weekStart: Int? = nil,
        hour24: Bool? = nil,
        defaultLength: TimeInterval = 3600,
        defaultAlert: TimeInterval? = 900,
        haptics: Bool = true,
        notifications: Bool = true,
        appearance: Appearance = .system,
        temperatureUnit: TemperatureUnit = .system,
        showWeather: Bool = true
    ) {
        self.name = name
        self.weekStart = weekStart
        self.hour24 = hour24
        self.defaultLength = defaultLength
        self.defaultAlert = defaultAlert
        self.haptics = haptics
        self.notifications = notifications
        self.appearance = appearance
        self.temperatureUnit = temperatureUnit
        self.showWeather = showWeather
    }

    /// Missing keys take their defaults, so prefs saved by older builds (before `appearance`) still load.
    /// Keys no longer in the struct (`morningSummary`: the summary is always on now) are ignored.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Prefs()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? d.name
        weekStart = try c.decodeIfPresent(Int.self, forKey: .weekStart)
        hour24 = try c.decodeIfPresent(Bool.self, forKey: .hour24)
        defaultLength = try c.decodeIfPresent(TimeInterval.self, forKey: .defaultLength) ?? d.defaultLength
        // Optionals are encoded only when set, so a missing key means nil (as the synthesized decoder did).
        defaultAlert = try c.decodeIfPresent(TimeInterval.self, forKey: .defaultAlert)
        haptics = try c.decodeIfPresent(Bool.self, forKey: .haptics) ?? d.haptics
        notifications = try c.decodeIfPresent(Bool.self, forKey: .notifications) ?? d.notifications
        appearance = (try? c.decodeIfPresent(Appearance.self, forKey: .appearance)) ?? d.appearance
        temperatureUnit = (try? c.decodeIfPresent(TemperatureUnit.self, forKey: .temperatureUnit)) ?? d.temperatureUnit
        showWeather = try c.decodeIfPresent(Bool.self, forKey: .showWeather) ?? d.showWeather
    }

    /// The prototype's prefs: Noor, Monday start, 24-hour, 1 h events, 15 min alert.
    public static let preview = Prefs(name: "Noor", weekStart: 2, hour24: true)

    /// First word of `name`, trimmed; nil when empty.
    public var firstName: String? {
        let first = name.split(whereSeparator: \.isWhitespace).first.map(String.init)
        return first?.isEmpty == false ? first : nil
    }
}

/// The app's colour scheme choice. `.system` follows the device setting.
/// Settings › Display › Temperature.
public enum TemperatureUnit: String, Codable, CaseIterable, Hashable, Sendable {
    /// The region's unit (Settings › General › Language & Region › Temperature): °C in Korea, °F in the US.
    case system, celsius, fahrenheit

    public func usesFahrenheit(locale: Locale) -> Bool {
        switch self {
        case .system: UnitTemperature(forLocale: locale) == .fahrenheit
        case .celsius: false
        case .fahrenheit: true
        }
    }
}

public enum Appearance: String, Codable, CaseIterable, Hashable, Sendable {
    case system, light, dark

    /// For `.preferredColorScheme(_:)`: nil follows the system.
    public var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Observable holder for `Prefs`, shared through `\.prefsStore`.
/// CalData sets `onChange` to persist; Settings writes `prefs`.
@MainActor
@Observable
public final class PrefsStore {
    public var prefs: Prefs {
        didSet { if prefs != oldValue { onChange?(prefs) } }
    }

    @ObservationIgnored public var onChange: (@MainActor (Prefs) -> Void)?

    public nonisolated init(_ prefs: Prefs = Prefs()) {
        self._prefs = prefs // backing storage: the macro's init accessor is main-actor
    }
}

// MARK: - Clock

/// Injectable "now" plus the calendar/locale every date computation should use.
/// Build it from `Prefs` so week start and 12/24 h follow the user's choice.
public struct Clock: Sendable {
    public var now: @Sendable () -> Date
    public var calendar: Calendar
    public var locale: Locale
    /// Resolved 24-hour setting (pref override, else the locale's default).
    public var hour24: Bool
    /// Resolved temperature unit (Settings › Display › Temperature, else the region's).
    public var fahrenheit: Bool

    public init(
        now: @escaping @Sendable () -> Date = { Date() },
        prefs: Prefs = Prefs(),
        locale: Locale = .autoupdatingCurrent,
        timeZone: TimeZone = .autoupdatingCurrent
    ) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = timeZone
        if let start = prefs.weekStart, (1...7).contains(start) {
            calendar.firstWeekday = start
        } else {
            calendar.firstWeekday = locale.calendar.firstWeekday
        }
        self.now = now
        self.calendar = calendar
        self.locale = locale
        self.hour24 = prefs.hour24 ?? Self.localeUses24Hour(locale)
        self.fahrenheit = prefs.temperatureUnit.usesFahrenheit(locale: locale)
    }

    /// Real time, system locale.
    public static func live(prefs: Prefs = Prefs()) -> Clock { Clock(prefs: prefs) }

    /// Fri 23 Jan 2026, 09:28 in a fixed time zone, prototype prefs (Monday start, 24 h), English.
    public static let preview = Clock.fixed(at: SampleData.previewNow, prefs: .preview)

    /// Korean twin of `preview`.
    public static let previewKorean = Clock.fixed(at: SampleData.previewNow, prefs: .preview, locale: Locale(identifier: "ko_KR"))

    public static func fixed(
        at date: Date,
        prefs: Prefs = .preview,
        locale: Locale = Locale(identifier: "en_US"),
        timeZone: TimeZone = SampleData.timeZone
    ) -> Clock {
        Clock(now: { date }, prefs: prefs, locale: locale, timeZone: timeZone)
    }

    public static func localeUses24Hour(_ locale: Locale) -> Bool {
        let pattern = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? "H"
        return !pattern.contains("a")
    }

    // MARK: Date math (all in `calendar`)

    public var today: Date { calendar.startOfDay(for: now()) }

    public func startOfDay(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    public func day(_ date: Date, plus days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: date))!
    }

    /// Whole days from `a` to `b` (start-of-day based, DST safe). Positive when b is later.
    public func daysBetween(_ a: Date, _ b: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: a), to: calendar.startOfDay(for: b)).day ?? 0
    }

    public func isSameDay(_ a: Date, _ b: Date) -> Bool { calendar.isDate(a, inSameDayAs: b) }

    /// The 24 h interval of a day.
    public func dayInterval(_ day: Date) -> DateInterval {
        let start = calendar.startOfDay(for: day)
        return DateInterval(start: start, end: self.day(start, plus: 1))
    }

    /// First day of the week containing `date`, respecting `calendar.firstWeekday`.
    public func startOfWeek(_ date: Date) -> Date {
        let day = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: day)
        let back = (weekday - calendar.firstWeekday + 7) % 7
        return self.day(day, plus: -back)
    }

    /// The seven days of the week containing `date`.
    public func week(containing date: Date) -> [Date] {
        let start = startOfWeek(date)
        return (0..<7).map { day(start, plus: $0) }
    }

    public func startOfMonth(_ date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date))!
    }

    public func month(_ date: Date, plus months: Int) -> Date {
        calendar.date(byAdding: .month, value: months, to: startOfMonth(date))!
    }

    public func monthInterval(_ date: Date) -> DateInterval {
        let start = startOfMonth(date)
        return DateInterval(start: start, end: month(start, plus: 1))
    }

    /// Days of the month grid: leading days of the previous month, the month, trailing days,
    /// padded to whole weeks. `isInMonth` is false for the padding days.
    public func monthGrid(_ date: Date) -> [(day: Date, isInMonth: Bool)] {
        let first = startOfMonth(date)
        let count = calendar.range(of: .day, in: .month, for: first)!.count
        let lead = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let total = Int((Double(lead + count) / 7).rounded(.up)) * 7
        return (0..<total).map { i in
            let d = day(first, plus: i - lead)
            return (d, i >= lead && i < lead + count)
        }
    }

    /// Weekday symbols in display order, starting at `calendar.firstWeekday`.
    public func orderedWeekdaySymbols(_ style: WeekdaySymbolStyle = .veryShort) -> [String] {
        var cal = calendar
        cal.locale = locale
        let symbols: [String] = switch style {
        case .veryShort: cal.veryShortStandaloneWeekdaySymbols
        case .short: cal.shortStandaloneWeekdaySymbols
        case .full: cal.standaloneWeekdaySymbols
        }
        return (0..<7).map { symbols[(calendar.firstWeekday - 1 + $0) % 7] }
    }

    public enum WeekdaySymbolStyle: Sendable { case veryShort, short, full }

    /// Minutes since midnight of `date`.
    public func minutesIntoDay(_ date: Date) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// `day` at hour:minute. Minutes ≥ 1440 roll into the next day.
    public func date(on day: Date, minutes: Int) -> Date {
        let start = calendar.startOfDay(for: day)
        let extraDays = Int((Double(minutes) / 1440).rounded(.down))
        let m = minutes - extraDays * 1440
        let base = extraDays == 0 ? start : self.day(start, plus: extraDays)
        return calendar.wallClock(hour: m / 60, minute: m % 60, on: base)
    }

    /// Next half-hour slot after now (the default start of a new event today).
    public func nextHalfHour() -> Date {
        let minutes = minutesIntoDay(now())
        return date(on: today, minutes: Int((Double(minutes + 1) / 30).rounded(.up)) * 30)
    }

    /// A formatter bound to this clock's calendar, locale and 12/24 h choice.
    public var format: CalFormatter { CalFormatter(clock: self) }
}

// MARK: - Wall-clock times

extension Calendar {
    /// `day`'s date at hour:minute:second in this calendar's zone, with one rule for times a DST
    /// change skips or repeats, the same one series steps follow (`date(byAdding: .day, …)`) and
    /// EventKit / RFC 5545 use:
    /// - a skipped time moves forward by the length of the gap (02:30 on a spring-forward day
    ///   becomes 03:30; 00:30 on Santiago's midnight change becomes 01:30);
    /// - a repeated time is its first occurrence (01:30 on a fall-back day is before the change).
    /// (`date(bySettingHour:…)` instead clamps skipped times to the end of the gap.)
    public func wallClock(hour: Int, minute: Int, second: Int = 0, on day: Date) -> Date {
        var parts = dateComponents([.era, .year, .month, .day], from: day)
        parts.hour = hour
        parts.minute = minute
        parts.second = second
        return date(from: parts) ?? date(bySettingHour: hour, minute: minute, second: second, of: day) ?? day
    }

    /// The same calendar in another zone.
    public func inZone(_ zone: TimeZone?) -> Calendar {
        guard let zone, zone != timeZone else { return self }
        var c = self
        c.timeZone = zone
        return c
    }
}

// MARK: - Environment

extension EnvironmentValues {
    /// Time source and calendar. The app sets `Clock.live(prefs:)`; previews use `.preview`.
    @Entry public var clock: Clock = .live()
    /// Shared preferences holder.
    @Entry public var prefsStore: PrefsStore = PrefsStore.placeholder
}

extension PrefsStore {
    /// Default environment value; the app injects its own.
    public nonisolated static let placeholder = PrefsStore()
}
