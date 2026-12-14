import SwiftUI
import Testing
import CalCore
@testable import CalDesign

/// Every token follows the colour scheme, and the contrast promises in docs/light-mode.md hold.
@Suite struct AppearanceTests {
    static func env(_ scheme: ColorScheme) -> EnvironmentValues {
        var env = EnvironmentValues()
        env.colorScheme = scheme
        return env
    }

    /// The colour as 0xRRGGBB (gamma-encoded sRGB, alpha ignored) for `scheme`.
    static func hex(_ color: Color, _ scheme: ColorScheme) -> UInt32 {
        let cg = color.resolve(in: env(scheme)).cgColor
        let srgb = cg.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)!
        let c = srgb.components!
        func byte(_ v: CGFloat) -> UInt32 { UInt32((max(0, min(1, v)) * 255).rounded()) }
        return byte(c[0]) << 16 | byte(c[1]) << 8 | byte(c[2])
    }

    /// WCAG 2 relative luminance of a resolved colour (alpha ignored).
    static func luminance(_ color: Color, _ scheme: ColorScheme) -> Double {
        let v = hex(color, scheme)
        func ch(_ s: UInt32) -> Double {
            let c = Double(s) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * ch(v >> 16 & 0xFF) + 0.7152 * ch(v >> 8 & 0xFF) + 0.0722 * ch(v & 0xFF)
    }

    static func contrast(_ a: Color, _ b: Color, _ scheme: ColorScheme) -> Double {
        let la = luminance(a, scheme), lb = luminance(b, scheme)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    @Test func tokensResolvePerScheme() {
        #expect(Self.hex(CalColor.bg, .dark) == 0x18181A)
        #expect(Self.hex(CalColor.bg, .light) == 0xF4F2ED)
        #expect(Self.hex(CalColor.bg3, .light) == 0xFFFFFF)
        #expect(Self.hex(CalColor.text, .dark) == 0xF4F3EF)
        #expect(Self.hex(CalColor.text, .light) == 0x19191B)
        #expect(Self.hex(CalColor.sun, .dark) == 0xF5D36C)
        #expect(Self.hex(CalColor.sun, .light) == 0x8A5B00)
        #expect(Self.hex(CalColor.sunFill, .light) == 0xF5C844)
        #expect(Self.hex(CalColor.blue, .light) == 0x3B73DB)
        #expect(Self.hex(CategoryColor.coral.color, .dark) == 0xF3937F)
        #expect(Self.hex(CalColor.ink, .light) == Self.hex(CalColor.ink, .dark))
    }

    @Test func mixFollowsTheScheme() {
        let tint = CalColor.mix(CalColor.blue, 0.22)
        #expect(Self.hex(tint, .dark) == 0x363F52)
        #expect(Self.hex(tint, .light) == 0xD4E0F7)
    }

    @Test func greysPassAAOnGroundCardAndRaisedFills() {
        for scheme in [ColorScheme.dark, .light] {
            for (name, grey) in [("text", CalColor.text), ("text2", CalColor.text2), ("text3", CalColor.text3)] {
                #expect(Self.contrast(grey, CalColor.bg, scheme) >= 4.5, "\(name) on bg, \(scheme)")
                #expect(Self.contrast(grey, CalColor.bg3, scheme) >= 4.5 || (scheme == .dark && name == "text3"),
                        "\(name) on card, \(scheme)")
            }
        }
        // Light mode: every grey passes on ground, card and both raised fills.
        for grey in [CalColor.text, CalColor.text2, CalColor.text3, CalColor.textMuted, CalColor.sun] {
            for surface in [CalColor.bg, CalColor.bg3, CalColor.bg2] {
                #expect(Self.contrast(grey, surface, .light) >= 4.5)
            }
        }
        #expect(Self.contrast(CalColor.text3, CalColor.bg4, .light) >= 4.5)
    }

    @Test func lightCategoryColoursReadOnWhiteAndCarryWhiteGlyphs() {
        for category in CategoryColor.allCases {
            let c = category.color
            #expect(Self.contrast(c, CalColor.bg, .light) >= 3.5, "\(category) on ground")
            #expect(Self.contrast(c, CalColor.bg3, .light) >= 3.5, "\(category) on card")
            #expect(Self.contrast(c, CalColor.mix(c, 0.22), .light) >= 3, "\(category) icon on its tint")
            #expect(Self.contrast(CalColor.onCategory, c, .light) >= 3.5, "white glyph on \(category)")
            #expect(Self.contrast(CalColor.onCategory, c, .dark) >= 4.5, "ink glyph on \(category) (dark)")
        }
        #expect(Self.contrast(CalColor.ink, CalColor.sunFill, .light) >= 10)
        #expect(Self.contrast(CalColor.danger, CalColor.bg, .light) >= 4.5)
        for surface in [CalColor.bg, CalColor.bg3, CalColor.bg2] {
            #expect(Self.contrast(CalColor.late, surface, .light) >= 4.5)
        }
    }

    /// SwiftUI resolves dynamic colours on its async render thread during animations; the providers
    /// must not be MainActor-isolated (that trapped in the icon sheet → ✓ dismiss animation).
    @Test func dynamicColoursResolveOffTheMainThread() async {
        let colours = [UIColor(CalColor.bg), UIColor(CalColor.mix(CalColor.blue, 0.22)), UIColor(CalColor.sun)]
        let reds: [CGFloat] = await Task.detached {
            #expect(pthread_main_np() == 0)   // not the main thread (Thread.isMainThread is unavailable in async code)
            let dark = UITraitCollection(userInterfaceStyle: .dark)
            return colours.map { colour in
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                colour.resolvedColor(with: dark).getRed(&r, green: &g, blue: &b, alpha: &a)
                return r
            }
        }.value
        #expect(abs(reds[0] - 0x18 / 255.0) < 0.01)   // dark ground
        #expect(abs(reds[1] - 0x36 / 255.0) < 0.01)   // blue 22 % over the dark card
        #expect(abs(reds[2] - 0xF5 / 255.0) < 0.01)   // dark sun
    }

    @Test func appearancePrefMapsToColorScheme() {
        #expect(Appearance.system.colorScheme == nil)
        #expect(Appearance.light.colorScheme == .light)
        #expect(Appearance.dark.colorScheme == .dark)
        #expect(Prefs().appearance == .system)
    }
}

/// SwiftUI's async renderer builds a headline's ForEach items off the main thread while Calendar's
/// day sentence animates (a main-actor item closure trapped there in the UI smoke run). The items
/// come from `SentenceCell.make`, a nonisolated function over plain data: build them off-main.
struct SentenceHeadlineIsolationTests {
    @MainActor @Test func headlineItemsBuildOffTheMainThread() async {
        let tokens: [SentenceToken] = [.words("Tuesday has"), .phrase([.beads([]), .words("2 events")]),
                                       .custom(id: "x"), .lineBreak, .words("and 1 task.", .muted)]
        let custom = SentenceCustomViews(["x": AnyView(EmptyView())])
        let models = SentenceCell.models(SentenceUnit.flatten(tokens), style: .headline, space: 8,
                                         custom: custom, inLayout: true)
        let ids: [String] = await Task.detached {
            #expect(pthread_main_np() == 0)
            return models.map(SentenceCell.make).map(\.id)
        }.value
        #expect(ids == models.map(\.id))
        #expect(models.map(\.gap) == [8, 8, 8, 8, 0, 8, 8, 8])
    }

    /// The same for BeadRow (it trapped next, inside the Calendar day sentence).
    @MainActor @Test func beadItemsBuildOffTheMainThread() async {
        let marks = [BeadMark(id: "a", color: CalColor.coral, kind: .bar(length: 5)),
                     BeadMark(id: "b", color: CalColor.blue, kind: .ring(filled: true))]
        let models = marks.map { BeadCell.Model(mark: $0, scale: .headline) }
        let ids: [String] = await Task.detached {
            #expect(pthread_main_np() == 0)
            return models.map(BeadCell.make).map(\.model.id)
        }.value
        #expect(ids == ["a", "b"])
    }
}
