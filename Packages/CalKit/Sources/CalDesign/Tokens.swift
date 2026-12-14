import SwiftUI
import UIKit
import CalCore

// Tokens from the prototype CSS (`:root` + the v2 overrides) for dark, and the daylight version of
// the same idea for light (docs/light-mode.md has the table and contrast ratios). Every token is a
// dynamic colour: it resolves against the view's colour scheme, so `.preferredColorScheme` /
// `\.colorScheme` switch the whole UI. Never resolve them once and cache the result.

public enum CalColor {
    /// Behind everything. Dark #0A0A0B · light #E8E6E0.
    public static let bg6 = Color(light: 0xE8E6E0, dark: 0x0A0A0B)
    /// Screen background (the ground). Dark #18181A · light warm off-white #F4F2ED.
    public static let bg = Color(light: 0xF4F2ED, dark: 0x18181A)
    /// Cards. Dark #212124 · light white.
    public static let bg3 = Color(light: 0xFFFFFF, dark: 0x212124)
    /// Raised fills (selected day, sheet chips, circle buttons). Dark #2C2C30 · light #ECEAE4.
    public static let bg2 = Color(light: 0xECEAE4, dark: 0x2C2C30)
    /// "On" fills. Dark #3B3B40 · light #E2DFD8.
    public static let bg4 = Color(light: 0xE2DFD8, dark: 0x3B3B40)
    /// Hairline fills. Dark white 6 % · light black 5 %.
    public static let bg5 = Color(light: .black.opacity(0.05), dark: .white.opacity(0.06))

    /// Primary text. Dark #F4F3EF · light #19191B.
    public static let text = Color(light: 0x19191B, dark: 0xF4F3EF)
    /// Secondary text. Dark #9D9DA4 · light #55555C.
    public static let text2 = Color(light: 0x55555C, dark: 0x9D9DA4)
    /// Tertiary text and meta. Dark #85858C · light #5E5E65.
    public static let text3 = Color(light: 0x5E5E65, dark: 0x85858C)
    /// The grey words in sentence headlines. Dark #7C7C83 · light #66666D.
    public static let textMuted = Color(light: 0x66666D, dark: 0x7C7C83)
    /// #19191B in both schemes: ink on the sun fill and on light tints (done caps).
    public static let ink = Color(hex: 0x19191B)
    /// Glyphs on a solid category colour (task ring check, swipe "done" circle, the "now" cap).
    /// Dark: ink on the pastel colours · light: white on the deeper colours.
    public static let onCategory = Color(light: 0xFFFFFF, dark: 0x19191B)

    /// The accent as a stroke or text: today rings, the now line, "Move all to today", Undo.
    /// Dark #F5D36C · light deep amber #8A5B00 (5.3:1 on the ground).
    public static let sun = Color(light: 0x8A5B00, dark: 0xF5D36C)
    /// The accent as a fill under an ink glyph: + button, ✓ save, switches, selected dots.
    /// Dark #F5D36C · light #F5C844 (a touch richer so it holds on white).
    public static let sunFill = Color(light: 0xF5C844, dark: 0xF5D36C)
    /// Today's soft light in the top-left corner (`ScreenBackground(glow:)`).
    public static let sunGlow = Color(light: Color(hex: 0xF5C844, opacity: 0.22), dark: Color(hex: 0xF5D36C, opacity: 0.12))

    public static let blue = Color(light: 0x3B73DB, dark: 0x80ABF7)
    public static let coral = Color(light: 0xCF4E37, dark: 0xF3937F)
    public static let green = Color(light: 0x1D8551, dark: 0x7FD19E)
    public static let lilac = Color(light: 0x8660DA, dark: 0xB79DF3)
    public static let teal = Color(light: 0x108389, dark: 0x6FCFD0)
    public static let pink = Color(light: 0xC44283, dark: 0xF29BC4)
    public static let amber = Color(light: 0xA46C08, dark: 0xF2BC6B)
    public static let slate = Color(light: 0x687186, dark: 0xA3A9B8)
    /// Text for overdue / late labels ("Overdue", "Yesterday"). Category colours are graphics, not
    /// text, in light mode (≈4:1); this is coral deepened to pass AA. Dark #F3937F · light #B03F2A.
    public static let late = Color(light: 0xB03F2A, dark: 0xF3937F)
    /// Destructive. Dark #FF6B61 · light #C42E26.
    public static let danger = Color(light: 0xC42E26, dark: 0xFF6B61)
    /// Glyphs on a `danger` fill (swipe Delete). Light white (5.6:1) · dark ink (6.4:1).
    public static let onDanger = Color(light: 0xFFFFFF, dark: 0x19191B)
    /// Text on a `danger` 14 % tint over `bg` (Hold to delete). Light #A8241D (≥ 5:1) · dark = danger.
    public static let dangerText = Color(light: 0xA8241D, dark: 0xFF6B61)
    /// Glass tint of the + button: #FFDA69 at 87 %, both schemes (ink glyph on top).
    public static let addTint = Color(hex: 0xFFDA69, opacity: 0.87)
    /// The toast pill: #303035 in both schemes (a dark snackbar over daylight screens too).
    public static let toastFill = Color(hex: 0x303035)

    /// The selected tab's pill inside the glass island. Dark white 10.5 % · light black 6 %.
    public static let glassPill = Color(light: .black.opacity(0.06), dark: .white.opacity(0.105))
    /// Extra tint on corner glass buttons. Dark white 6 % · light white 30 %.
    public static let glassTint = Color(light: .white.opacity(0.3), dark: .white.opacity(0.06))
    /// Top edge highlight of cards (dark) / card hairline (light).
    public static let cardEdge = Color(light: .black.opacity(0.045), dark: .white.opacity(0.05))
    /// Soft card lift in light mode; clear in dark.
    public static let cardShadow = Color(light: .black.opacity(0.04), dark: .clear)
    /// Pressed row highlight. Dark white 4 % · light black 4 %.
    public static let pressed = Color(light: .black.opacity(0.04), dark: .white.opacity(0.04))

    /// `color-mix(in srgb, color p%, base)`, as the prototype tints caps and pickers.
    /// Dynamic: both colours are resolved for the current scheme before mixing.
    public static func mix(_ color: Color, _ fraction: Double, over base: Color = bg3) -> Color {
        Color(uiColor: DynamicColor.mix(UIColor(color), UIColor(base), fraction: CGFloat(fraction)))
    }
}

extension CategoryColor {
    public var color: Color {
        switch self {
        case .blue: CalColor.blue
        case .coral: CalColor.coral
        case .lilac: CalColor.lilac
        case .green: CalColor.green
        case .teal: CalColor.teal
        case .pink: CalColor.pink
        case .amber: CalColor.amber
        case .slate: CalColor.slate
        }
    }
}

extension CalCategory {
    public var color: Color { colorToken.color }
}

extension Color {
    /// A colour that follows the colour scheme (resolved from the view's environment / trait collection).
    public init(light: Color, dark: Color) {
        self.init(uiColor: DynamicColor.scheme(light: UIColor(light), dark: UIColor(dark)))
    }

    /// `Color(light: 0xF4F2ED, dark: 0x18181A)`.
    public init(light: UInt32, dark: UInt32) {
        self.init(light: Color(hex: light), dark: Color(hex: dark))
    }

    /// 0xRRGGBB in sRGB.
    public init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

public enum CalRadius {
    public static let card: CGFloat = 28
    public static let sheet: CGFloat = 48
    /// Chips are 36 pt tall capsules.
    public static let chip: CGFloat = 18
    public static let row: CGFloat = 14
}

public enum CalMetrics {
    /// Side gutter of every screen.
    public static let gutter: CGFloat = 20
    /// Circle buttons and minimum hit targets.
    public static let circle: CGFloat = 44
    public static let chipHeight: CGFloat = 36
    /// Task rows (Tasks screen, Calendar agenda). Today's task card uses 50.
    public static let taskRow: CGFloat = 52
    /// Event rows in the Calendar agenda.
    public static let eventRow: CGFloat = 64
    /// Tab island and + button.
    public static let islandHeight: CGFloat = 58
    /// Distance of the island and + button from the bottom screen edge.
    public static let islandBottom: CGFloat = 26
    /// Gap between the island and the + button.
    public static let islandGap: CGFloat = 12
    /// Bottom content inset so scroll content clears the island (prototype: 118).
    public static let scrollBottomInset: CGFloat = 118
    /// Toast distance from the bottom screen edge (above the island).
    public static let toastBottom: CGFloat = 96
    /// Space between the content's top and the first headline line (prototype: 62 pt from the screen top).
    public static let headlineTop: CGFloat = 62
}

/// Builders for trait-dynamic `UIColor`s. They are `nonisolated` on purpose: SwiftUI resolves dynamic
/// colours on its async render thread (com.apple.SwiftUI.AsyncRenderer) during animations, so a provider
/// closure must not inherit this module's default MainActor isolation, or Swift's runtime isolation check
/// traps ("Block was expected to execute on queue com.apple.main-thread"). Keep these closures free of
/// actor-isolated state; they only touch Sendable `UIColor`s.
enum DynamicColor {
    /// `dark` under a dark trait collection, otherwise `light`.
    nonisolated static func scheme(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { @Sendable traits in traits.userInterfaceStyle == .dark ? dark : light }
    }

    /// `color-mix(in srgb, a f, b)` with both colours resolved for the same traits.
    nonisolated static func mix(_ a: UIColor, _ b: UIColor, fraction f: CGFloat) -> UIColor {
        UIColor { @Sendable traits in
            var (ar, ag, ab, aa): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
            var (br, bgr, bb, ba): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
            a.resolvedColor(with: traits).getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
            b.resolvedColor(with: traits).getRed(&br, green: &bgr, blue: &bb, alpha: &ba)
            return UIColor(red: ar * f + br * (1 - f), green: ag * f + bgr * (1 - f),
                           blue: ab * f + bb * (1 - f), alpha: 1)
        }
    }
}
