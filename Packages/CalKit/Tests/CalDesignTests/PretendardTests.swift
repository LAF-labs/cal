import SwiftUI
import Testing
import CoreText
import UIKit
@testable import CalDesign

/// The owner asked for Pretendard in every language: the bundled file loads, draws Latin, Hangul
/// and digits itself (no fallback), gives each weight its own instance and lines up times.
@MainActor
@Suite struct PretendardTests {

    init() { CalFont.scriptLanguage = .english }

    @Test func pretendardIsBundledAndWixMadeforIsGone() throws {
        #expect(CalFonts.hasBrandFonts)
        let names = CalFont.bundledFontURLs.map(\.lastPathComponent)
        #expect(names == ["PretendardJPVariable.ttf", "PretendardVariable.ttf"])
        let base = try #require(CalFont.baseFont())
        #expect(CTFontCopyFamilyName(base) as String == "Pretendard Variable")
        for family in [CalFontFamily.display, .text] {
            let f = CalFont.uiFont(family, size: 16, weight: .medium)
            #expect(f.familyName == "Pretendard Variable")
        }
    }

    @Test func latinHangulAndDigitsComeFromPretendard() throws {
        let font = try #require(CalFont.ctFont(.text, size: 16, weight: .medium))
        for sample in ["Good morning", "좋은 아침이에요", "오늘 일정 3개", "0123456789", "9:00 – 9:45 · 17분"] {
            let chars = Array(sample.utf16)
            var glyphs = [CGGlyph](repeating: 0, count: chars.count)
            #expect(CTFontGetGlyphsForCharacters(font, chars, &glyphs, chars.count), "\(sample) needs a fallback font")
            // And CoreText, laying the string out, keeps every run in Pretendard.
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: sample, attributes: [.font: font as UIFont]))
            for run in CTLineGetGlyphRuns(line) as! [CTRun] {
                let attrs = CTRunGetAttributes(run) as NSDictionary
                let runFont = attrs[kCTFontAttributeName] as! CTFont
                #expect(CTFontCopyFamilyName(runFont) as String == "Pretendard Variable", "\(sample)")
            }
        }
    }

    @Test func weightsAreDistinctInstances() {
        func width(_ w: Font.Weight) -> CGFloat {
            ("Design review 디자인 리뷰" as NSString).size(withAttributes: [.font: CalFont.uiFont(.text, size: 16, weight: w)]).width
        }
        let widths = [Font.Weight.regular, .medium, .semibold, .bold].map(width)
        #expect(widths == widths.sorted() && Set(widths).count == 4, "\(widths)")
    }

    @Test func tabularStylesLineUpDigits() {
        let tab = CalFont.uiFont(.text, size: 13, weight: .medium, tabular: true)
        let prop = CalFont.uiFont(.text, size: 13, weight: .medium)
        func w(_ s: String, _ f: UIFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: f]).width }
        let tabular = Set((0...9).map { w("\($0)", tab) })
        #expect(tabular.count == 1)
        #expect(w("1", prop) < w("0", prop))
        #expect(CalTextStyle.meta.tabular)
    }

    @Test func typeScaleKeepsTheDesignedMetrics() {
        #expect((CalTextStyle.headline.size, CalTextStyle.headline.lineHeight, CalTextStyle.headline.weight) == (28, 36, .semibold))
        #expect((CalTextStyle.body.size, CalTextStyle.body.lineHeight) == (16, 22))
        #expect((CalTextStyle.meta.size, CalTextStyle.meta.lineHeight) == (13, 18))
        // Pretendard's natural line fits inside each designed line height (no clipped Hangul).
        for s in [CalTextStyle.headline, .title, .title2, .body, .bodyStrong, .callout, .meta, .metaStrong] {
            #expect(CalFont.uiFont(s.family, size: s.size, weight: s.weight).lineHeight <= s.lineHeight, "\(s.size)")
        }
    }
}
