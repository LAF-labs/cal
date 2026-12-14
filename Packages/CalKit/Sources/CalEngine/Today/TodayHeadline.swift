import Foundation
import CalCore

/// The Today headline for the selected day, as values: the weather and the number of events
/// (owner, 2026-12-14, thread e24acad9; no name, no tasks).
///
/// | the day | with a forecast | without one |
/// |---|---|---|
/// | no events | the fuller weather line, then the high and low | "오늘은 비어 있어요. 여유롭게 보내세요." |
/// | 1–2 events | one short weather line / "▬ 일정 2개 있어요." | "오늘은 ▬ 일정 2개 있어요." |
/// | 3+ events | one short weather line / "▬ 일정 4개, 바쁜 하루예요." | "오늘은 ▬ 일정 4개, 바쁜 하루예요." |
///
/// Lines come from `TodayCopy` (phrase bank in docs/weather-copy.md). Event beads are all of the
/// day's events, all-day ones included, as Calendar counts them (QA TC-4). `groups` keeps a bead
/// group with its count so they wrap as one unit. A view draws `.eventBeads` from `events`, at most
/// `maxMarks`.
public struct TodayHeadline: Equatable {
    public enum Icon: Equatable, Sendable {
        case sun, moon
        case weather(WeatherIcon)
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

    public init(day: Date, now: Date, weather: WeatherContext?, dayEvents: [CalEvent], dayTasks: [CalTask],
                clock: Clock, copy: TodayCopy) {
        let today = clock.startOfDay(now)
        let day = clock.startOfDay(day)
        self.day = day
        events = Self.counted(dayEvents)
        openTasks = dayTasks.filter { !$0.isDone }
        let weather = day >= today ? weather : nil
        forecast = weather?.forecast
        let hour = clock.minutesIntoDay(now) / 60
        if let weather {
            icon = .weather(weather.forecast.icon(night: day == today && (hour >= 18 || hour < 5)))
            pieces = events.isEmpty
                ? copy.weatherFull(weather, day: day, today: today, hour: hour)
                : copy.weatherShort(weather, day: day, today: today, hour: hour) + [.lineBreak]
                    + copy.eventsLine(events: events.count, day: day, today: today)
        } else {
            if day == today {
                icon = switch Greeting(minutes: clock.minutesIntoDay(now)) {
                case .stillUp, .evening: .moon
                case .morning, .afternoon: .sun
                }
            } else {
                icon = nil
            }
            pieces = copy.scheduleLine(day: day, today: today, events: events.count)
        }
        groups = Self.grouped(pieces)
        spoken = TodayCopy.plainText(pieces)
    }

    /// With just a forecast (no history: no big-change or first-snow lines).
    public init(day: Date, now: Date, forecast: DayForecast?, dayEvents: [CalEvent], dayTasks: [CalTask],
                clock: Clock, copy: TodayCopy) {
        self.init(day: day, now: now, weather: forecast.map { WeatherContext(forecast: $0) },
                  dayEvents: dayEvents, dayTasks: dayTasks, clock: clock, copy: copy)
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
