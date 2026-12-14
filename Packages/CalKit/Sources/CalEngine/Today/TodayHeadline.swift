import Foundation
import CalCore

/// The Today headline for the selected day, as values (owner, 2026-12-14: short, the day's weather,
/// no name).
///
/// With a forecast: "☁ 오늘은 흐려요. / 최고 4° · 최저 −3°" · "☁ It's cloudy today. / High 39° · Low 27°".
/// Without one (no permission, offline, past days, beyond the forecast): one short schedule line,
/// "오늘은 ▬ 일정 3개, ○ 할 일 2개 있어요." · "▬ 3 events and ○ 2 tasks today.". Event beads are all
/// of the day's events, all-day ones included, as Calendar counts them (QA TC-4); rings are its open
/// tasks. `groups` keeps a bead group with its count so they wrap as one unit. A view draws
/// `.eventBeads` from `events` and `.taskRings` from `openTasks`, at most `maxMarks` each.
public struct TodayHeadline: Equatable {
    public enum Icon: Equatable, Sendable {
        case sun, moon
        case weather(WeatherWord)
    }

    /// A bead group and its count wrap as one unit ("●▬▬ 3 events"), never apart.
    public enum Group: Equatable {
        case single(TodayCopy.Piece)
        case pair(TodayCopy.Piece, TodayCopy.Piece)
    }

    public var day: Date
    /// Nil on a schedule line for a day other than today.
    public var icon: Icon?
    /// The forecast the sentence is about; nil on the schedule line.
    public var forecast: DayForecast?
    public var events: [CalEvent]
    public var openTasks: [CalTask]
    public var pieces: [TodayCopy.Piece]
    public var groups: [Group]
    /// VoiceOver: the sentence as one header.
    public var spoken: String

    /// The weather mark and legal link show whenever the headline shows weather.
    public var showsWeatherCredit: Bool { forecast != nil }

    /// At most this many beads or rings per group (as in the Calendar sentence); the count says
    /// the rest, so a busy day's group never runs wider than a 375 pt line.
    public static let maxMarks = 6

    /// The events the sentence counts: every event of the day, all-day and day-spanning ones
    /// included, so it never says "No events" above an all-day chip (Calendar counts them too).
    public static func counted(_ dayEvents: [CalEvent]) -> [CalEvent] { dayEvents }

    public init(day: Date, now: Date, forecast: DayForecast?, dayEvents: [CalEvent], dayTasks: [CalTask],
                clock: Clock, copy: TodayCopy) {
        let today = clock.startOfDay(now)
        let day = clock.startOfDay(day)
        self.day = day
        events = Self.counted(dayEvents)
        openTasks = dayTasks.filter { !$0.isDone }
        let forecast = day >= today ? forecast : nil
        self.forecast = forecast
        if let forecast {
            icon = .weather(forecast.word)
            pieces = copy.weatherSentence(forecast, day: day, today: today)
        } else {
            if day == today {
                icon = switch Greeting(minutes: clock.minutesIntoDay(now)) {
                case .stillUp, .evening: .moon
                case .morning, .afternoon: .sun
                }
            } else {
                icon = nil
            }
            pieces = copy.scheduleLine(day: day, today: today, events: events.count, openTasks: openTasks.count)
        }
        groups = Self.grouped(pieces)
        spoken = TodayCopy.plainText(pieces)
    }

    /// The count piece with this id ("events" / "tasks").
    public func countPiece(_ id: String) -> TodayCopy.Piece? {
        pieces.first { piece in
            if case .count(_, _, let pid, _) = piece { return pid == id }
            return false
        }
    }

    public static func grouped(_ pieces: [TodayCopy.Piece]) -> [Group] {
        var out: [Group] = []
        var i = 0
        while i < pieces.count {
            let piece = pieces[i]
            if piece == .eventBeads || piece == .taskRings, i + 1 < pieces.count, case .count = pieces[i + 1] {
                out.append(.pair(piece, pieces[i + 1]))
                i += 2
            } else {
                out.append(.single(piece))
                i += 1
            }
        }
        return out
    }
}
