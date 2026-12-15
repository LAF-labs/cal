import Foundation
import CalCore

/// The pickable icons in groups for the icon sheet, with a spoken name per icon (EN keys,
/// KO in `Localizable.xcstrings`). Every icon of `IconGuesser.pickable` is in exactly one group.
public enum IconCatalog {
    public struct Group: Identifiable, Hashable {
        /// English title, also the translation key.
        public let title: String
        public let icons: [String]
        public var id: String { title }
        public var localizedTitle: String { L.s(title) }
    }

    public static let groups: [Group] = [
        Group(title: "Work & talk", icons: [
            "people", "video", "laptop", "code", "briefcase", "pen", "mail", "chat", "phone", "money",
            "present", "mic", "flag",
        ]),
        Group(title: "Food & fun", icons: [
            "fork", "cup", "drink", "cake", "gift", "heart", "star", "music", "film", "ticket", "camera",
        ]),
        Group(title: "Health & sport", icons: [
            "dumbbell", "run", "pulse", "yoga", "ball", "bike", "wave", "leaf", "cross", "pill", "tooth",
        ]),
        Group(title: "Travel", icons: ["plane", "suitcase", "train", "car", "pin"]),
        Group(title: "Home & errands", icons: [
            "cart", "bag", "book", "cap", "home", "wrench", "bed", "scissors", "paw", "moon", "cal",
        ]),
    ]

    /// English names (translation keys) for VoiceOver and the icon row's value.
    public static let names: [String: String] = [
        "people": "Meeting", "video": "Video call", "laptop": "Laptop", "code": "Code",
        "briefcase": "Work", "pen": "Writing", "mail": "Email", "chat": "Chat", "phone": "Phone call",
        "money": "Money", "present": "Presentation", "mic": "Microphone", "flag": "Deadline",
        "fork": "Meal", "cup": "Coffee", "drink": "Drinks", "cake": "Cake", "gift": "Gift",
        "heart": "Heart", "star": "Star", "music": "Music", "film": "Movie", "ticket": "Ticket",
        "camera": "Camera", "dumbbell": "Gym", "run": "Running", "pulse": "Cardio", "yoga": "Yoga",
        "ball": "Ball sports", "bike": "Cycling", "wave": "Swimming", "leaf": "Outdoors",
        "cross": "Doctor", "pill": "Medicine", "tooth": "Dentist", "plane": "Flight",
        "suitcase": "Trip", "train": "Train", "car": "Car", "pin": "Visit", "cart": "Groceries",
        "bag": "Shopping", "book": "Reading", "cap": "School", "home": "Home", "wrench": "Repairs",
        "bed": "Sleep", "scissors": "Haircut", "paw": "Pet", "moon": "Night", "cal": "Calendar",
    ]

    /// The icon's spoken name in the sheet's language.
    public static func name(_ icon: String) -> String {
        names[icon].map(L.s) ?? icon
    }

    /// Every icon in display order (the groups, top to bottom).
    public static let all: [String] = groups.flatMap(\.icons)

    /// Last query and its result: the sheet's body asks more than once per keystroke.
    private static var lastSearch: (query: String, language: String, result: [String]?)?

    /// Icons for a search: nil for an empty query (show the groups). Matches the icon's name in
    /// the sheet's language and in English, and the title keywords the auto guess uses
    /// in every language ("lunch", "점심", "Mittagessen" → fork), in display order.
    public static func search(_ query: String) -> [String]? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return nil }
        let language = L.locale.identifier
        if let last = lastSearch, last.query == q, last.language == language { return last.result }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
        let keywordHits = IconGuesser.matchingIcons(q)
        let result = all.filter { icon in
            keywordHits.contains(icon)
                || name(icon).range(of: q, options: options) != nil
                || (names[icon]?.range(of: q, options: options) != nil)
        }
        lastSearch = (q, language, result)
        return result
    }
}
