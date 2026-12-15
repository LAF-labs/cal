import Foundation

/// Picks an icon for an event from its title, as in the prototype's `KEYS` table, in every language
/// Cal ships (keyword tables in `IconKeywords.swift`). Icon names match the CalDesign icon set
/// (`CalIcon`).
///
/// Every language's keywords are tried on every title, whatever the device language: people type
/// titles in more than one language (a German title on a Korean phone, "MTG" in Japanese), and
/// the tables are written so that a word of one language isn't an everyday word of another (see
/// the notes there).
public enum IconGuesser {
    /// Icons offered in the editor's icon picker, in display order.
    public static let pickable: [String] = [
        "people", "video", "laptop", "code", "briefcase", "pen", "mail", "chat", "phone", "money",
        "present", "mic", "flag", "fork", "cup", "drink", "cake", "gift", "heart", "star",
        "music", "film", "ticket", "camera", "dumbbell", "run", "pulse", "yoga", "ball", "bike",
        "wave", "leaf", "cross", "pill", "tooth", "scissors", "paw", "plane", "suitcase", "train",
        "car", "pin", "cart", "bag", "book", "cap", "home", "wrench", "bed", "moon", "cal",
    ]

    /// Fallback icon per built-in category when no keyword matches.
    public static let categoryIcons: [CalCategory.ID: String] = [
        CalCategory.workID: "laptop",
        CalCategory.personalID: "heart",
        CalCategory.homeID: "home",
        CalCategory.healthID: "leaf",
    ]

    /// Icon used when nothing else applies (custom categories, empty titles).
    public static let fallbackIcon = "cal"

    /// First keyword rule that matches the title wins; else the category's icon.
    public static func guess(title: String, category: CalCategory.ID?) -> String {
        let text = normalize(title)
        if !text.isEmpty {
            let range = NSRange(text.startIndex..., in: text)
            for (icon, regex) in compiled where regex.firstMatch(in: text, range: range) != nil {
                return icon
            }
        }
        return category.flatMap { categoryIcons[$0] } ?? fallbackIcon
    }

    /// Every icon whose keywords occur in `text` (the icon sheet's search), not just the first.
    public static func matchingIcons(_ text: String) -> Set<String> {
        let text = normalize(text)
        guard !text.isEmpty else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return Set(compiled.compactMap { $0.1.firstMatch(in: text, range: range) != nil ? $0.0 : nil })
    }

    /// The form titles and keywords are compared in: lower case, Latin accents dropped ("Dîner" →
    /// "diner", "Cumpleaños" → "cumpleanos", "Geburtstagsfeier" stays), ß → ss, full-width Latin
    /// (Japanese/Chinese keyboards) → ASCII, ’ → '. Only the Latin combining accents
    /// (U+0300–U+036F) go: kana voicing marks (が, パ) and Hangul stay as typed.
    public static func normalize(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in text.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.value {
            case 0x0300...0x036F: continue
            case 0x00DF: out.append(contentsOf: "ss".unicodeScalars)
            case 0x2019: out.append("'")
            case 0xFF01...0xFF5E: out.append(Unicode.Scalar(scalar.value - 0xFEE0)!)
            default: out.append(scalar)
            }
        }
        return String(out).precomposedStringWithCanonicalMapping
    }

    /// Rule order: the first icon whose keywords match wins, so the more specific icons come
    /// first ("Video meeting" is video, not people; "Birthday dinner" is a meal; "Zahnarzt" is the
    /// dentist before "Arzt" makes it a doctor; a vet visit is the pet before the doctor; "visita
    /// médica" is the doctor before "visita" makes it a visit).
    public static let order: [String] = [
        "yoga", "leaf", "run", "ball", "present", "mic", "flag", "video", "people", "code", "laptop",
        "fork", "cup", "drink", "cake", "gift", "dumbbell", "pulse", "bike", "wave", "plane",
        "suitcase", "train", "car", "cart", "bag", "book", "cap", "paw", "tooth", "cross", "pill",
        "scissors", "pin", "music", "film", "ticket", "camera", "mail", "chat", "phone", "money",
        "wrench", "home", "bed", "pen", "heart", "briefcase",
    ]

    /// Ordered keyword rules (icon, regular expression over `normalize`d text), built from
    /// `IconKeywords`. Order matters: earlier rules win.
    public static let rules: [(icon: String, pattern: String)] = order.map { icon in
        // Patterns that start at a word boundary share one `\b`, so the regex tests it once per
        // position instead of once per word (the guess runs on every keystroke).
        var atWordStart: [String] = [], anywhere: [String] = []
        for table in IconKeywords.wordTables {
            for pattern in wordPatterns(table.words[icon] ?? "", plural: table.plural) {
                if pattern.hasPrefix("\\b") { atWordStart.append(String(pattern.dropFirst(2))) } else { anywhere.append(pattern) }
            }
        }
        for table in IconKeywords.textTables {
            if let pattern = table.patterns[icon] { anywhere.append(pattern) }
        }
        let grouped = atWordStart.isEmpty ? [] : ["\\b(?:" + atWordStart.joined(separator: "|") + ")"]
        return (icon, (grouped + anywhere).joined(separator: "|"))
    }

    /// Patterns for one language's space-separated words (languages that put spaces between
    /// words). A plain `word` is a whole word with the language's optional plural ending;
    /// `word!` a whole word as written; `word*` a word that starts so ("geburtstag*" →
    /// "Geburtstagsfeier", "meditat*"); `*word` a word that ends so (German compound heads:
    /// "*training" → "Krafttraining"); `*word*` anywhere. `_` stands for an optional space,
    /// hyphen or apostrophe ("stand_up", "petit_dej"). Words are `normalize`d first, so they can be
    /// written with their accents.
    static func wordPatterns(_ words: String, plural: String) -> [String] {
        words.split(separator: " ").map { token in
            var word = Substring(normalize(String(token)))
            let exact = word.hasSuffix("!")
            if exact { word.removeLast() }
            let open = word.hasPrefix("*"), stem = word.hasSuffix("*")
            if open { word.removeFirst() }
            if stem { word.removeLast() }
            let body = NSRegularExpression.escapedPattern(for: String(word)).replacingOccurrences(of: "_", with: "[ '-]?")
            switch (open, stem) {
            case (false, false): return "\\b" + body + (exact ? "" : plural) + "\\b"
            case (false, true): return "\\b" + body
            case (true, false): return body + plural + "\\b"
            case (true, true): return body
            }
        }
    }

    private static let compiled: [(String, NSRegularExpression)] = rules.map {
        ($0.icon, try! NSRegularExpression(pattern: $0.pattern))
    }
}
