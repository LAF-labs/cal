import SwiftUI
import CoreText
import UIKit
import CalCore

/// Registers the bundled Pretendard variable font (Resources/Fonts/PretendardVariable.ttf, from the
/// official release at github.com/orioncactus/pretendard, SIL OFL 1.1, licence in OFL.txt) and, when
/// the app runs in Japanese, Pretendard JP (PretendardJPVariable.ttf, OFL-PretendardJP.txt). Call
/// once at launch; `CalFont` also calls it on first use, so previews and tests get the font too.
public enum CalFonts {
    private static var registered = false

    public static func register() {
        guard !registered else { return }
        registered = true
        for url in CalFont.bundledFontURLs where CalFont.isUsed(url) {
            // Fails harmlessly with "already registered" when a preview process registers twice.
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        CalFont.resetCache()
    }

    /// True when Pretendard is bundled and loads.
    public static var hasBrandFonts: Bool { CalFont.baseFont() != nil }
}

/// Kept from the two-family design (Display for headlines, Text for everything else). Both are
/// Pretendard now, for every language: the family only documents a style's role.
public enum CalFontFamily: Sendable {
    case display, text
}

/// One `Font` helper for the whole app: Pretendard (Latin, Hangul, digits, symbols) when bundled,
/// the system font otherwise.
///
/// The bundled file is a variable font (weight axis 45–930, default 400), so each weight is an
/// instance made with the `wght` axis rather than a separate file. Glyphs Pretendard lacks fall back
/// to the system font at the same weight, in the user's preferred languages' order.
///
/// CJK (owner, 2026-12-14): the app's language picks the font for kana and Han characters, so a
/// character shared by Japanese and Chinese gets that language's glyph form:
/// - Japanese: Pretendard JP as the base (Pretendard's Latin and Hangul, glyph for glyph, plus kana
///   and 7,138 kanji drawn to match), Hiragino Sans for anything rarer. Without the JP file:
///   Pretendard with Hiragino Sans first in the cascade.
/// - Simplified Chinese: Pretendard with PingFang SC first in the cascade; Traditional: PingFang TC
///   (PingFang HK in Hong Kong and Macau).
/// The base font's metrics set every line's height, so a line that mixes Latin and CJK keeps the
/// designed line height and one baseline in every language (`CJKFontTests`).
public enum CalFont {
    public static func font(_ family: CalFontFamily, size: CGFloat, weight: Font.Weight, tabular: Bool = false) -> Font {
        if let f = ctFont(family, size: size, weight: weight, tabular: tabular) { return Font(f) }
        let system = Font.system(size: size, weight: weight)
        return tabular ? system.monospacedDigit() : system
    }

    /// UIFont twin of `font`, for measuring line heights and widths.
    public static func uiFont(_ family: CalFontFamily, size: CGFloat, weight: Font.Weight, tabular: Bool = false) -> UIFont {
        if let f = ctFont(family, size: size, weight: weight, tabular: tabular) { return f as UIFont }
        let system = UIFont.systemFont(ofSize: size, weight: weight.uiWeight)
        return tabular ? UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight.uiWeight) : system
    }

    /// Family name of the bundled font.
    static let familyName = "Pretendard Variable"
    static let fileName = "PretendardVariable"
    /// Pretendard JP: Pretendard plus kana and kanji, used as the base only in Japanese.
    static let japaneseFamilyName = "Pretendard JP Variable"
    static let japaneseFileName = "PretendardJPVariable"

    static var bundledFontURLs: [URL] {
        let urls = ["ttf", "otf"].flatMap { ext in
            (Bundle.module.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? [])
                + (Bundle.module.urls(forResourcesWithExtension: ext, subdirectory: "Fonts") ?? [])
        }
        return Array(Set(urls)).sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// The language whose script decides the CJK fonts: the app's (the localization the system
    /// picked for it). Tests set it; `resetCache()` runs on change.
    public static var scriptLanguage: CalLanguage = CalLanguage(Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")) {
        didSet { if scriptLanguage != oldValue { resetCache() } }
    }

    /// Hong Kong and Macau read Traditional Chinese with Hong Kong glyph forms.
    static var hongKongRegion: Bool { ["HK", "MO"].contains(Locale.current.region?.identifier ?? "") }

    /// The system CJK family put first in the cascade for `scriptLanguage`, if any.
    static var cjkFamily: String? {
        switch scriptLanguage {
        case .japanese: "Hiragino Sans"
        case .chineseSimplified: "PingFang SC"
        case .chineseTraditional: hongKongRegion ? "PingFang HK" : "PingFang TC"
        default: nil
        }
    }

    /// Pretendard JP is only loaded (and registered) for Japanese.
    static func isUsed(_ url: URL) -> Bool {
        url.deletingPathExtension().lastPathComponent != japaneseFileName || scriptLanguage == .japanese
    }

    /// The `wght` axis value for a SwiftUI weight (Pretendard's named weights).
    static func axisValue(_ weight: Font.Weight) -> Int {
        switch weight {
        case .ultraLight: 200
        case .thin: 100
        case .light: 300
        case .medium: 500
        case .semibold: 600
        case .bold: 700
        case .heavy: 800
        case .black: 900
        default: 400
        }
    }

    private static let weightAxis = 0x7767_6874 // 'wght'
    // AAT number spacing → monospaced numbers; CoreText maps it to the OpenType `tnum` feature.
    private static let numberSpacingType = 6
    private static let monospacedNumbersSelector = 0

    private struct Key: Hashable {
        var size: CGFloat
        var weight: Int
        var tabular: Bool
    }

    private static var base: CTFont??
    private static var fonts: [Key: CTFont] = [:]

    /// The bundled font at its default instance, or nil when it isn't bundled. Made straight from
    /// the file (its default instance's PostScript name differs between OS versions), so it never
    /// depends on a name lookup.
    static func baseFont() -> CTFont? {
        if let known = base { return known }
        CalFonts.register()
        let found = (scriptLanguage == .japanese ? load(japaneseFileName, family: japaneseFamilyName) : nil)
            ?? load(fileName, family: familyName)
        base = .some(found)
        return found
    }

    private static func load(_ file: String, family: String) -> CTFont? {
        let url = bundledFontURLs.first { $0.deletingPathExtension().lastPathComponent == file }
        let descriptor = url.flatMap { (CTFontManagerCreateFontDescriptorsFromURL($0 as CFURL) as? [CTFontDescriptor])?.first }
        return descriptor.map { CTFontCreateWithFontDescriptor($0, 12, nil) }
            .flatMap { (CTFontCopyFamilyName($0) as String) == family ? $0 : nil }
    }

    static func ctFont(_ family: CalFontFamily, size: CGFloat, weight: Font.Weight, tabular: Bool = false) -> CTFont? {
        let key = Key(size: size, weight: axisValue(weight), tabular: tabular)
        if let cached = fonts[key] { return cached }
        guard let base = baseFont() else { return nil }
        let system = UIFont.systemFont(ofSize: size, weight: weight.uiWeight) as CTFont
        let cjk = cjkFamily.map { family in
            UIFontDescriptor(fontAttributes: [.family: family]).addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight.uiWeight]]) as CTFontDescriptor
        }
        let cascade = (cjk.map { [$0] } ?? []) + [CTFontCopyFontDescriptor(system)]
            + ((CTFontCopyDefaultCascadeListForLanguages(system, Locale.preferredLanguages as CFArray) as? [CTFontDescriptor]) ?? [])
        var attributes: [CFString: Any] = [
            kCTFontVariationAttribute: [weightAxis: key.weight],
            kCTFontCascadeListAttribute: cascade,
        ]
        if tabular {
            attributes[kCTFontFeatureSettingsAttribute] = [[
                kCTFontFeatureTypeIdentifierKey: numberSpacingType,
                kCTFontFeatureSelectorIdentifierKey: monospacedNumbersSelector,
            ]]
        }
        let descriptor = CTFontDescriptorCreateCopyWithAttributes(CTFontCopyFontDescriptor(base), attributes as CFDictionary)
        let font = CTFontCreateWithFontDescriptor(descriptor, size, nil)
        fonts[key] = font
        return font
    }

    static func resetCache() {
        base = nil
        fonts = [:]
    }
}

/// A named text style from the prototype: family, size, weight, line height, tracking.
public struct CalTextStyle: Hashable, Sendable {
    public var family: CalFontFamily
    public var size: CGFloat
    public var weight: Font.Weight
    public var lineHeight: CGFloat
    /// Letter spacing in em (CSS letter-spacing).
    public var trackingEm: CGFloat
    /// Tabular figures (times, dates, counts).
    public var tabular: Bool
    /// The system text style this one scales with under Dynamic Type.
    public var relativeTo: Font.TextStyle

    public init(_ family: CalFontFamily, size: CGFloat, weight: Font.Weight, lineHeight: CGFloat,
                trackingEm: CGFloat = 0, tabular: Bool = false, relativeTo: Font.TextStyle = .body) {
        self.family = family
        self.size = size
        self.weight = weight
        self.lineHeight = lineHeight
        self.trackingEm = trackingEm
        self.tabular = tabular
        self.relativeTo = relativeTo
    }

    /// This style at the given Dynamic Type size: size and line height scaled with
    /// `UIFontMetrics` for `relativeTo` (tracking follows, being in em). `.large` is the design size.
    /// `calFont(_:)` and `SentenceHeadline` apply this automatically.
    public func scaled(for typeSize: DynamicTypeSize) -> CalTextStyle {
        guard typeSize != .large else { return self }
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize))
        let metrics = UIFontMetrics(forTextStyle: relativeTo.uiTextStyle)
        var s = self
        s.size = metrics.scaledValue(for: size, compatibleWith: traits)
        s.lineHeight = metrics.scaledValue(for: lineHeight, compatibleWith: traits)
        return s
    }

    // Tracking for Pretendard, set so English and Korean lines keep the widths they had with Wix
    // Madefor (Latin) and Apple SD Gothic Neo (the old Hangul fallback). Pretendard's Latin runs
    // 2–3 % narrower than Wix Madefor and its Hangul 1 % wider than SD Gothic Neo, so each value sits
    // between the two languages' best matches: headline EN −0.013 / KO −0.028 → −0.02; body and
    // meta EN +0.014 / KO −0.006 → 0 (both within 1.5 %).

    /// Sentence headlines: Pretendard 28/36 semibold, −0.02 em.
    public static let headline = CalTextStyle(.display, size: 28, weight: .semibold, lineHeight: 36, trackingEm: -0.02, relativeTo: .title)
    /// Panel titles in the sheet ("January 2026", "All day"): Pretendard 20/26 semibold, −0.013 em.
    public static let title = CalTextStyle(.display, size: 20, weight: .semibold, lineHeight: 26, trackingEm: -0.013, relativeTo: .title3)
    /// Discard dialog title: Pretendard 22/28 semibold, −0.018 em.
    public static let title2 = CalTextStyle(.display, size: 22, weight: .semibold, lineHeight: 28, trackingEm: -0.018, relativeTo: .title2)
    /// Body copy and task titles: 16/22 medium.
    public static let body = CalTextStyle(.text, size: 16, weight: .medium, lineHeight: 22)
    /// Row titles, buttons: Text 16/22 semibold.
    public static let bodyStrong = CalTextStyle(.text, size: 16, weight: .semibold, lineHeight: 22)
    /// Toast, delete button: Text 15/20 medium.
    public static let callout = CalTextStyle(.text, size: 15, weight: .medium, lineHeight: 20, relativeTo: .callout)
    /// Meta lines, times, captions: Text 13/18 medium, tabular.
    public static let meta = CalTextStyle(.text, size: 13, weight: .medium, lineHeight: 18, tabular: true, relativeTo: .footnote)
    /// Chips, tab titles, section actions: Text 13/18 semibold.
    public static let metaStrong = CalTextStyle(.text, size: 13, weight: .semibold, lineHeight: 18, relativeTo: .footnote)

    /// The font at the design size (no Dynamic Type). Prefer `calFont(_:)` or `scaled(for:).font`.
    public var font: Font {
        CalFont.font(family, size: size, weight: weight, tabular: tabular)
    }

    public var tracking: CGFloat { trackingEm * size }

    /// Extra space between lines so wrapped text matches `lineHeight`.
    public var lineSpacing: CGFloat {
        max(0, lineHeight - CalFont.uiFont(family, size: size, weight: weight).lineHeight)
    }
}

extension View {
    /// Applies a prototype text style: font, tracking and line height (including the half-leading
    /// above the first and below the last line, like CSS), scaled for the current Dynamic Type size.
    public func calFont(_ style: CalTextStyle) -> some View {
        modifier(CalFontModifier(style: style))
    }
}

private struct CalFontModifier: ViewModifier {
    let style: CalTextStyle
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        let style = style.scaled(for: typeSize)
        let spacing = style.lineSpacing
        content
            .font(style.font)
            .tracking(style.tracking)
            .lineSpacing(spacing)
            .padding(.vertical, spacing / 2)
    }
}

extension Font.TextStyle {
    var uiTextStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}

extension Font.Weight {
    var uiWeight: UIFont.Weight {
        switch self {
        case .ultraLight: .ultraLight
        case .thin: .thin
        case .light: .light
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        case .black: .black
        default: .regular
        }
    }
}

#Preview("Type") {
    VStack(alignment: .leading, spacing: 12) {
        Text("Good morning, Noor.").calFont(.headline)
        Text("January 2026").calFont(.title)
        Text("Reply to Mateo’s email").calFont(.body)
        Text("Design review").calFont(.bodyStrong)
        Text("9:00 – 9:45 · 17 min left").calFont(.meta).foregroundStyle(CalColor.text2)
        Text("Move all to today").calFont(.metaStrong).foregroundStyle(CalColor.sun)
        Text(CalFonts.hasBrandFonts ? "Pretendard bundled · 프리텐다드" : "System font fallback")
            .calFont(.meta).foregroundStyle(CalColor.text3)
    }
    .foregroundStyle(CalColor.text)
    .padding(20)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(CalColor.bg)
}
