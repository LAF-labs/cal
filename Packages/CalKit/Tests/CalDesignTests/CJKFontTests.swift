import SwiftUI
import Testing
import CoreText
import UIKit
import CalCore
@testable import CalDesign

/// The app's language picks the CJK fonts (owner, 2026-12-14): Japanese draws kana and kanji in
/// Pretendard JP, Chinese in PingFang SC / TC, and every script keeps Pretendard's Latin, digits and
/// line height, so a line mixing Latin and CJK has one baseline and the designed height.
@MainActor
@Suite struct CJKFontTests {

    /// Family of each run CoreText lays `sample` out in, with the run's text.
    private func runs(_ sample: String, _ language: CalLanguage) throws -> [(text: String, family: String)] {
        CalFont.scriptLanguage = language
        let font = try #require(CalFont.ctFont(.text, size: 16, weight: .medium))
        let string = NSAttributedString(string: sample, attributes: [.font: font as UIFont])
        let line = CTLineCreateWithAttributedString(string)
        return (CTLineGetGlyphRuns(line) as! [CTRun]).map { run in
            let range = CTRunGetStringRange(run)
            let text = (sample as NSString).substring(with: NSRange(location: range.location, length: range.length))
            let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
            return (text, CTFontCopyFamilyName(font) as String)
        }
    }

    private func isCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
    }

    @Test(arguments: [
        (CalLanguage.japanese, "今日の予定 3件 · Design review", "Pretendard JP Variable"),
        (.chineseSimplified, "今天 3 个日程 · Design review", "PingFang SC"),
        (.chineseTraditional, "今天 3 個行程 · Design review", "PingFang TC"),
    ])
    func cjkTextUsesTheLanguagesFont(language: CalLanguage, sample: String, family: String) throws {
        defer { CalFont.scriptLanguage = .english }
        let laidOut = try runs(sample, language)
        for run in laidOut {
            if isCJK(run.text) {
                #expect(run.family == family, "\(language): \(run.text) in \(run.family)")
            } else if run.text.trimmingCharacters(in: .whitespaces).isEmpty == false {
                // Latin, digits and the middle dot stay in Pretendard (JP's Latin is the same drawing).
                #expect(run.family.hasPrefix("Pretendard"), "\(language): \(run.text) in \(run.family)")
            }
        }
        #expect(laidOut.contains { isCJK($0.text) })
    }

    @Test func japaneseUsesPretendardJPAndOthersDoNot() throws {
        defer { CalFont.scriptLanguage = .english }
        for language in CalLanguage.allCases {
            CalFont.scriptLanguage = language
            let base = try #require(CalFont.baseFont())
            let expected = language == .japanese ? "Pretendard JP Variable" : "Pretendard Variable"
            #expect(CTFontCopyFamilyName(base) as String == expected, "\(language)")
            // Same metrics in every language: Pretendard JP keeps Pretendard's vertical metrics.
            #expect(abs(CalFont.uiFont(.text, size: 16, weight: .regular).lineHeight - 16 * 1.193) < 0.1, "\(language)")
        }
    }

    @Test func hanCharactersTakeTheLanguagesGlyphForm() throws {
        // 直 is drawn differently in Japanese and Chinese; each language gets its own.
        defer { CalFont.scriptLanguage = .english }
        let families = try [CalLanguage.japanese, .chineseSimplified, .chineseTraditional].map { try runs("直", $0).first?.family }
        #expect(Set(families).count == 3, "\(families)")
    }

    /// Rendered size of a two-line headline in SwiftUI, as the app draws it.
    private func headlineSize(_ text: String, _ language: CalLanguage) throws -> CGSize {
        CalFont.scriptLanguage = language
        let renderer = ImageRenderer(content: Text(text).calFont(.headline).fixedSize())
        renderer.scale = 1
        return try #require(renderer.uiImage).size
    }

    @Test func mixedLinesKeepTheDesignedHeight() throws {
        defer { CalFont.scriptLanguage = .english }
        let latin = try headlineSize("Good morning,\nSam", .english).height
        for (language, text) in [
            (CalLanguage.korean, "좋은 아침이에요,\n민지 님"),
            (.japanese, "おはようございます、\nSam 予定 3件"),
            (.chineseSimplified, "早上好，\nSam 3 个日程"),
            (.chineseTraditional, "早安，\nSam 3 個行程"),
        ] {
            #expect(try headlineSize(text, language).height == latin, "\(language)")
        }
    }
}

/// Template pieces that meet without a space (CJK next to CJK, punctuation after a word) sit
/// together in the headline: no gap, one unit for line breaking, no space in the spoken text.
@MainActor
@Suite struct SentenceJoinTests {
    @Test func cjkAndPunctuationTouch() {
        let tokens: [SentenceToken] = [.words("今日は", .muted), .words("晴れ"), .words("です。", .muted)]
        #expect(SentenceUnit.plainText(tokens) == "今日は晴れです。")
        let models = SentenceCell.models(SentenceUnit.flatten(tokens), style: .headline, space: 8,
                                         custom: SentenceCustomViews([:]), inLayout: true)
        #expect(models.map(\.gap) == [0, 0, 8])
        #expect(models.map(\.gluedToNext) == [true, true, false])

        let german: [SentenceToken] = [.words("Es ist heute", .muted), .words("sonnig"), .words(".", .muted)]
        #expect(SentenceUnit.plainText(german) == "Es ist heute sonnig.")
    }

    @Test func latinAndHangulKeepTheirSpaces() {
        #expect(SentenceUnit.plainText([.words("It’s", .muted), .words("sunny"), .words("today.", .muted)]) == "It’s sunny today.")
        #expect(SentenceUnit.plainText([.words("오늘은", .muted), .words("맑아요.")]) == "오늘은 맑아요.")
        // A space inside one token is the translator's: kept, even between CJK characters.
        let units = SentenceUnit.flatten([.words("今日は 晴れ")])
        let models = SentenceCell.models(units, style: .headline, space: 8, custom: SentenceCustomViews([:]), inLayout: true)
        #expect(models.map(\.gap) == [8, 8])
    }
}
