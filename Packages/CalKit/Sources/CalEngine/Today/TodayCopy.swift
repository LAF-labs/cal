import Foundation
import CalCore

/// Today's words, from the `Today` table in CalEngine's bundle. The language follows the clock's
/// locale (like `CalFormatter`), so previews and tests can render any language without changing
/// the device. Headline sentences are per-language templates (`SentenceTemplate`): each language
/// orders the day, the bead groups and the verb its own way.
public struct TodayCopy {
    public let language: CalLanguage
    public let format: CalFormatter
    let l: Localizer
    /// °F (Settings › Display › Temperature, else the region's unit).
    let usesFahrenheit: Bool

    public init(clock: Clock) {
        format = clock.format
        language = format.language
        usesFahrenheit = clock.fahrenheit
        l = Localizer(locale: clock.locale, bundle: .module, table: "Today")
    }

    // MARK: Headline

    /// One word group of the sentence headline.
    public enum Piece: Equatable {
        case words(String, muted: Bool)
        case eventBeads
        case taskRings
        /// The animated count ("3 events"); `id` is "events" or "tasks"; `suffix` is glued on (Korean comma).
        case count(String, value: Int, id: String, suffix: String = "")
        case lineBreak
    }

    /// The weather line for a day with no events: the phrase bank's fuller line (a variant that
    /// stays the same all day), then the high and low, muted, on a line of their own.
    /// "*오후에 비 소식이 있어요.* 우산 챙기세요. / 최고 7° · 최저 3°" (docs/weather-copy.md).
    public func weatherFull(_ context: WeatherContext, day: Date, today: Date, hour: Int) -> [Piece] {
        let n = days(from: today, to: day)
        let moment = WeatherMoment.resolve(context, daysAhead: n, hour: hour, fahrenheit: usesFahrenheit)
        let key = WeatherCopy.fullKey(moment, daysAhead: n, hour: hour, day: context.forecast) ?? "weather.full.cloudy.later.1"
        return weatherPieces(key, moment: moment, n: n, day: day)
            + [.lineBreak, .words(temperatures(context.forecast), muted: true)]
    }

    /// The weather as one short line (a day with events; the events line follows):
    /// "오후에 비 소식이 있어요." · "Rain this afternoon."
    public func weatherShort(_ context: WeatherContext, day: Date, today: Date, hour: Int) -> [Piece] {
        let n = days(from: today, to: day)
        let moment = WeatherMoment.resolve(context, daysAhead: n, hour: hour, fahrenheit: usesFahrenheit)
        let key = WeatherCopy.shortKey(moment, daysAhead: n, hour: hour) ?? "weather.short.cloudy.later"
        return weatherPieces(key, moment: moment, n: n, day: day)
    }

    func weatherPieces(_ key: String, moment: WeatherMoment, n: Int, day: Date) -> [Piece] {
        var values = ["day": dayPhrase(n, day: day)]
        if let degrees = moment.degrees { values["n"] = "\(degrees)" }
        return pieces(sentenceStart(l.template(key, values)), events: 0, openTasks: 0)
    }

    /// A template that opens with `{day}` ("morgen sonnig." · "le 28 déc., pluie probable.") gets
    /// its first letter capitalised, past a leading `*`. No-op in scripts without case.
    func sentenceStart(_ sentence: String) -> String {
        guard sentence.hasPrefix("*") else { return sentence.capitalizingFirst(l.locale) }
        return "*" + String(sentence.dropFirst()).capitalizingFirst(l.locale)
    }

    /// Under the weather on a day with events: the count, and a busy-day voice from 3 on.
    ///
    /// | events | 한국어 | English |
    /// |---|---|---|
    /// | 1–2 | ▬ 일정 2개 있어요. | ▬ 2 events on the calendar. |
    /// | 3+, today | ▬ 일정 4개, 바쁜 하루예요. | ▬ 4 events — a full day. |
    /// | 3+, later | ▬ 일정 4개, 바쁜 하루가 되겠어요. | ▬ 4 events — a full day ahead. |
    public func eventsLine(events: Int, day: Date, today: Date) -> [Piece] {
        let key = events >= WeatherCopy.busyFrom
            ? (days(from: today, to: day) == 0 ? "headline.events.busy.today" : "headline.events.busy.later")
            : "headline.events.few"
        return pieces(l.template(key), events: events, openTasks: 0)
    }

    /// The user's unit is Fahrenheit (big-change degrees follow it).

    /// "최고 4° · 최저 −3°" · "High 39° · Low 27°" (°F where the locale uses it).
    public func temperatures(_ forecast: DayForecast) -> String {
        l.template("headline.temperatures", ["high": degrees(forecast.highC), "low": degrees(forecast.lowC)])
    }

    func degrees(_ celsius: Double) -> String {
        let style = Measurement<UnitTemperature>.FormatStyle(
            width: .narrow, locale: format.locale, usage: .asProvided,
            numberFormatStyle: .number.precision(.fractionLength(0)))
        // The unit is Settings › Display › Temperature (else the region's); the headline shows only "°".
        let value = Measurement(value: celsius, unit: UnitTemperature.celsius)
            .converted(to: usesFahrenheit ? .fahrenheit : .celsius)
        return value.formatted(style)
            .replacingOccurrences(of: "°C", with: "°").replacingOccurrences(of: "°F", with: "°")
    }

    /// The headline without a forecast (no permission, offline, past days, beyond the forecast):
    /// one line about the day's events (tasks aren't counted: owner, thread e24acad9).
    ///
    /// | events | Korean | English |
    /// |---|---|---|
    /// | 0, today | 오늘은 비어 있어요. 여유롭게 보내세요. | Nothing on the calendar today — enjoy the breathing room. |
    /// | 0, later | 내일은 아직 비어 있어요. | Nothing planned tomorrow. |
    /// | 1–2 | 오늘은 ▬ 일정 2개 있어요. | ▬ 2 events today. |
    /// | 3+ | 오늘은 ▬ 일정 4개, 바쁜 하루예요. | ▬ 4 events today — a full day. |
    /// | past | 어제는 ▬ 일정 2개 있었어요. · 어제는 일정이 없었어요. | ▬ 2 events yesterday. |
    public func scheduleLine(day: Date, today: Date, events: Int) -> [Piece] {
        let n = days(from: today, to: day)
        let key: String = switch (events, n) {
        case (0, ..<0): "headline.schedule.none.past"
        case (0, 0): "headline.schedule.none.today"
        case (0, _): "headline.schedule.none.later"
        case (_, ..<0): "headline.schedule.events.past"
        case (WeatherCopy.busyFrom..., 0): "headline.schedule.busy.today"
        case (WeatherCopy.busyFrom..., _): "headline.schedule.busy.later"
        default: "headline.schedule.events"
        }
        return pieces(sentenceStart(l.template(key, ["day": dayPhrase(n, day: day)])), events: events, openTasks: 0)
    }

    /// A filled template as pieces: muted words, strong words (`*…*`) and the bead groups.
    func pieces(_ sentence: String, events: Int, openTasks: Int) -> [Piece] {
        SentenceTemplate.parse(sentence).flatMap { segment -> [Piece] in
            switch segment {
            case .text(let text, let strong):
                return [.words(text, muted: !strong)]
            case .slot("events", let suffix):
                return [.eventBeads, .count(format.count(events, .event), value: events, id: "events", suffix: suffix)]
            case .slot("tasks", let suffix):
                return [.taskRings, .count(format.count(openTasks, .task), value: openTasks, id: "tasks", suffix: suffix)]
            case .slot(let name, let suffix):
                return [.words("{\(name)}" + suffix, muted: true)]
            }
        }
    }

    /// The day as the headline names it, `n` days from today: today, tomorrow, the day after
    /// (Korean 모레; English "on Sunday"), yesterday, a weekday or day of the month within a week,
    /// else a date. Templates `headline.day.*` with `{weekday}`, `{date}` ("Jan 28"), `{d}` and
    /// `{m}` (day and month numbers).
    func dayPhrase(_ n: Int, day: Date) -> String {
        let key = switch n {
        case 0: "today"
        case 1: "tomorrow"
        case 2: "in2"
        case -1: "yesterday"
        case -6...6: "week"
        default: "far"
        }
        let c = format.calendar.dateComponents([.month, .day], from: day)
        return l.template("headline.day.\(key)", [
            "weekday": format.weekdayName(day), "date": format.dayMonth(day),
            "d": "\(c.day ?? 0)", "m": "\(c.month ?? 0)",
        ])
    }

    func days(from today: Date, to day: Date) -> Int {
        let cal = format.calendar
        return cal.dateComponents([.day], from: cal.startOfDay(for: today), to: cal.startOfDay(for: day)).day ?? 0
    }

    /// Weather credit row under the page: the legal link's label.
    public var weatherLegal: String { l("Weather data sources") }
    /// The one-time location button under the headline, and its note.
    public var seeWeatherHere: String { l("See weather here") }
    public var seeWeatherNote: String { l("Uses only your approximate location, never saved.") }
    /// VoiceOver label of the weather mark.
    public func weatherMark(_ serviceName: String) -> String { l("Weather by %@", serviceName) }

    public static func plainText(_ pieces: [Piece]) -> String {
        SentenceTemplate.join(pieces.compactMap { piece -> String? in
            switch piece {
            case .words(let t, _): t
            case .count(let t, _, _, let suffix): t + suffix
            default: nil
            }
        })
    }

    // MARK: Schedule

    public func minutesLeft(_ minutes: Int) -> String {
        if minutes < 60 { return l("%lld min left", minutes) }
        return l("%@ left", format.durationWords(TimeInterval(minutes * 60)))
    }

    public var noTimedEvents: String { l("No timed events today.") }
    public var nothingScheduled: String { l("Nothing scheduled. The day is yours.") }
    public var allDay: String { l("All day") }

    // MARK: Tasks

    public var fromEarlier: String { l("From earlier") }
    public var moveAllToToday: String { l("Move all to today") }
    public var todaySection: String { l("Today") }
    public func showMore(_ n: Int) -> String { l("Show %lld more", n) }
    public var showLess: String { l("Show less") }
    public func movedToToday(_ n: Int) -> String { l("toast.movedToToday", n) }
    public var undo: String { l("Undo") }
    /// Toast after ticking an overdue task; `Toast.subjectToken` is the title (as on Tasks).
    public var doneToast: String { l("Done “%@”") }

    // MARK: Accessibility

    public func markDone(_ title: String, isDone: Bool) -> String {
        l(isDone ? "Mark not done: %@" : "Mark done: %@", title)
    }

    public var settings: String { l("Settings") }
    public var openEventHint: String { l("Opens the event") }
    public var openTaskHint: String { l("Opens the task") }
    /// Events from a calendar the app can't write to (EventKit subscriptions, holidays).
    public var readOnly: String { l("Read only") }
    public var viewHint: String { l("Shows the details") }
    public var thisWeek: String { l("This week") }
    /// VoiceOver actions on a week-strip day: page the strip a week on or back.
    public var nextWeek: String { l("Next week") }
    public var previousWeek: String { l("Previous week") }
    /// Week strip, a day that isn't selected: tapping shows its weather (or schedule) in the headline.
    public var selectDayHint: String { l("Shows the day’s weather above") }
    public var doneValue: String { l("Done") }
    public var inProgress: String { l("In progress") }
    public var expanded: String { l("Expanded") }
    public var collapsed: String { l("Collapsed") }
    public func eventCount(_ n: Int) -> String { format.count(n, .event) }
    public func taskCount(_ n: Int) -> String { format.count(n, .task) }
}
