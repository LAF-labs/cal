import SwiftUI
import CalCore

// MARK: - Press style

/// Default press feedback for custom buttons: slight shrink and dim, springy release.
public struct CalPressStyle: ButtonStyle {
    public var scale: CGFloat

    public init(scale: CGFloat = 0.96) { self.scale = scale }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(.spring(duration: 0.22, bounce: 0.2), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == CalPressStyle {
    public static var calPress: CalPressStyle { CalPressStyle() }
}

// MARK: - Card

/// The rounded card surface (#212124 dark, white light; radius 28) that holds schedules, task lists and settings groups.
public struct Card<Content: View>: View {
    public var padding: EdgeInsets
    @ViewBuilder public var content: Content

    public init(padding: EdgeInsets = EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20),
                @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()
    }
}

extension View {
    /// Card fill and radius, plus the faint top highlight (dark) or a hairline and soft lift (light).
    public func cardBackground(_ color: Color = CalColor.bg3, radius: CGFloat = CalRadius.card) -> some View {
        modifier(CardBackground(color: color, radius: radius))
    }
}

private struct CardBackground: ViewModifier {
    var color: Color
    var radius: CGFloat
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.background {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            // The lift is light-only (`cardShadow` is clear in dark); skipping the modifier there
            // saves an offscreen blur per card while scrolling.
            shape
                .fill(color)
                .shadow(color: scheme == .dark ? .clear : CalColor.cardShadow, radius: scheme == .dark ? 0 : 10, y: scheme == .dark ? 0 : 2)
                .overlay {
                    if scheme == .dark {
                        shape.strokeBorder(
                            LinearGradient(colors: [CalColor.cardEdge, .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.08)),
                            lineWidth: 1)
                    } else {
                        shape.strokeBorder(CalColor.cardEdge, lineWidth: 0.5)
                    }
                }
        }
    }
}

// MARK: - Chip

/// 36 pt capsule with an optional icon or colour dot.
public struct Chip: View {
    public enum Style: Sendable {
        /// Category filters on the Tasks screen: #212124, on → #3B3B40, text #9D9DA4 → #F4F3EF.
        case filter
        /// Property chips in the item sheet: #2C2C30 with primary text, on → white 18 % (light: black 10 %).
        case prop
        /// All-day event chips on Today: #2C2C30, primary text.
        case solid
    }

    public var title: String
    public var icon: String?
    public var dot: Color?
    public var isOn: Bool
    public var isMuted: Bool
    public var style: Style

    public init(_ title: String, icon: String? = nil, dot: Color? = nil, isOn: Bool = false,
                isMuted: Bool = false, style: Style = .filter) {
        self.title = title
        self.icon = icon
        self.dot = dot
        self.isOn = isOn
        self.isMuted = isMuted
        self.style = style
    }

    public var body: some View {
        HStack(spacing: 8) {
            if let icon {
                CalIcon(icon, size: 16).foregroundStyle(isOn ? CalColor.text : CalColor.text2)
            }
            if let dot {
                Circle().fill(dot).frame(width: 8, height: 8).padding(.horizontal, 4)
            }
            Text(title)
                .calFont(.metaStrong)
                .lineLimit(1)
                .foregroundStyle(textColor)
        }
        .padding(.leading, icon == nil && dot == nil ? 16 : 12)
        .padding(.trailing, icon == nil && dot == nil ? 16 : 14)
        .frame(minHeight: CalMetrics.chipHeight)
        .background(Capsule().fill(fill))
        .contentShape(Capsule())
        .animation(.easeOut(duration: 0.2), value: isOn)
    }

    private var fill: Color {
        switch style {
        case .filter: isOn ? CalColor.bg4 : CalColor.bg3
        case .prop: isOn ? Self.propOn : CalColor.bg2
        case .solid: CalColor.bg2
        }
    }

    private static let propOn = Color(light: .black.opacity(0.1), dark: .white.opacity(0.18))

    private var textColor: Color {
        if isMuted { return CalColor.text2 }
        switch style {
        case .filter: return isOn ? CalColor.text : CalColor.text2
        case .prop, .solid: return CalColor.text
        }
    }
}

// MARK: - Circle button

/// 44 pt round button: neutral (#2C2C30, close/back) or `go` (sun fill, save).
public struct CircleButton: View {
    public enum Style: Sendable { case neutral, go }

    public var icon: String
    public var style: Style
    public var label: String
    public var action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    public init(_ icon: String, style: Style = .neutral, label: String, action: @escaping () -> Void) {
        self.icon = icon
        self.style = style
        self.label = label
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            CalIcon(icon, size: 20, stroke: style == .go ? 2.0 : 1.67)
                .foregroundStyle(style == .go ? CalColor.ink : CalColor.text2)
                .frame(width: CalMetrics.circle, height: CalMetrics.circle)
                .background(Circle().fill(style == .go ? CalColor.sunFill : CalColor.bg2))
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(Circle())
        }
        .buttonStyle(.calPress)
        .accessibilityLabel(label)
    }
}

// MARK: - Category cap

/// An item icon in its category's tinted capsule (40×40 in rows; taller on the Today timeline).
public struct CategoryCap: View {
    public enum State: Hashable, Sendable {
        case idle
        /// Event is over: half-tint fill, ink icon (both schemes).
        case done
        /// Event in progress: solid colour down to `progress` (0…1), tint below; the icon is
        /// `onCategory` (ink in dark, white in light) while it sits on the solid part.
        case now(progress: Double)
    }

    public var icon: String
    public var color: Color
    public var width: CGFloat
    public var height: CGFloat
    public var iconSize: CGFloat
    public var state: State

    public init(icon: String, color: Color, width: CGFloat = 40, height: CGFloat = 40,
                iconSize: CGFloat = 20, state: State = .idle) {
        self.icon = icon
        self.color = color
        self.width = width
        self.height = height
        self.iconSize = iconSize
        self.state = state
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: width / 2, style: .continuous)
        CalIcon(icon, size: iconSize, stroke: 1.9 * iconSize / 24)
            .foregroundStyle(iconColor)
            .padding(.top, (width - iconSize) / 2)
            .frame(width: width, height: max(height, width), alignment: .top)
            .background { shape.fill(fill) }
            .clipShape(shape)
    }

    private var iconColor: Color {
        switch state {
        case .idle: color
        case .done: CalColor.ink
        case .now(let progress):
            // The icon's centre sits at width/2 from the top; once the solid part covers it use the
            // glyph colour for solid fills, otherwise the tint is light (light mode) → ink.
            progress * max(height, width) >= width / 2 ? CalColor.onCategory : CalColor.ink
        }
    }

    private var fill: AnyShapeStyle {
        switch state {
        case .idle:
            AnyShapeStyle(CalColor.mix(color, 0.22))
        case .done:
            AnyShapeStyle(CalColor.mix(color, 0.5))
        case .now(let progress):
            AnyShapeStyle(LinearGradient(
                stops: [
                    .init(color: color, location: 0),
                    .init(color: color, location: progress),
                    .init(color: CalColor.mix(color, 0.24), location: progress),
                    .init(color: CalColor.mix(color, 0.24), location: 1),
                ],
                startPoint: .top, endPoint: .bottom))
        }
    }
}

// MARK: - Task ring

/// The 22 pt completion ring with an animated check. Put it in a 44 pt hit area (`TaskRingButton`).
public struct TaskRing: View {
    public var color: Color
    public var isDone: Bool

    public init(color: Color, isDone: Bool) {
        self.color = color
        self.isDone = isDone
    }

    public var body: some View {
        ZStack {
            Circle().fill(isDone ? color : .clear)
            Circle().strokeBorder(color, lineWidth: 2)
            CalIconShape("check")
                .trim(from: 0, to: isDone ? 1 : 0)
                .stroke(CalColor.onCategory, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                .frame(width: 14, height: 14)
                .opacity(isDone ? 1 : 0)
        }
        .frame(width: 22, height: 22)
        .animation(.timingCurve(0.3, 0.8, 0.35, 1, duration: 0.25), value: isDone)
    }
}

/// `TaskRing` in a 44×44 target, exposed to VoiceOver as a checkbox-like toggle.
public struct TaskRingButton: View {
    public var color: Color
    public var isDone: Bool
    public var title: String
    public var action: () -> Void

    public init(color: Color, isDone: Bool, title: String, action: @escaping () -> Void) {
        self.color = color
        self.isDone = isDone
        self.title = title
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            TaskRing(color: color, isDone: isDone)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(CalPressStyle(scale: 0.88))
        .accessibilityLabel(title)
        // The label ("Mark done: …" / "Mark not done: …") and the Selected trait carry the state;
        // a "✓" value was read aloud as "check mark".
        .accessibilityAddTraits(isDone ? [.isButton, .isSelected] : .isButton)
    }
}

/// The stroked outline of an icon as a `Shape` (for trims and custom strokes).
nonisolated public struct CalIconShape: Shape {
    public var name: String

    public init(_ name: String) { self.name = name }

    nonisolated public func path(in rect: CGRect) -> Path {
        let geometry = IconGeometry.named(name)
        let s = min(rect.width, rect.height) / IconGeometry.designSize
        let t = CGAffineTransform(translationX: rect.midX - 12 * s, y: rect.midY - 12 * s).scaledBy(x: s, y: s)
        return geometry.stroked.applying(t)
    }
}

// MARK: - Switch

/// The native switch, sun fill when on.
public struct CalSwitchStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration).toggleStyle(.switch).tint(CalColor.sunFill)
    }
}

extension ToggleStyle where Self == CalSwitchStyle {
    public static var calSwitch: CalSwitchStyle { CalSwitchStyle() }
}

// MARK: - Backgrounds

/// Screen background. `glow` adds Today's soft sun light in the top-left corner.
public struct ScreenBackground: View {
    public var glow: Bool

    public init(glow: Bool = false) { self.glow = glow }

    public var body: some View {
        CalColor.bg
            .overlay(alignment: .topLeading) {
                if glow {
                    GeometryReader { proxy in
                        RadialGradient(colors: [CalColor.sunGlow, CalColor.sunGlow.opacity(0)],
                                       center: .center, startRadius: 0, endRadius: 308)
                            .frame(width: 880, height: 880)
                            .scaleEffect(x: 1, y: 300 / 440)
                            .position(x: proxy.size.width * 0.06, y: proxy.size.height * 0.03)
                    }
                    .allowsHitTesting(false)
                }
            }
            .ignoresSafeArea()
    }
}

/// Gradient behind the tab island so content fades out under it (104 pt).
public struct BottomFade: View {
    public init() {}

    public var body: some View {
        LinearGradient(stops: [
            .init(color: CalColor.bg.opacity(0), location: 0),
            .init(color: CalColor.bg.opacity(0.54), location: 0.52),
            .init(color: CalColor.bg.opacity(0.88), location: 1),
        ], startPoint: .top, endPoint: .bottom)
        .frame(height: 104)
        .allowsHitTesting(false)
    }
}

// MARK: - Previews

#Preview("Chips & buttons") {
    VStack(alignment: .leading, spacing: 16) {
        HStack(spacing: 8) {
            Chip("All", isOn: true)
            Chip("Work", dot: CalColor.blue)
            Chip("Personal", dot: CalColor.coral)
        }
        HStack(spacing: 8) {
            Chip("Fri 23 Jan", icon: "cal", style: .prop)
            Chip("9:00 – 9:45", icon: "clock", isOn: true, style: .prop)
            Chip("No alert", icon: "bell", isMuted: true, style: .prop)
        }
        Chip("Mom’s birthday", dot: CalColor.lilac, style: .solid)
        HStack(spacing: 16) {
            CircleButton("x", label: "Close") {}
            CircleButton("check", style: .go, label: "Save") {}
            CircleButton("check", style: .go, label: "Save") {}.disabled(true)
        }
        Toggle("Morning summary", isOn: .constant(true)).toggleStyle(.calSwitch)
            .foregroundStyle(CalColor.text)
    }
    .padding(20)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(CalColor.bg)
}

#Preview("Caps, rings, card") {
    VStack(alignment: .leading, spacing: 16) {
        HStack(spacing: 14) {
            CategoryCap(icon: "people", color: CalColor.blue)
            CategoryCap(icon: "cup", color: CalColor.coral, width: 35, height: 70, state: .done)
            CategoryCap(icon: "laptop", color: CalColor.blue, width: 35, height: 90, state: .now(progress: 0.4))
            CategoryCap(icon: "yoga", color: CalColor.green)
        }
        Card {
            ForEach(Array(["Reply to Mateo’s email", "Water the monstera"].enumerated()), id: \.offset) { i, title in
                HStack(spacing: 10) {
                    TaskRingButton(color: i == 0 ? CalColor.blue : CalColor.lilac, isDone: i == 1, title: title) {}
                        .padding(.leading, -2)
                    Text(title).calFont(.body)
                        .foregroundStyle(i == 1 ? CalColor.text3 : CalColor.text)
                        .strikethrough(i == 1)
                    Spacer()
                    if i == 0 { Text("10:00").calFont(.meta).foregroundStyle(CalColor.text2) }
                }
                .frame(height: CalMetrics.taskRow)
            }
        }
    }
    .padding(20)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(ScreenBackground(glow: true))
}
