import CalCore
import FeatureToday // re-exports CalEngine (FixedForecastSource, MockDay)
import Foundation

/// App Store screenshot support (tools/appstore-shots). Inert unless `-screenshotNow` is passed
/// (Debug builds only, see LaunchOptions).
///
/// `-screenshotNow 2027-03-12T09:41` pins the app's clock to that local wall time, so the
/// sample data, the "now" line and every relative label match the 9:41 status bar.
/// `-screenshotNow 09:41` pins today at that time.
enum ScreenshotMode {
    static let now: Date? = {
        guard let raw = LaunchOptions.screenshotNow else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        for format in ["yyyy-MM-dd'T'HH:mm", "HH:mm"] {
            f.dateFormat = format
            guard let parsed = f.date(from: raw) else { continue }
            if format == "HH:mm" {
                let cal = Calendar.current
                let hm = cal.dateComponents([.hour, .minute], from: parsed)
                return cal.date(bySettingHour: hm.hour ?? 9, minute: hm.minute ?? 41, second: 0, of: Date())
            }
            return parsed
        }
        return nil
    }()

    /// The `-useSampleData` store: the prototype's sample data around the clock's today, minus
    /// "Do not disturb", which no user can set in v1 (App Store 2.3.3: show only what the app does),
    /// and minus the `-emptyDays` days' events.
    static func sampleStore(clock: Clock, emptyDays: Set<Int> = LaunchOptions.emptyDays) -> InMemoryStore {
        let seed = InMemoryStore(clock: clock, localizedSample: true)
        let cleared = Set(emptyDays.map { clock.day(clock.today, plus: $0) })
        let events = seed.events.filter { !cleared.contains(clock.calendar.startOfDay(for: $0.start)) }.map { event in
            var event = event
            event.doNotDisturb = false
            return event
        }
        return InMemoryStore(categories: seed.categories, events: events, tasks: seed.tasks,
                             calendar: seed.calendar, now: clock.now)
    }

    /// The `-useSampleData` forecast: `-mockWeather` days from today, `none` for no forecast, else the
    /// sample week (today sunny, tomorrow cold, then rain, cloudy, snow, hot, sunny).
    static func weatherSource(clock: Clock, spec: String? = LaunchOptions.mockWeather,
                              location: LocationPermission = LaunchOptions.mockLocation.flatMap(LocationPermission.init(rawValue:)) ?? .allowed) -> (any ForecastSource)? {
        guard let spec else { return FixedForecastSource.sampleWeek(from: clock.today, clock: clock, permission: location) }
        if spec == "none" { return nil }
        // Names of `MockDay`: clear, mild, cloudy, rain (afternoon), rainMorning, rainEvening, rainAllDay,
        // rainMaybe, heavyRain, snow, firstSnow, cold, bitter, hot, heatWave, colder, warmer, partlyCloudy,
        // thunderstorm, fog, windy.
        let days = spec.split(separator: ",").compactMap { MockDay(rawValue: $0.trimmingCharacters(in: .whitespaces)) }
        return FixedForecastSource.mock(days: days, from: clock.today, clock: clock, permission: location)
    }

    /// The pinned clock in screenshot mode, else the live clock. Drop-in for `Clock.live(prefs:)`.
    static func clock(prefs: Prefs) -> Clock {
        guard let now else { return .live(prefs: prefs) }
        return Clock(now: { now }, prefs: prefs)
    }
}
