import Foundation
import Synchronization

/// The ten languages Cal ships. Anything else reads as English (dates and times still follow the
/// locale's own format). Words never branch on a language in code: every string comes from a
/// String Catalog through `Localizer`, and sentences whose word order differs are per-language
/// templates in those catalogs (see `SentenceTemplate`, `docs/l10n/README.md`).
public enum CalLanguage: String, CaseIterable, Sendable, Hashable {
    case english = "en"
    case korean = "ko"
    case japanese = "ja"
    case chineseSimplified = "zh-Hans"
    case chineseTraditional = "zh-Hant"
    case spanish = "es"
    case french = "fr"
    case german = "de"
    case portuguese = "pt-BR"
    case italian = "it"

    public init(_ locale: Locale) {
        switch locale.language.languageCode?.identifier {
        case "ko": self = .korean
        case "ja": self = .japanese
        case "zh":
            // zh-TW, zh-HK, zh-MO and any zh-Hant read Traditional; everything else Simplified.
            let maximal = locale.language.maximalIdentifier
            let region = locale.region?.identifier ?? ""
            self = maximal.contains("Hant") || ["TW", "HK", "MO"].contains(region) ? .chineseTraditional : .chineseSimplified
        case "es": self = .spanish
        case "fr": self = .french
        case "de": self = .german
        case "pt": self = .portuguese
        case "it": self = .italian
        default: self = .english
        }
    }

    /// The `.lproj` folder its catalogs compile to.
    public var lproj: String { rawValue }
}

/// Strings of one table in one bundle, in the language of `locale` (not the device's): previews,
/// tests and screenshots render any language without changing the system, and words never mix
/// languages with the dates around them.
///
/// - `l("Close")` — a plain string. English source text is the key unless the table uses dotted
///   keys for templates (`"headline.schedule.both"`).
/// - `l("count.events", n)` — printf arguments with the locale's plural rules (catalog plural
///   variations) and number format.
/// - `l.template("weather.rain.today", ["day": "오늘"])` — `{name}` slots filled by name.
///
/// After filling, Korean particle pairs written the usual way — `을(를)`, `이(가)`, `은(는)`,
/// `과(와)`, `(으)로` — are resolved against the word before them, so a Korean string reads
/// "‘치과 예약’을 내일로 옮겼어요" whatever the title is. Other languages have none to resolve.
public struct Localizer: Sendable {
    public let locale: Locale
    public let language: CalLanguage
    private let table: String?
    private let bundle: Bundle
    private let fallback: Bundle

    public init(locale: Locale, bundle: Bundle, table: String? = nil) {
        self.locale = locale
        self.table = table
        let language = CalLanguage(locale)
        self.language = language
        self.bundle = LocalizationBundles.bundle(bundle, language.lproj)
        self.fallback = LocalizationBundles.bundle(bundle, CalLanguage.english.lproj)
    }

    /// The raw catalog value (format specifiers and `{slots}` unfilled). A key missing in this
    /// language falls back to English, then to the key itself.
    public func raw(_ key: String) -> String {
        let miss = "\u{1}"
        let value = bundle.localizedString(forKey: key, value: miss, table: table)
        if value != miss { return value }
        let english = fallback.localizedString(forKey: key, value: miss, table: table)
        return english != miss ? english : key
    }

    public func callAsFunction(_ key: String) -> String { raw(key) }

    public func callAsFunction(_ key: String, _ args: any CVarArg...) -> String { format(key, args) }

    public func format(_ key: String, _ args: [any CVarArg]) -> String {
        Hangul.resolveParticles(String(format: raw(key), locale: locale, arguments: args))
    }

    /// Fills `{name}` slots by name; unknown slots stay as they are (bead slots for
    /// `SentenceTemplate`). Then resolves particles.
    public func template(_ key: String, _ values: [String: String] = [:]) -> String {
        Hangul.resolveParticles(Self.fill(raw(key), values))
    }

    public static func fill(_ template: String, _ values: [String: String]) -> String {
        guard template.contains("{") else { return template }
        var out = template
        for (name, value) in values {
            // An abbreviated date already ends in a period ("le 1 févr.", "am 31. Jan."): the
            // sentence's own period after it would double it.
            if value.hasSuffix(".") { out = out.replacingOccurrences(of: "{\(name)}.", with: value) }
            out = out.replacingOccurrences(of: "{\(name)}", with: value)
        }
        return out
    }
}

/// `.lproj` sub-bundles by (bundle, language), loaded once.
enum LocalizationBundles {
    private final class Box: @unchecked Sendable {
        let bundle: Bundle
        init(_ bundle: Bundle) { self.bundle = bundle }
    }

    private static let cache = Mutex<[String: Box]>([:])

    static func bundle(_ base: Bundle, _ lproj: String) -> Bundle {
        let key = base.bundlePath + "|" + lproj
        if let hit = cache.withLock({ $0[key] }) { return hit.bundle }
        let found = lprojPath(base, lproj).flatMap(Bundle.init(path:)) ?? base
        cache.withLock { $0[key] = Box(found) }
        return found
    }

    /// Exact folder name first, then a case-insensitive match (some tools write `zh-hans.lproj`).
    private static func lprojPath(_ base: Bundle, _ lproj: String) -> String? {
        if let path = base.path(forResource: lproj, ofType: "lproj") { return path }
        let folders = (try? FileManager.default.contentsOfDirectory(atPath: base.resourcePath ?? base.bundlePath)) ?? []
        return folders.first { $0.lowercased() == lproj.lowercased() + ".lproj" }
            .map { ((base.resourcePath ?? base.bundlePath) as NSString).appendingPathComponent($0) }
    }
}

// MARK: - Korean particles

/// Korean particle pairs in catalog strings, resolved against the word before them.
public enum Hangul {
    /// (marker, after a final consonant, after a vowel).
    static let pairs: [(String, String, String)] = [
        ("을(를)", "을", "를"), ("를(을)", "을", "를"),
        ("이(가)", "이", "가"), ("가(이)", "이", "가"),
        ("은(는)", "은", "는"), ("는(은)", "은", "는"),
        ("과(와)", "과", "와"), ("와(과)", "과", "와"),
    ]
    static let direction = "(으)로"

    /// Resolves every marker in `text`. `substitutions` lets a template keep a placeholder (a
    /// toast's `%@`, filled later by the toast host) while the particle follows the word that
    /// will stand there: `resolveParticles("‘%@’을(를)", substitutions: ["%@": "치과"])` → "‘%@’를".
    public static func resolveParticles(_ text: String, substitutions: [String: String] = [:]) -> String {
        guard text.contains("(") else { return text }
        var out = ""
        var rest = Substring(text)
        while let (range, marker) = firstMarker(in: rest) {
            out += rest[..<range.lowerBound]
            var before = out
            for (token, value) in substitutions { before = before.replacingOccurrences(of: token, with: value) }
            if marker == direction {
                out += CalFormatter.directionParticle(before)
            } else if let pair = pairs.first(where: { $0.0 == marker }) {
                out += CalFormatter.particle(after: before, batchim: pair.1, vowel: pair.2)
            }
            rest = rest[range.upperBound...]
        }
        return out + rest
    }

    private static func firstMarker(in text: Substring) -> (Range<Substring.Index>, String)? {
        var best: (Range<Substring.Index>, String)?
        for marker in pairs.map(\.0) + [direction] {
            if let r = text.range(of: marker), best == nil || r.lowerBound < best!.0.lowerBound { best = (r, marker) }
        }
        return best
    }
}

// MARK: - Sentence templates

/// A headline sentence written per language in a catalog, with slots for inline marks.
///
/// Syntax (catalog values): plain text is muted, `*text*` is the strong part, `{name}` is a slot
/// the caller draws (bead groups: `{events}`, `{tasks}`). Text glued to a slot's end with no space
/// (a Korean comma: `{events},`) travels with it as its suffix, so the two never wrap apart.
///
///     "{events} and {tasks} today."     → slot events · "and" · slot tasks · "today."
///     "{day}은(는) {events}, {tasks} 있어요." (after filling {day}) → "오늘은" · events(",") · tasks · "있어요."
///     "It’ll *rain* tomorrow."          → "It’ll" · strong "rain" · "tomorrow."
public enum SentenceTemplate {
    /// Whether two pieces of a sentence that meet at a template boundary (muted text next to strong
    /// text) are written without a space between them: two CJK characters ("今日は" + "晴れ"), or
    /// closing punctuation after anything ("sonnig" + "."). Other boundaries keep their space.
    public static func joinsWithoutSpace(_ left: String, _ right: String) -> Bool {
        guard let last = left.unicodeScalars.last, let first = right.unicodeScalars.first else { return false }
        if closing.contains(first) || opening.contains(last) { return true }
        // Full-width punctuation carries its own space ("3 個行程、2 項待辦").
        if closing.contains(last), isCJK(last) { return true }
        return isCJK(last) && isCJK(first)
    }

    /// Joins pieces with a space, except where `joinsWithoutSpace` says they touch.
    public static func join(_ pieces: [String]) -> String {
        var out = ""
        for piece in pieces where !piece.isEmpty {
            if !out.isEmpty, !joinsWithoutSpace(out, piece) { out += " " }
            out += piece
        }
        return out
    }

    private static let closing = Set(".,;:!?…)]」』）】〕。、，．！？：；".unicodeScalars)
    private static let opening = Set("([「『（【〔".unicodeScalars)

    /// Han, kana and CJK punctuation (not Hangul: Korean is written with spaces).
    static func isCJK(_ s: Unicode.Scalar) -> Bool {
        switch s.value {
        case 0x3000...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0xFF00...0xFF60, 0x20000...0x2FFFF: true
        default: false
        }
    }

    public enum Segment: Equatable, Sendable {
        case text(String, strong: Bool)
        case slot(String, suffix: String)
    }

    public static func parse(_ template: String) -> [Segment] {
        var out: [Segment] = []
        var text = ""
        var strong = false
        func flush() {
            let t = text.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { out.append(.text(t, strong: strong)) }
            text = ""
        }
        var i = template.startIndex
        while i < template.endIndex {
            let c = template[i]
            if c == "*" {
                flush()
                strong.toggle()
                i = template.index(after: i)
            } else if c == "{", let close = template[i...].firstIndex(of: "}") {
                flush()
                let name = String(template[template.index(after: i)..<close])
                var j = template.index(after: close)
                var suffix = ""
                while j < template.endIndex, !template[j].isWhitespace, template[j] != "{", template[j] != "*" {
                    suffix.append(template[j]); j = template.index(after: j)
                }
                out.append(.slot(name, suffix: suffix))
                i = j
            } else {
                text.append(c)
                i = template.index(after: i)
            }
        }
        flush()
        return out
    }
}

extension String {
    /// First letter upper-cased for the locale (French and Spanish weekday and month names are
    /// lower-case mid-sentence; at a sentence or title start they aren't). No-op for scripts
    /// without case.
    public func capitalizingFirst(_ locale: Locale) -> String {
        guard let first else { return self }
        return String(first).uppercased(with: locale) + dropFirst()
    }
}
