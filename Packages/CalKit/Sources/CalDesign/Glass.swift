import SwiftUI
import CalCore

// Native Liquid Glass chrome: the tab island, the sun + button and the corner buttons.
// Put the island and the + button in one `GlassEffectContainer` (see `GlassDock`) so they
// share a sampling region and blend when they get close.

/// One tab of the island.
public struct GlassIslandItem<ID: Hashable>: Identifiable {
    public var id: ID
    public var icon: String
    public var title: String
    /// Accessibility identifier for UI tests (`CalA11yID.tab(_:)`).
    public var identifier: String?

    public init(id: ID, icon: String, title: String, identifier: String? = nil) {
        self.id = id
        self.icon = icon
        self.title = title
        self.identifier = identifier
    }
}

/// The floating tab bar: icons only, the selected tab grows into a pill with its title.
public struct GlassIsland<ID: Hashable>: View {
    @Binding public var selection: ID
    public var items: [GlassIslandItem<ID>]
    /// Called when the already-selected tab is tapped (scroll to top).
    public var onReselect: ((ID) -> Void)?
    @Namespace private var pill

    public init(selection: Binding<ID>, items: [GlassIslandItem<ID>], onReselect: ((ID) -> Void)? = nil) {
        self._selection = selection
        self.items = items
        self.onReselect = onReselect
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                let isOn = item.id == selection
                Button {
                    if isOn { onReselect?(item.id) } else { selection = item.id }
                } label: {
                    HStack(spacing: 8) {
                        CalIcon(item.icon, size: 22)
                        if isOn {
                            Text(item.title)
                                .calFont(.metaStrong)
                                .lineLimit(1)
                                .fixedSize()
                                .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .leading)))
                        }
                    }
                    .foregroundStyle(isOn ? CalColor.text : CalColor.text2)
                    .padding(.horizontal, isOn ? 16 : 0)
                    .frame(minWidth: isOn ? 118 : nil, maxWidth: isOn ? nil : .infinity, maxHeight: .infinity)
                    .background {
                        if isOn {
                            Capsule()
                                .fill(CalColor.glassPill)
                                .matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(item.identifier ?? "")
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(5)
        .frame(height: CalMetrics.islandHeight)
        .glassEffect(.regular.interactive(), in: .capsule)
        .dynamicTypeSize(...DynamicTypeSize.xLarge) // the island keeps its 58 pt height
        .animation(.spring(duration: 0.4, bounce: 0.18), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
    }
}

/// The 58 pt sun-tinted glass + button (ink glyph in both schemes).
public struct AddButton: View {
    public var label: String
    public var action: () -> Void

    public init(label: String, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            CalIcon("plus", size: 26, stroke: 2.0)
                .foregroundStyle(CalColor.ink)
                .frame(width: CalMetrics.islandHeight, height: CalMetrics.islandHeight)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(CalColor.addTint).interactive(), in: .circle)
        .accessibilityLabel(label)
        .accessibilityIdentifier(CalA11yID.add)
    }
}

/// 44 pt round glass button for screen corners (Settings gear, back).
public struct CornerGlassButton: View {
    public var icon: String
    public var label: String
    public var action: () -> Void

    public init(_ icon: String, label: String, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            CalIcon(icon, size: 22)
                .foregroundStyle(CalColor.text)
                .frame(width: CalMetrics.circle, height: CalMetrics.circle)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(CalColor.glassTint).interactive(), in: .circle)
        .accessibilityLabel(label)
    }
}

/// Island + add button laid out like the prototype: 20 pt gutters, 12 pt apart, 26 pt from the
/// bottom edge (the caller positions it; this view only lays out the row).
public struct GlassDock<ID: Hashable>: View {
    @Binding public var selection: ID
    public var items: [GlassIslandItem<ID>]
    public var addLabel: String
    public var onAdd: () -> Void
    public var onReselect: ((ID) -> Void)?

    public init(selection: Binding<ID>, items: [GlassIslandItem<ID>], addLabel: String,
                onAdd: @escaping () -> Void, onReselect: ((ID) -> Void)? = nil) {
        self._selection = selection
        self.items = items
        self.addLabel = addLabel
        self.onAdd = onAdd
        self.onReselect = onReselect
    }

    public var body: some View {
        GlassEffectContainer(spacing: CalMetrics.islandGap) {
            HStack(spacing: CalMetrics.islandGap) {
                GlassIsland(selection: $selection, items: items, onReselect: onReselect)
                AddButton(label: addLabel, action: onAdd)
                    .editorTransitionSource(EditorTransition.addSourceID)
            }
        }
        .padding(.horizontal, CalMetrics.gutter)
    }
}

#Preview("Glass dock") {
    @Previewable @State var tab = 0
    ZStack(alignment: .bottom) {
        ScreenBackground(glow: true)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(0..<14) { i in
                    Card { Text("Row \(i)").calFont(.body).frame(height: 52) }
                }
            }
            .padding(20)
        }
        .foregroundStyle(CalColor.text)
        .safeAreaPadding(.bottom, 90)
        BottomFade().ignoresSafeArea()
        GlassDock(selection: $tab, items: [
            .init(id: 0, icon: "sun", title: "Today"),
            .init(id: 1, icon: "cal", title: "Calendar"),
            .init(id: 2, icon: "tasks", title: "Tasks"),
        ], addLabel: "New", onAdd: {})
    }
    .overlay(alignment: .topTrailing) {
        CornerGlassButton("gear", label: "Settings") {}.padding(.trailing, 20)
    }
}
