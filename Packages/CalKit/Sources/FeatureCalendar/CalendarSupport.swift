import SwiftUI
import UIKit
import CalCore
import CalDesign

// MARK: - Motion

enum CalendarMotion {
    /// The prototype's ease, cubic-bezier(.22, .78, .19, 1).
    static let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.22, y: 0.78),
                                        endControlPoint: UnitPoint(x: 0.19, y: 1))
    /// Selection disc slide (0.31 s).
    static let select = Animation.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.31)
    /// Month picker in/out (0.22 s).
    static let picker = Animation.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.22)
    /// Month slide distance and length.
    static let slideDistance: CGFloat = 24
    static let slideDuration: TimeInterval = 0.26
}

// MARK: - Dynamic Type

extension DynamicTypeSize {
    /// How much the body text style grows at this size (1 at `.large`).
    var calScale: CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(self))
        return UIFontMetrics(forTextStyle: .body).scaledValue(for: 100, compatibleWith: traits) / 100
    }
}

/// Plain row press: dims the text like the prototype (`.row:active .tx {opacity:.7}`).
struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Glass

extension EnvironmentValues {
    /// Snapshot tests set this: `ImageRenderer` can't draw Liquid Glass, so the bar and picker
    /// draw the prototype's flat fill (`CalendarSurface.glass` at 94 %) instead.
    @Entry var calendarFlatGlass = false
}

enum CalendarSurface {
    /// The bar/picker surface: halfway between card and raised grey. ≈ rgb(40,40,44) in dark
    /// (the prototype's), a warm near-white in light.
    static let glass = CalColor.mix(CalColor.bg2, 0.5, over: CalColor.bg3)
}

/// Liquid Glass in `shape`, or the flat prototype fill when `calendarFlatGlass` is set.
struct CalendarGlass<S: Shape>: ViewModifier {
    var shape: S
    var glass: Glass
    @Environment(\.calendarFlatGlass) private var flat

    func body(content: Content) -> some View {
        if flat {
            content.background(shape.fill(CalendarSurface.glass.opacity(0.94)))
        } else {
            content.glassEffect(glass, in: shape)
        }
    }
}
