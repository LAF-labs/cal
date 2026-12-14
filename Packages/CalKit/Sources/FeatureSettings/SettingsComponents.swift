import SwiftUI
import CalCore
import CalDesign

// `Copy` (EN + KO by `clock.locale`) lives in CalEngine.

// MARK: - Static rendering (ImageRenderer can't draw UIKit-backed controls)

extension EnvironmentValues {
    /// Snapshot tests set this so switches, text fields and menus draw as plain SwiftUI.
    @Entry var settingsStaticRender = false
}

// MARK: - Layout

enum SettingsMetrics {
    /// Headline sits 66 pt below the safe-area top (128 pt on a 62 pt-inset phone), under the
    /// back button, which scrolls with the page like Today's gear.
    static let headlineTop: CGFloat = 26
    static let rowHeight: CGFloat = 52
    static let iconCircle: CGFloat = 32
}

extension EnvironmentValues {
    /// What the page's back button does: close Settings on the first page, pop on the others.
    @Entry var settingsBack: SettingsBackAction?
}

/// The back button's action, wrapped in a struct: an environment value that is a bare closure
/// can't be compared, so it would invalidate every reader on each update.
struct SettingsBackAction {
    let action: () -> Void
    func callAsFunction() { action() }
}

/// Screen scaffold: back button, headline, then groups, on the app background. The back button
/// scrolls with the content (owner's rule: corner buttons don't float), and content fades out under
/// the status bar like Today.
struct SettingsPage<Content: View>: View {
    var headline: [SentenceToken]
    /// The first page: its back button closes Settings (a different identifier for UI tests).
    var isRoot = false
    @ViewBuilder var content: Content
    @Environment(\.settingsStaticRender) private var staticRender
    @Environment(\.settingsBack) private var back
    @Environment(\.clock) private var clock

    var body: some View {
        if staticRender {
            column.padding(.top, 62)
        } else {
            GeometryReader { proxy in
                let safeTop = proxy.safeAreaInsets.top
                ScrollView {
                    column.padding(.top, safeTop)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .scrollEdgeEffectHidden(true, for: .top)
                .mask(alignment: .top) { Self.topFade(safeTop: safeTop).ignoresSafeArea(edges: .bottom) }
                .ignoresSafeArea(.container, edges: .top)
            }
        }
    }

    private var column: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let back {
                CornerGlassButton("back", label: clock.copy("Back"), action: { back() })
                    .accessibilityIdentifier(isRoot ? CalA11yID.settingsClose : CalA11yID.settingsBack)
                    .padding(.leading, -4)
                    .padding(.top, -4)
                    .frame(height: 40, alignment: .top)
            } else {
                Color.clear.frame(height: 40)
            }
            SentenceHeadline(headline)
                .padding(.top, SettingsMetrics.headlineTop)
                .padding(.bottom, 24)
            content
        }
        .padding(.horizontal, CalMetrics.gutter)
        .padding(.bottom, 48)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Same fade as Today: clear down to 10 pt above the content top, opaque 2 pt below it.
    static func topFade(safeTop: CGFloat) -> some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: max(0, safeTop - 10))
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 12)
            Color.black
        }
    }
}

/// Small grey label over a card.
struct GroupLabel: View {
    var title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .calFont(.metaStrong)
            .foregroundStyle(CalColor.text3)
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A titled card of rows. No dividers.
struct SettingsGroup<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title { GroupLabel(title) }
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardBackground()
        }
    }
}

/// 32 pt grey circle with a line icon.
struct RowIcon: View {
    var name: String
    var tint: Color = CalColor.text2
    @ScaledMetric(relativeTo: .body) private var size = SettingsMetrics.iconCircle

    var body: some View {
        CalIcon(name, size: size * 17 / 32)
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(Circle().fill(CalColor.bg2))
            .accessibilityHidden(true)
    }
}

/// The row layout: icon · label (+ sub) · trailing. 52 pt minimum.
/// At accessibility text sizes the trailing value moves under the label so words never break.
struct RowContent<Trailing: View>: View {
    var icon: String?
    var title: String
    var subtitle: String?
    var isDestructive = false
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                HStack(alignment: .top, spacing: 14) {
                    iconView.padding(.top, 10)
                    VStack(alignment: .leading, spacing: 6) {
                        labels
                        HStack(spacing: 10) { trailing }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
                }
            } else {
                HStack(spacing: 14) {
                    iconView
                    labels
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 8)
                    trailing
                }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 16)
        .frame(minHeight: SettingsMetrics.rowHeight)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var iconView: some View {
        if let icon { RowIcon(name: icon, tint: isDestructive ? CalColor.danger : CalColor.text2) }
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .calFont(.bodyStrong)
                .foregroundStyle(isDestructive ? CalColor.danger : CalColor.text)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle {
                Text(subtitle)
                    .calFont(.meta)
                    .foregroundStyle(CalColor.text3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Right-hand value text (13 pt grey, tabular).
struct RowValue: View {
    var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .calFont(.meta)
            .foregroundStyle(CalColor.text2)
            .lineLimit(1)
            .contentTransition(.numericText())
    }
}

/// Chevron pointing right, for rows that open a page.
struct RowChevron: View {
    var body: some View {
        CalIcon("chev", size: 16)
            .rotationEffect(.degrees(-90))
            .foregroundStyle(CalColor.text3)
            .accessibilityHidden(true)
    }
}

/// A row that pushes a page (NavigationLink) or runs an action.
struct NavRow<Value: Hashable, Trailing: View>: View {
    var icon: String
    var title: String
    var value: Value
    var isDestructive = false
    @ViewBuilder var trailing: Trailing

    var body: some View {
        NavigationLink(value: value) {
            RowContent(icon: icon, title: title, isDestructive: isDestructive) {
                trailing
                RowChevron()
            }
        }
        .buttonStyle(RowPressStyle())
        .accessibilityIdentifier(CalA11yID.settingsRow(String(describing: value)))
    }
}

/// Faint highlight while pressed; no scale (rows are wide).
struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? CalColor.pressed : .clear)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A row whose value is picked from a pull-down menu (saves on pick).
struct MenuRow<Value: Hashable>: View {
    var icon: String
    var title: String
    var options: [(value: Value, label: String)]
    @Binding var selection: Value
    var valueLabel: String
    @Environment(\.settingsStaticRender) private var staticRender
    @Environment(\.prefsStore) private var prefsStore

    var body: some View {
        if staticRender {
            label
        } else {
            Menu {
                Picker(title, selection: Binding(
                    get: { selection },
                    set: { selection = $0; CalHaptics.tap(enabled: prefsStore.prefs.haptics) }
                )) {
                    ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
                }
            } label: {
                label
            }
            .buttonStyle(RowPressStyle())
            .accessibilityValue(valueLabel)
        }
    }

    private var label: some View {
        RowContent(icon: icon, title: title) {
            RowValue(valueLabel)
                .animation(.smooth(duration: 0.22), value: valueLabel)
            CalIcon("chev", size: 14)
                .foregroundStyle(CalColor.text3)
                .accessibilityHidden(true)
        }
    }
}

/// A row with a sun switch.
struct SwitchRow: View {
    var icon: String
    var title: String
    var subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        RowContent(icon: icon, title: title, subtitle: subtitle) {
            SunSwitch(title: title, isOn: $isOn)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The native switch tinted with the sun fill; drawn by hand for snapshots.
struct SunSwitch: View {
    var title: String
    @Binding var isOn: Bool
    @Environment(\.settingsStaticRender) private var staticRender

    var body: some View {
        if staticRender {
            Capsule()
                .fill(isOn ? CalColor.sunFill : CalColor.bg4)
                .frame(width: 64, height: 28)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Capsule().fill(.white).frame(width: 38, height: 24).padding(2)
                        .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                }
        } else {
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.calSwitch)
        }
    }
}

/// Text field that draws as text in snapshots.
struct InlineField: View {
    var placeholder: String
    @Binding var text: String
    var style: CalTextStyle = .bodyStrong
    var focus: FocusState<Bool>.Binding
    var onCommit: () -> Void
    @Environment(\.settingsStaticRender) private var staticRender

    var body: some View {
        if staticRender {
            Text(text.isEmpty ? placeholder : text)
                .calFont(style)
                .foregroundStyle(text.isEmpty ? CalColor.text3 : CalColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(CalColor.text3))
                .calFont(style)
                .foregroundStyle(CalColor.text)
                .tint(CalColor.sun)
                .submitLabel(.done)
                .autocorrectionDisabled()
                .focused(focus)
                .onSubmit(onCommit)
                .onChange(of: focus.wrappedValue) { _, focused in if !focused { onCommit() } }
        }
    }
}

/// Sun pill button (primary action on a page).
struct SunButton: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .calFont(.bodyStrong)
                .foregroundStyle(CalColor.ink)
                .padding(.horizontal, 22)
                .frame(minHeight: 48)
                .background(Capsule().fill(CalColor.sunFill))
                .contentShape(Capsule())
        }
        .buttonStyle(.calPress)
    }
}

/// Quiet text button (secondary action).
struct QuietButton: View {
    var title: String
    var color: Color = CalColor.text2
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .calFont(.bodyStrong)
                .foregroundStyle(color)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.calPress)
    }
}

/// Plain paragraph in a card or under a group.
struct Note: View {
    var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .calFont(.meta)
            .foregroundStyle(CalColor.text3)
            .fixedSize(horizontal: false, vertical: true)
    }
}
