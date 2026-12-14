import Foundation
import CalCore

/// How full a day is, by the prototype's rule: events + open tasks (0 → open, 1–3 → light, 4+ → full).
public enum DayLoad: Equatable, Sendable {
    case open, light, full

    public init(busy: Int) {
        self = busy == 0 ? .open : busy < 4 ? .light : .full
    }
}

/// The Calendar's words: the day sentence ("Tuesday looks easy." / "Yesterday was light."), the
/// bar, picker, grid and rows. From the `Calendar` table in CalEngine's bundle, in the clock's
/// language, like `CalFormatter`, so previews and tests can render any language.
public struct CalendarCopy: Sendable {
    public var language: CalLanguage
    let l: Localizer

    public init(locale: Locale) {
        language = CalLanguage(locale)
        l = Localizer(locale: locale, bundle: .module, table: "Calendar")
    }

    public init(language: CalLanguage) { self.init(locale: Locale(identifier: language.rawValue)) }

    /// 은 after a final consonant, 는 after a vowel (what `은(는)` in a Korean template resolves to).
    public static func topicParticle(after word: String) -> String {
        CalFormatter.particle(after: word, batchim: "은", vowel: "는")
    }

    /// First line: the day's name and how it looks. Templates `day.<load>.<future|past>`, with a
    /// `.weekday` variant when `name` is a weekday rather than today / tomorrow / yesterday
    /// (Romance languages need an article or another construction there).
    public func dayLine(name: String, isPast: Bool, load: DayLoad, isWeekday: Bool = false) -> String {
        let loadKey = switch load {
        case .open: "open"
        case .light: "light"
        case .full: "full"
        }
        let key = "day.\(loadKey).\(isPast ? "past" : "future")" + (isWeekday ? ".weekday" : "")
        return l.template(key, ["name": name]).capitalizingFirst(l.locale)
    }

    /// Second line when nothing is planned (muted).
    public func emptyLine(isPast: Bool) -> String {
        l(isPast ? "Nothing was planned." : "Tap + to plan something.")
    }

    /// The event count as it reads before the tasks part: "2 events" (then a muted "and") · "일정 2개,"
    /// (a comma, as in the Today headline: narrower than 와/과, so the counts fit on one line).
    public func eventsPart(_ count: String, followedByTasks: Bool) -> String {
        l(followedByTasks ? "events.beforeTasks" : "events.alone", count)
    }

    /// The tasks part, ending the sentence: "1 task." · "할 일 1개.".
    public func tasksPart(_ count: String) -> String { l("tasks.end", count) }

    /// An all-day event's time line ("종일", as on Today and in the Editor).
    public var allDay: String { l("All day") }

    /// The muted connector between events and tasks; nil when the language glues it to the count.
    public var andWord: String? {
        let word = l("and")
        return word.isEmpty ? nil : word
    }

    // MARK: Bar, picker, grid and rows (every Calendar string lives here, so the screen follows
    // `clock.locale` alone, like `CalFormatter`; the string catalog only keeps the tab title)

    public var today: String { l("Today") }
    public var navigation: String { l("Calendar navigation") }
    public var monthPickerHint: String { l("Opens the month picker") }
    public var expanded: String { l("Expanded") }
    public var collapsed: String { l("Collapsed") }
    public var previousYear: String { l("Previous year") }
    public var nextYear: String { l("Next year") }
    public var daysWithPlans: String { l("Days with plans") }
    public var nothingPlanned: String { l("Nothing planned") }
    public var readOnly: String { l("Read only") }
    public var openEventHint: String { l("Opens the event") }
    public var openTaskHint: String { l("Opens the task") }
    /// Read-only events open the same sheet without editing.
    public var viewHint: String { l("Shows the details") }

    public func markDone(_ title: String, isDone: Bool) -> String {
        l(isDone ? "Mark not done: %@" : "Mark done: %@", title)
    }
}
