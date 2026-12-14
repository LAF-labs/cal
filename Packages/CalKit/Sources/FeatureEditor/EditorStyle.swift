import SwiftUI
import UIKit
import CalCore
import CalDesign

/// Fills used on the sheet's glass (the prototype's translucent whites over the frosted sheet
/// in dark; soft greys over the daylight glass in light).
enum EditorFill {
    /// Chips, time fields, alert and category buttons. White on the daylight glass (bg2 there is the
    /// same grey as the glass and the chips vanish); bg2 on the dark glass. The icon sheet sits on the
    /// opaque system sheet, so it uses bg2 directly.
    static let raised = Color(light: CalColor.bg3, dark: CalColor.bg2)
    /// Behind the content when the sheet is capped at full height: iOS draws a capped sheet opaque
    /// (white in light) instead of glass, and the white chips vanish on it (iPhone SE with the
    /// keyboard up). This puts back the daylight glass grey; dark keeps the system sheet.
    static let cappedSheetBacking = Color(light: CalColor.bg2, dark: .clear)
    /// Selected chip / option.
    static let on = Color(light: .black.opacity(0.10), dark: .white.opacity(0.18))
    /// Selected day.
    static let day = Color(light: .black.opacity(0.12), dark: .white.opacity(0.2))
    /// The day-track well and the segmented control’s track.
    static let well = Color(light: .black.opacity(0.05), dark: .black.opacity(0.32))
    /// Top edge of the segmented control's thumb.
    static let thumbEdge = CalColor.cardEdge
    /// Switch knob shadow.
    static let knobShadow = Color(light: .black.opacity(0.12), dark: .black.opacity(0.3))
    /// The 18 % category tint behind an icon in its colour (icon rows, icon sheet).
    static func tint(_ color: Color) -> Color { CalColor.mix(color, 0.18, over: CalColor.bg2) }
}

extension EnvironmentValues {
    /// Snapshot tests render with `ImageRenderer`, which can't draw UIKit-backed controls
    /// (text fields, switches, scroll views). When true the sheet draws static stand-ins.
    @Entry var editorStaticRender = false
}

// MARK: - Dynamic Type

/// `CalTextStyle` scaled with Dynamic Type (CalFont sizes are fixed), capped so the big
/// pickers stay usable. Line height scales with the size.
struct EditorFontModifier: ViewModifier {
    let style: CalTextStyle
    var maxScale: CGFloat = 1.6
    /// Pads the line spacing above and below (off when applied once to a stack of fixed-height rows).
    var padded = true
    @Environment(\.dynamicTypeSize) private var dynamicType

    func body(content: Content) -> some View {
        let scale = min(maxScale, EditorScale.factor(dynamicType))
        let size = (style.size * scale).rounded()
        let line = (style.lineHeight * scale).rounded()
        let ui = CalFont.uiFont(style.family, size: size, weight: style.weight)
        let spacing = max(0, line - ui.lineHeight)
        content
            .font(CalFont.font(style.family, size: size, weight: style.weight, tabular: style.tabular))
            .tracking(style.trackingEm * size)
            .lineSpacing(spacing)
            .padding(.vertical, padded ? spacing / 2 : 0)
    }
}

enum EditorScale {
    /// Factors already worked out (every text on the sheet asks, on every body run).
    private static var factors: [DynamicTypeSize: CGFloat] = [:]

    static func factor(_ size: DynamicTypeSize) -> CGFloat {
        if let known = factors[size] { return known }
        let value = computeFactor(size)
        factors[size] = value
        return value
    }

    private static func computeFactor(_ size: DynamicTypeSize) -> CGFloat {
        let category: UIContentSizeCategory = switch size {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        @unknown default: .large
        }
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        return UIFontMetrics(forTextStyle: .body).scaledValue(for: 100, compatibleWith: traits) / 100
    }
}

extension View {
    func editorFont(_ style: CalTextStyle, maxScale: CGFloat = 1.6, padded: Bool = true) -> some View {
        modifier(EditorFontModifier(style: style, maxScale: maxScale, padded: padded))
    }
}

extension CalTextStyle {
    /// Time fields: Text 28/32 semibold, tabular.
    static let timeField = CalTextStyle(.text, size: 28, weight: .semibold, lineHeight: 32, tabular: true)
    /// Wheel rows: Text 26/42 semibold, tabular.
    static let wheel = CalTextStyle(.text, size: 26, weight: .semibold, lineHeight: 42, tabular: true)
    /// Day numbers: Text 18 semibold, tabular.
    static let dayNumber = CalTextStyle(.text, size: 18, weight: .semibold, lineHeight: 22, tabular: true)
    /// Weekday letters: Text 12/18 medium.
    static let weekday = CalTextStyle(.text, size: 12, weight: .medium, lineHeight: 18)
    /// Option buttons: Text 15/20 semibold.
    static let option = CalTextStyle(.text, size: 15, weight: .semibold, lineHeight: 20)
    /// "+1 day": Text 11/18 bold.
    static let badge = CalTextStyle(.text, size: 11, weight: .bold, lineHeight: 18)
    /// Duration between the time fields: Text 12/16 semibold.
    static let duration = CalTextStyle(.text, size: 12, weight: .semibold, lineHeight: 16, tabular: true)
}

/// Motion that respects Reduce Motion: panels and prompts cross-fade instead of sliding,
/// badges fade instead of growing.
enum EditorMotion {
    static func panel(_ reduce: Bool) -> AnyTransition {
        reduce ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(y: 6)), removal: .opacity)
    }
    static func prompt(_ reduce: Bool) -> AnyTransition {
        reduce ? .opacity : .opacity.combined(with: .offset(y: 6))
    }
    static func badge(_ reduce: Bool) -> AnyTransition {
        reduce ? .opacity : .scale.combined(with: .opacity)
    }
}

/// Small, fixed-scale press feedback for whole-row buttons.
struct EditorPressStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The sheet's switch: native (sun when on) in the app, drawn in snapshots.
struct EditorSwitch: View {
    let title: String
    @Binding var isOn: Bool
    @Environment(\.editorStaticRender) private var staticRender

    var body: some View {
        if staticRender {
            Capsule().fill(isOn ? CalColor.sunFill : CalColor.bg4)
                .frame(width: 51, height: 31)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle().fill(Color.white).frame(width: 27, height: 27).padding(2)
                        .shadow(color: EditorFill.knobShadow, radius: 3, y: 2)
                }
                .accessibilityLabel(title)
        } else {
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.calSwitch)
        }
    }
}
