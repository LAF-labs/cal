import Foundation

/// The prototype's sample data (`prototype/app.html`, "data" section), laid out around an
/// anchor day that plays the role of Fri 23 Jan 2026. Previews anchor on that exact date;
/// the app anchors on the real today, so the demo always has a populated "today".
public enum SampleData {
    /// Time zone of the preview clock.
    public static let timeZone = TimeZone(identifier: "UTC")!

    /// Fri 23 Jan 2026, 09:28 in `timeZone`.
    public static let previewNow: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 1; c.day = 23; c.hour = 9; c.minute = 28
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return cal.date(from: c)!
    }()

    /// Index of the anchor day in the prototype's January (day 23).
    static let anchorIndex = 23

    struct Appointment {
        let title: String
        let start: Int
        let end: Int
    }

    static let appointments: [String: Appointment] = [
        "ws": .init(title: "Team sync", start: 9 * 60, end: 9 * 60 + 45),
        "wm": .init(title: "Design review", start: 10 * 60, end: 11 * 60),
        "wl": .init(title: "Deep work", start: 10 * 60, end: 11 * 60 + 30),
        "ps": .init(title: "Morning routine", start: 8 * 60, end: 8 * 60 + 30),
        "pm": .init(title: "Coffee with Sam", start: 11 * 60, end: 11 * 60 + 30),
        "pl": .init(title: "Lunch break", start: 12 * 60 + 30, end: 13 * 60 + 30),
        "hm": .init(title: "Farmers market", start: 10 * 60, end: 11 * 60),
        "hs": .init(title: "Home errands", start: 17 * 60, end: 17 * 60 + 30),
        "fs": .init(title: "Evening walk", start: 18 * 60 + 30, end: 19 * 60),
        "fm": .init(title: "Yoga with Priya", start: 18 * 60 + 30, end: 19 * 60 + 30),
        "fl": .init(title: "Yoga with Priya", start: 18 * 60, end: 19 * 60 + 30),
    ]

    static let categoryByLetter: [Character: CalCategory.ID] = [
        "w": CalCategory.workID, "p": CalCategory.personalID,
        "h": CalCategory.homeID, "f": CalCategory.healthID,
    ]

    /// Tokens per January day, from the prototype.
    static let january: [Int: String] = [
        1: "pl", 2: "ws", 3: "hm", 5: "wm ws", 6: "ws fm", 7: "wl", 8: "ws wm ps", 9: "wm",
        10: "fl", 11: "pm", 12: "ws ws", 13: "wm fm", 14: "wl hs", 15: "ws", 16: "wm pl",
        18: "hm fs", 19: "wm ws", 20: "ws fm ps", 21: "wl", 22: "ws wm hs", 23: "ps wm wl",
        24: "hm", 25: "fm pl", 26: "ws wm", 27: "wm fm", 28: "wl ws", 29: "ws", 30: "wm pl", 31: "hs pm",
    ]

    /// (day offset from anchor or nil = Someday, title, category, minutes or nil, done)
    static let taskRows: [(Int?, String, CalCategory.ID, Int?, Bool)] = [
        (-1, "Send invoice to Lumen", CalCategory.workID, nil, false),
        (0, "Reply to Mateo’s email", CalCategory.workID, 600, false),
        (0, "Book flights to Lisbon", CalCategory.personalID, nil, false),
        (0, "Pick up dry cleaning", CalCategory.homeID, 1080, false),
        (0, "Send the sync recap", CalCategory.workID, nil, false),
        (0, "Call Grandma", CalCategory.personalID, nil, false),
        (0, "Water the monstera", CalCategory.homeID, nil, true),
        (0, "Stretch for ten minutes", CalCategory.healthID, nil, true),
        (1, "Return library books", CalCategory.homeID, nil, false),
        (1, "Renew gym membership", CalCategory.healthID, nil, false),
        (1, "Wrap Idris’s present", CalCategory.personalID, nil, false),
        (4, "Renew parking permit", CalCategory.homeID, nil, false),
        (6, "Book the dentist", CalCategory.healthID, nil, false),
        (nil, "Fix the balcony light", CalCategory.homeID, nil, false),
        (nil, "Plan the Lisbon itinerary", CalCategory.personalID, nil, false),
    ]

    /// Events for every day in `anchor - daysBefore … anchor + daysAfter`.
    /// - Parameter locale: pass one to translate titles into its language.
    ///   Icons stay the ones the English titles guess.
    public static func events(
        anchor: Date, calendar: Calendar, defaultAlert: TimeInterval? = 900,
        daysBefore: Int = 62, daysAfter: Int = 92, locale: Locale? = nil
    ) -> [CalEvent] {
        let anchorDay = calendar.startOfDay(for: anchor)
        var out: [CalEvent] = []
        for offset in -daysBefore...daysAfter {
            let day = calendar.date(byAdding: .day, value: offset, to: anchorDay)!
            let n = anchorIndex + offset
            let tokens = tokens(n: n, day: day, calendar: calendar)
            for (i, token) in tokens.enumerated() {
                let key = (n == anchorIndex && i == 1) ? "ws" : token
                var appt = appointments[key]!
                if token == "ws", tokens.firstIndex(of: token)! < i {
                    appt = .init(title: "Team check-in", start: 14 * 60, end: 14 * 60 + 30)
                }
                let start = calendar.date(byAdding: .minute, value: appt.start, to: day)!
                let end = calendar.date(byAdding: .minute, value: appt.end, to: day)!
                var recurrence: Recurrence?
                if appt.title.contains("sync") || appt.title.contains("check-in"), n != 24, n != 25 {
                    recurrence = Recurrence(.weekdays)
                }
                if appt.title.hasPrefix("Yoga") { recurrence = Recurrence(.weekly) }
                let category = categoryByLetter[token.first!]!
                let title = translate(appt.title, locale)
                let englishIcon = IconGuesser.guess(title: appt.title, category: category)
                let keepIcon = title != appt.title && IconGuesser.guess(title: title, category: category) != englishIcon
                out.append(CalEvent(
                    title: title, start: start, end: end,
                    categoryID: category,
                    iconName: keepIcon ? englishIcon : nil, iconIsAuto: !keepIcon,
                    alertOffsets: defaultAlert.map { [$0] } ?? [],
                    recurrence: recurrence,
                    doNotDisturb: n == anchorIndex && appt.title == "Deep work"
                ))
            }
            if n == 25 {
                out.append(CalEvent(
                    title: translate("Mom’s birthday", locale), start: day, end: calendar.date(byAdding: .day, value: 1, to: day)!,
                    isAllDay: true, categoryID: CalCategory.homeID, iconName: "cake", iconIsAuto: false
                ))
            }
        }
        return out
    }

    public static func tasks(anchor: Date, calendar: Calendar, locale: Locale? = nil) -> [CalTask] {
        let anchorDay = calendar.startOfDay(for: anchor)
        return taskRows.enumerated().map { index, row in
            let (offset, title, category, minutes, done) = row
            let day = offset.map { calendar.date(byAdding: .day, value: $0, to: anchorDay)! }
            var time: DateComponents?
            if let minutes { time = DateComponents(hour: minutes / 60, minute: minutes % 60) }
            return CalTask(
                title: translate(title, locale), dueDay: day, dueTime: time, categoryID: category,
                isDone: done, doneAt: done ? anchor : nil,
                alertOffset: minutes == nil ? nil : 0, order: Double(index)
            )
        }
    }

    /// January tokens for days 1…31 around the anchor; a weekday pattern elsewhere.
    static func tokens(n: Int, day: Date, calendar: Calendar) -> [String] {
        if (1...31).contains(n) {
            return january[n].map { $0.split(separator: " ").map(String.init) } ?? []
        }
        let w = calendar.component(.weekday, from: day) - 1 // 0 = Sunday
        let h = Int(UInt32(bitPattern: Int32(truncatingIfNeeded: n) &* Int32(bitPattern: 2_654_435_761)) % 7)
        var t: [String] = []
        if (1...5).contains(w) { t.append("ws") }
        if w == 2 || w == 4 { t.append("fm") }
        if w == 3 { t.append("wl") }
        if w == 5 { t.append("pl") }
        if w == 6 { t.append("hm") }
        if h == 0, (1...5).contains(w) { t.append("wm") }
        if h == 3, w == 0 || w == 6 { t.append("pm") }
        return t
    }

    /// Sample titles in the clock's language (table `Samples`; the English title is the key).
    static func translate(_ title: String, _ locale: Locale?) -> String {
        guard let locale else { return title }
        return Localizer(locale: locale, bundle: .module, table: "Samples")(title)
    }

    /// Every sample title (the `Samples` table's keys).
    public static let titles: [String] = [
        "Team sync", "Design review", "Deep work", "Morning routine", "Coffee with Sam", "Lunch break",
        "Farmers market", "Home errands", "Evening walk", "Yoga with Priya", "Team check-in", "Mom’s birthday",
        "Send invoice to Lumen", "Reply to Mateo’s email", "Book flights to Lisbon", "Pick up dry cleaning",
        "Send the sync recap", "Call Grandma", "Water the monstera", "Stretch for ten minutes",
        "Return library books", "Renew gym membership", "Wrap Idris’s present", "Renew parking permit",
        "Book the dentist", "Fix the balcony light", "Plan the Lisbon itinerary",
    ]
}
