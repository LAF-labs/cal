import Testing
import Foundation
@testable import CalEngine
import CalCore

/// The app ships in 10 languages (owner, 2026-12-14). Every catalog is complete in each of them, and
/// every language's templates come out as plain sentences: no slot, mark or placeholder left over,
/// and every count shown.
@MainActor
@Suite("Localization")
struct LocalizationTests {
    /// One locale per language besides English and Korean (those have byte-exact goldens of their own).
    nonisolated static let otherLocales = ["ja_JP", "zh-Hans_CN", "zh-Hant_TW", "es_MX", "fr_FR", "de_DE", "pt_BR", "it_IT"]

    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() // Packages/CalKit

    @Test func everyLanguageHasALocale() {
        let covered = Set(Self.otherLocales.map { CalLanguage(Locale(identifier: $0)) } + [.english, .korean])
        #expect(covered == Set(CalLanguage.allCases))
    }

    @Test func everyCatalogIsCompleteInEveryLanguage() throws {
        let app = Self.root.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("App")
        var catalogs: [URL] = []
        for dir in [Self.root.appendingPathComponent("Sources"), app] {
            let walker = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)
            while let url = walker?.nextObject() as? URL {
                if url.pathExtension == "xcstrings" { catalogs.append(url) }
            }
        }
        #expect(catalogs.count >= 14, "\(catalogs.count) catalogs found")
        let languages = CalLanguage.allCases.map(\.lproj)
        for url in catalogs {
            let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
            let strings = json["strings"] as! [String: [String: Any]]
            for (key, entry) in strings where entry["shouldTranslate"] as? Bool != false {
                let localizations = entry["localizations"] as? [String: Any] ?? [:]
                let mayBeEmpty = (entry["comment"] as? String ?? "").contains("EMPTY") || key.trimmingCharacters(in: .whitespaces).isEmpty
                for language in languages where !(language == "en" && localizations["en"] == nil) {
                    let values = Self.values(localizations[language])
                    #expect(!values.isEmpty, "\(url.lastPathComponent): “\(key)” has no \(language)")
                    if !mayBeEmpty {
                        #expect(!values.contains { $0.trimmingCharacters(in: .whitespaces).isEmpty }, "\(url.lastPathComponent): “\(key)” is empty in \(language)")
                    }
                }
            }
        }
    }

    /// Every value of one localization: its string unit, or each plural form.
    static func values(_ localization: Any?) -> [String] {
        guard let localization = localization as? [String: Any] else { return [] }
        if let unit = localization["stringUnit"] as? [String: Any], let value = unit["value"] as? String { return [value] }
        if let variations = localization["variations"] as? [String: [String: Any]] {
            return variations.values.flatMap { $0.values.flatMap { values($0) } }
        }
        return []
    }

    @Test("Templates render to plain text", arguments: ["en_US", "ko_KR"] + otherLocales)
    func templatesRenderToPlainText(identifier: String) {
        let lines = CopySnapshotTests.dump(Locale(identifier: identifier)).components(separatedBy: "\n")
        let leftovers = ["{", "}", "*", "%@", "%lld", "%1$", "%2$", "을(를)", "이(가)", "은(는)", "과(와)", "(으)로", "\\("]
        // Piece lists print their Swift structure; their plain text is checked on the next line. The
        // two toast templates keep %@ for the title, which the toast fills in.
        let skipped = ["schedule(", "samples", "doneToast = ", "L.deletedTemplate = "]
        for line in lines where !skipped.contains(where: line.hasPrefix) {
            for mark in leftovers {
                #expect(!line.contains(mark), "\(identifier): “\(mark)” left in \(line)")
            }
            #expect(!line.contains("  "), "\(identifier): double space in \(line)")
        }
        let value = { (label: String) -> String in
            lines.first { $0.hasPrefix(label + " = ") }.map { String($0.dropFirst(label.count + 3)) } ?? ""
        }
        // Counts of two or more always show the number, in every language.
        for n in [2, 5, 12, 21, 101] {
            #expect(value("count(\(n), event)").contains("\(n)"), "\(identifier) count(\(n), event)")
            #expect(value("count(\(n), task)").contains("\(n)"), "\(identifier) count(\(n), task)")
        }
        for day in [-8, -1, 0, 1, 2, 5, 8] {
            #expect(value("schedule.plain(\(day), e3)").contains("3"), "\(identifier) schedule(\(day), 3 events)")
            #expect(value("schedule.plain(\(day), e12)").contains("12"), "\(identifier) schedule(\(day), 12 events)")
            #expect(!value("schedule.plain(\(day), e0)").isEmpty, "\(identifier) schedule(\(day)) empty")
        }
        for kind in MockDay.allCases {
            for day in [0, 1, 2, 5] {
                #expect(!value("weather.full(\(kind), \(day), 9h)").isEmpty, "\(identifier) weather.full(\(kind), \(day))")
                #expect(!value("weather.short(\(kind), \(day), 9h)").isEmpty, "\(identifier) weather.short(\(kind), \(day))")
            }
        }
        #expect(value("movedToToday(4)").contains("4"))
        #expect(value("L.repeatTimes(5)").contains("5"))
    }

    /// Korean must differ from English everywhere. The other 8 hold English placeholders for the new
    /// weather and events lines (2026-12-14) until l10n translates them: a known issue until then.
    @Test("Headlines differ per language")
    func headlinesAreTranslated() {
        let english = CopySnapshotTests.dump(Locale(identifier: "en_US"))
        func same(_ identifier: String) -> [String] {
            let dump = CopySnapshotTests.dump(Locale(identifier: identifier))
            return zip(english.components(separatedBy: "\n"), dump.components(separatedBy: "\n"))
                .filter { $0 == $1 && ($0.hasPrefix("schedule.plain") || $0.hasPrefix("weather.") || $0.hasPrefix("events(")
                    || $0.hasPrefix("dayLine")) }
                .map(\.0)
        }
        #expect(same("ko_KR").isEmpty, "ko_KR: \(same("ko_KR").prefix(3))")
        for identifier in Self.otherLocales {
            let lines = same(identifier)
            #expect(lines.isEmpty, "\(identifier): \(lines.prefix(3))")
        }
    }
}
