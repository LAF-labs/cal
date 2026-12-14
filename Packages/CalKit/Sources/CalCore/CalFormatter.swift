import Foundation
import Synchronization

/// Nouns the sentence headlines count.
public enum CountNoun: Sendable, Hashable {
    case event, task
}

/// Time-of-day greeting used by the Today headline.
public enum Greeting: Sendable, Hashable {
    case stillUp, morning, afternoon, evening

    /// Prototype rule: before 5 or from 22 → still up; < 12 morning; < 17 afternoon; else evening.
    public init(minutes: Int) {
        let h = Double(minutes) / 60
        self = h < 5 || h >= 22 ? .stillUp : h < 12 ? .morning : h < 17 ? .afternoon : .evening
    }
}

/// Locale-aware phrases and time strings used across the app, in every language Cal ships.
/// Get one from `clock.format`; all output follows the clock's calendar, locale and 12/24 h.
/// Words come from CalCore's `Formatter` table (`Resources/Formatter.xcstrings`).
public struct CalFormatter: Sendable {
    public let calendar: Calendar
    public let locale: Locale
    public let hour24: Bool
    public let language: CalLanguage
    /// The `Formatter` table in the clock's language (also used by CalEngine's shared phrases).
    public let strings: Localizer

    public init(clock: Clock) {
        self.init(calendar: clock.calendar, locale: clock.locale, hour24: clock.hour24)
    }

    public init(calendar: Calendar, locale: Locale, hour24: Bool) {
        var calendar = calendar
        calendar.locale = locale
        self.calendar = calendar
        self.locale = locale
        self.hour24 = hour24
        self.language = CalLanguage(locale)
        self.strings = Localizer(locale: locale, bundle: .module, table: "Formatter")
    }

    // MARK: Times

    /// "9:28", "9:28 AM", "오전 9:28".
    public func time(_ date: Date) -> String {
        formatter(timePattern).string(from: date).normalizingSpaces
    }

    /// Time for minutes after midnight (wraps past 24 h).
    public func time(minutes: Int) -> String {
        let m = ((minutes % 1440) + 1440) % 1440
        var c = DateComponents()
        c.year = 2026; c.month = 1; c.day = 1; c.hour = m / 60; c.minute = m % 60
        return time(calendar.date(from: c)!)
    }

    /// "9:00 – 9:45". In 12 h, the AM/PM marker shows once when both ends share it:
    /// "9:00 – 9:45 AM", "오전 9:00 – 9:45".
    public func timeRange(_ start: Date, _ end: Date) -> String {
        var a = time(start), b = time(end)
        if !hour24 {
            let hs = calendar.component(.hour, from: start), he = calendar.component(.hour, from: end)
            let f = formatter(timePattern)
            if (hs < 12) == (he < 12) {
                let symbol = (hs < 12 ? f.amSymbol : f.pmSymbol) ?? ""
                if timePattern.trimmingCharacters(in: .whitespaces).hasPrefix("a") {
                    b = b.replacingOccurrences(of: symbol + " ", with: "")
                } else {
                    a = a.replacingOccurrences(of: " " + symbol, with: "")
                }
            }
        }
        return a + " – " + b
    }

    /// "45m", "1h", "1h 30m" · "45분", "1시간", "1시간 30분".
    public func durationShort(_ seconds: TimeInterval) -> String {
        let (h, m) = Self.hoursMinutes(seconds)
        if h == 0 { return strings("duration.short.m", m) }
        if m == 0 { return strings("duration.short.h", h) }
        return strings("duration.short.join", strings("duration.short.h", h), strings("duration.short.m", m))
    }

    /// "45 min", "1 hr", "2 hrs 30 min" · Korean as `durationShort`.
    public func durationWords(_ seconds: TimeInterval) -> String {
        let (h, m) = Self.hoursMinutes(seconds)
        if h == 0 { return strings("duration.words.m", m) }
        if m == 0 { return strings("duration.words.h", h) }
        return strings("duration.words.join", strings("duration.words.h", h), strings("duration.words.m", m))
    }

    // MARK: Days

    /// For use inside a sentence: "today", "tomorrow", "yesterday", "on Friday" (next 6 days),
    /// otherwise "on Fri, Jan 30" · "오늘", "내일", "어제", "금요일", "1월 30일 (금)".
    public func relativeDayPhrase(_ day: Date, today: Date) -> String {
        switch daysBetween(today, day) {
        case 0: strings("phrase.today")
        case 1: strings("phrase.tomorrow")
        case -1: strings("phrase.yesterday")
        case 2...6: strings("phrase.weekday", weekdayName(day))
        default: strings("phrase.date", shortDate(day, today: today))
        }
    }

    /// Capitalised day name for headlines: "Today", "Tomorrow", "Yesterday", otherwise the weekday.
    public func relativeDayName(_ day: Date, today: Date) -> String {
        switch daysBetween(today, day) {
        case 0: strings("name.today")
        case 1: strings("name.tomorrow")
        case -1: strings("name.yesterday")
        default: weekdayName(day).capitalizingFirst(locale)
        }
    }

    /// "Friday" · "금요일".
    public func weekdayName(_ day: Date) -> String {
        day.formatted(baseStyle.weekday(.wide))
    }

    /// "Fri" · "금".
    public func weekdayShort(_ day: Date) -> String {
        day.formatted(baseStyle.weekday(.abbreviated))
    }

    /// Weekday + day + month, with the year only when it differs from today's:
    /// "Fri, Jan 23" (en_US), "Fri 23 Jan" (en_GB), "1월 23일 (금)" (ko).
    public func shortDate(_ day: Date, today: Date) -> String {
        var style = baseStyle.weekday(.abbreviated).month(.abbreviated).day()
        if calendar.component(.year, from: day) != calendar.component(.year, from: today) {
            style = style.year()
        }
        return day.formatted(style)
    }

    /// "Jan 23" · "1월 23일".
    public func dayMonth(_ day: Date) -> String {
        day.formatted(baseStyle.month(.abbreviated).day())
    }

    /// "January" · "1월".
    public func monthName(_ date: Date) -> String {
        date.formatted(baseStyle.month(.wide))
    }

    /// "Jan" · "1월".
    public func monthShort(_ date: Date) -> String {
        date.formatted(baseStyle.month(.abbreviated))
    }

    /// "2026" · "2026년".
    public func year(_ date: Date) -> String {
        date.formatted(baseStyle.year())
    }

    /// Label for an overdue task: "Yesterday" or "Jan 22" · "어제", "1월 22일".
    public func lateLabel(_ day: Date, today: Date) -> String {
        daysBetween(today, day) == -1 ? relativeDayName(day, today: today) : dayMonth(day)
    }

    // MARK: Sentences

    /// "1 event", "3 tasks" · "일정 1개", "할 일 3개" (the locale's plural rules and counters).
    public func count(_ n: Int, _ noun: CountNoun) -> String {
        switch noun {
        case .event: strings("count.events", n)
        case .task: strings("count.tasks", n)
        }
    }

    /// "Good morning, Noor." · "Noor님, 좋은 아침이에요." Still-up ends with "?".
    public func greeting(_ kind: Greeting, name: String?) -> String {
        let key = switch kind {
        case .stillUp: "greeting.stillUp"
        case .morning: "greeting.morning"
        case .afternoon: "greeting.afternoon"
        case .evening: "greeting.evening"
        }
        guard let name = name?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty else { return strings(key) }
        return strings(key + ".named", name)
    }

    /// Alert offset label. Nil = "No alert"; 0 = "At start" (events) / "At time" (tasks);
    /// otherwise "10 min before", "1 hr before", "2 hrs before", "1 day before" · Korean
    /// equivalents. Hours and minutes use the same short words as `durationWords`.
    ///
    /// - Parameter isAllDay: an all-day event's alerts count from midnight of its first day, so
    ///   EventKit's "On day (9 AM)" is −9 h and "1 day before (9 AM)" is 15 h. Those read as a day
    ///   and a time: "On the day at 9:00" · "당일 오전 9:00", "1 day before at 9:00" · "1일 전 오전 9:00".
    public func alertLabel(_ offset: TimeInterval?, isTask: Bool, isAllDay: Bool = false) -> String {
        guard let offset else { return strings("alert.none") }
        let minutes = Int((offset / 60).rounded())
        if isAllDay, minutes < 0 || minutes % 1440 != 0 {
            // Fire time relative to the event's midnight, split into whole days and a time of day.
            let fireMinutes = -minutes
            let dayShift = Int((Double(fireMinutes) / 1440).rounded(.down))
            let time = self.time(minutes: fireMinutes - dayShift * 1440)
            switch dayShift {
            case 0: return strings("alert.allDay.sameDay", time)
            case -1: return strings("alert.allDay.dayBefore", time)
            case 1: return strings("alert.allDay.dayAfter", time)
            case ..<0: return strings("alert.allDay.daysBefore", -dayShift, time)
            default: return strings("alert.allDay.daysAfter", dayShift, time)
            }
        }
        if minutes == 0 { return strings(isTask ? "alert.atTime" : "alert.atStart") }
        if minutes % 1440 == 0 { return strings("alert.before.days", minutes / 1440) }
        if minutes % 60 == 0 { return strings("alert.before.hours", minutes / 60) }
        return strings("alert.before.minutes", minutes)
    }

    /// A month's title parts in the order the locale writes "January 2026": month first in
    /// English ("January", "2026"), year first in Korean, Japanese and Chinese ("2026년", "1월").
    /// Each part is cut from the locale's own year-month pattern, so it carries its counter
    /// ("2026年", "1月").
    public func monthTitleParts(_ month: Date) -> (month: String, year: String, yearFirst: Bool) {
        let pattern = FormatterCache.shared.pattern(template: "yMMMM", locale: locale) ?? "MMMM y"
        let fields = Self.splitYearMonth(pattern)
        let m = formatter(fields.month).string(from: month).normalizingSpaces.capitalizingFirst(locale)
        let y = formatter(fields.year).string(from: month).normalizingSpaces
        return (m, y, fields.yearFirst)
    }

    /// Splits a year-month pattern ("MMMM y", "y년 MMMM", "y年M月", "LLLL 'de' y") into a
    /// month part and a year part, each with the literal text that belongs to it.
    static func splitYearMonth(_ pattern: String) -> (month: String, year: String, yearFirst: Bool) {
        let chars = Array(pattern)
        guard let y = chars.firstIndex(of: "y"), let m = chars.firstIndex(where: { $0 == "M" || $0 == "L" }) else {
            return ("MMMM", "y", false)
        }
        let yearFirst = y < m
        // The year part runs from its field to the next field (exclusive) or the end; the
        // counter after it ("年", "년") stays with it. Separating spaces and quoted words
        // between the two ("de") are dropped.
        func run(from start: Int, field: Character) -> Int {
            var i = start
            while i < chars.count, chars[i] == field { i += 1 }
            // A counter written right after the field ("年", "년", "月") belongs to it.
            while i < chars.count, !chars[i].isWhitespace, chars[i] != "'", !(chars[i].isASCII && chars[i].isLetter) { i += 1 }
            return i
        }
        let yEnd = run(from: y, field: "y")
        let mField = chars[m]
        let mEnd = run(from: m, field: mField)
        return (String(chars[m..<mEnd]), String(chars[y..<yEnd]), yearFirst)
    }

    // MARK: Private

    private var baseStyle: Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }

    private var timePattern: String {
        if hour24 { return "H:mm" }
        return FormatterCache.shared.pattern(template: "hmma", locale: locale) ?? "h:mm a"
    }

    private func daysBetween(_ a: Date, _ b: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: a), to: calendar.startOfDay(for: b)).day ?? 0
    }

    private static func hoursMinutes(_ seconds: TimeInterval) -> (Int, Int) {
        let total = max(0, Int((seconds / 60).rounded()))
        return (total / 60, total % 60)
    }

    private func formatter(_ pattern: String) -> DateFormatter {
        FormatterCache.shared.formatter(pattern: pattern, locale: locale, calendar: calendar)
    }
}

/// DateFormatter is costly to create; keep one per (pattern, locale, time zone).
/// DateFormatter is documented thread-safe for formatting, hence the unchecked box.
private final class FormatterCache: Sendable {
    static let shared = FormatterCache()

    private final class Box: @unchecked Sendable {
        let formatter: DateFormatter
        init(_ formatter: DateFormatter) { self.formatter = formatter }
    }

    private let cache = Mutex<[String: Box]>([:])
    /// `DateFormatter.dateFormat(fromTemplate:)` results by template and locale (it's slow, and
    /// every 12-hour time asks for one).
    private let patterns = Mutex<[String: String?]>([:])

    func pattern(template: String, locale: Locale) -> String? {
        let key = template + "|" + locale.identifier
        if let hit = patterns.withLock({ $0[key] }) { return hit }
        let made = DateFormatter.dateFormat(fromTemplate: template, options: 0, locale: locale)
        patterns.withLock { $0[key] = .some(made) }
        return made
    }

    func formatter(pattern: String, locale: Locale, calendar: Calendar) -> DateFormatter {
        let key = "\(pattern)|\(locale.identifier)|\(calendar.timeZone.identifier)|\(calendar.firstWeekday)"
        let box: Box = cache.withLock { cache in
            if let box = cache[key] { return box }
            let f = DateFormatter()
            f.locale = locale
            f.calendar = calendar
            f.timeZone = calendar.timeZone
            f.dateFormat = pattern
            let box = Box(f)
            cache[key] = box
            return box
        }
        return box.formatter
    }
}

extension String {
    /// iOS uses U+202F (narrow no-break space) before AM/PM; use a plain space instead.
    var normalizingSpaces: String {
        replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    fileprivate var nilIfEmpty: String? { isEmpty ? nil : self }
}

// MARK: - Korean particles

/// Particle choice for `Hangul.resolveParticles` (Korean catalog strings write `을(를)`, `(으)로`, …).
extension CalFormatter {
    /// The Korean particle that follows `word`: `batchim` when its last syllable ends in a final
    /// consonant, else `vowel`. Non-Hangul endings: digits and Latin letters by their Korean reading
    /// (e.g. "3" → 삼 → batchim, "A" → 에이 → vowel); anything else falls back to `batchim`.
    /// `objectParticle("리스본 항공권 예매")` → "를", `objectParticle("치과 예약")` → "을".
    public static func particle(after word: String, batchim: String, vowel: String) -> String {
        guard let last = lastSound(of: word) else { return batchim }
        let v = last.value
        if (0xAC00...0xD7A3).contains(v) { return (v - 0xAC00) % 28 == 0 ? vowel : batchim }
        if let digit = Int(String(last)) { return [0, 1, 3, 6, 7, 8].contains(digit) ? batchim : vowel }
        if last.properties.isAlphabetic, v < 0x80 {
            // How the English ending is usually read in Korean: -l, -m, -n, -ng, -k, -p, -b close
            // the syllable (호텔을, 북을, 미팅을, 숍을); -r and vowels don't (디너를); -t, -d, -s, -ch, …
            // add 으 (리포트를, 런치를).
            return "lmngkpbLMNGKPB".unicodeScalars.contains(last) ? batchim : vowel
        }
        return batchim
    }

    /// Last letter, ignoring trailing spaces, punctuation and a closing bracket group's brackets.
    static func lastSound(of word: String) -> Unicode.Scalar? {
        word.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)).unicodeScalars.last
    }

    /// 을/를.
    public static func objectParticle(_ word: String) -> String { particle(after: word, batchim: "을", vowel: "를") }
    /// 이/가.
    public static func subjectParticle(_ word: String) -> String { particle(after: word, batchim: "이", vowel: "가") }
    /// 으로/로 (ㄹ-final takes 로).
    public static func directionParticle(_ word: String) -> String {
        guard let last = lastSound(of: word) else { return "으로" }
        let v = last.value
        if (0xAC00...0xD7A3).contains(v), (v - 0xAC00) % 28 == 8 { return "로" }     // 서울로, 일로
        if let digit = Int(String(last)), [1, 7, 8].contains(digit) { return "로" }  // 일·칠·팔
        if last == "l" || last == "L" { return "로" }                                // 호텔로
        return particle(after: word, batchim: "으로", vowel: "로")
    }
}
