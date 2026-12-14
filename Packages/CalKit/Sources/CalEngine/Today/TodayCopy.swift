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

    public init(clock: Clock) {
        format = clock.format
        language = format.language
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

    /// The headline about a day with a forecast: the day's one weather word, then its high and low.
    ///
    /// | word | today | another day |
    /// |---|---|---|
    /// | clear | 오늘은 맑아요. · It's sunny today. | 내일은 맑아요. · It'll be sunny tomorrow. |
    /// | cloudy | 흐려요 · cloudy | |
    /// | rain | 비 와요 · It'll rain today. | 모레는 비 와요. · It'll rain on Sunday. |
    /// | snow | 눈 와요 · It'll snow … | 28일은 눈 와요. |
    /// | cold / hot | 추워요 / 더워요 · It's cold / hot … | It'll be cold / hot … |
    ///
    /// Templates `headline.weather.<word>.today|later` (`{day}` = `dayPhrase`); second line, muted:
    /// "최고 4° · 최저 −3°" · "High 39° · Low 27°" (units follow the locale).
    public func weatherSentence(_ forecast: DayForecast, day: Date, today: Date) -> [Piece] {
        let n = days(from: today, to: day)
        let key = "headline.weather.\(forecast.word.rawValue).\(n == 0 ? "today" : "later")"
        let sentence = l.template(key, ["day": dayPhrase(n, day: day)])
        return pieces(sentence, events: 0, openTasks: 0) + [.lineBreak, .words(temperatures(forecast), muted: true)]
    }

    /// "최고 4° · 최저 −3°" · "High 39° · Low 27°" (°F where the locale uses it).
    public func temperatures(_ forecast: DayForecast) -> String {
        l.template("headline.temperatures", ["high": degrees(forecast.highC), "low": degrees(forecast.lowC)])
    }

    func degrees(_ celsius: Double) -> String {
        let style = Measurement<UnitTemperature>.FormatStyle(
            width: .narrow, locale: format.locale, usage: .weather,
            numberFormatStyle: .number.precision(.fractionLength(0)))
        // The unit follows the locale (and the user's °C/°F setting); the headline shows only "°".
        return Measurement(value: celsius, unit: UnitTemperature.celsius).formatted(style)
            .replacingOccurrences(of: "°C", with: "°").replacingOccurrences(of: "°F", with: "°")
    }

    /// The headline without a forecast (no permission, offline, past days, beyond the forecast):
    /// one short line about the day's events and open tasks.
    ///
    /// | events | open tasks | Korean | English |
    /// |---|---|---|---|
    /// | n | m | 오늘은 ▬ 일정 n개, ○ 할 일 m개 있어요. | ▬ n events and ○ m tasks today. |
    /// | n | 0 | 오늘은 ▬ 일정 n개 있어요. | ▬ n events today. |
    /// | 0 | m | 오늘은 ○ 할 일 m개 있어요. | ○ m tasks today. |
    /// | 0 | 0 | 오늘은 일정이 없어요. | Nothing planned today. |
    ///
    /// Templates `headline.schedule.<both|events|tasks|none>[.past]`; past days may change the verb
    /// (있었어요 / 없었어요), English keeps one form ("… yesterday.").
    public func scheduleLine(day: Date, today: Date, events: Int, openTasks: Int) -> [Piece] {
        let n = days(from: today, to: day)
        let shape = switch (events > 0, openTasks > 0) {
        case (true, true): "both"
        case (true, false): "events"
        case (false, true): "tasks"
        case (false, false): "none"
        }
        let sentence = l.template("headline.schedule.\(shape)" + (n < 0 ? ".past" : ""), ["day": dayPhrase(n, day: day)])
        return pieces(sentence, events: events, openTasks: openTasks)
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
    public var showInCalendarHint: String { l("Shows the day in Calendar") }
    /// Week strip, a day that isn't selected: tapping shows its weather (or schedule) in the headline.
    public var selectDayHint: String { l("Shows the day’s weather above") }
    public var doneValue: String { l("Done") }
    public var inProgress: String { l("In progress") }
    public var expanded: String { l("Expanded") }
    public var collapsed: String { l("Collapsed") }
    public func eventCount(_ n: Int) -> String { format.count(n, .event) }
    public func taskCount(_ n: Int) -> String { format.count(n, .task) }
}
