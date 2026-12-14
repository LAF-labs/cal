import SwiftUI
import CalCore
import CalDesign

/// Categories manager: rename in place, recolour (one colour each), drag to reorder, add up to 8,
/// delete with "Move N items to …".
struct CategoriesPage: View {
    /// Shadow under the row being dragged.
    static let liftShadow = Color(light: .black.opacity(0.14), dark: .black.opacity(0.35))
    @Environment(\.calendarStore) private var store
    @Environment(\.clock) private var clock
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.showToast) private var showToast
    /// Opens a row's colour panel (snapshots set it).
    @State var expanded: CalCategory.ID?
    @State private var newlyAdded: CalCategory.ID?
    @State private var pendingDelete: CalCategory?
    @State private var order: [CalCategory.ID] = []
    @State private var drag: DragState?
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 56

    struct DragState: Equatable {
        var id: CalCategory.ID
        /// Finger offset from where the row now sits in `order`.
        var offset: CGFloat
    }

    private var editing: CategoryEditing { CategoryEditing(store: store, clock: clock) }

    var body: some View {
        let copy = clock.copy
        let categories = displayed
        SettingsPage(headline: [
            .words(copy("Categories.")), .lineBreak,
            .beads(categories.map { BeadMark(id: $0.id, color: $0.color, kind: .ring(filled: true)) }),
            .words(copy("Color your plans."), .muted),
        ]) {
            VStack(spacing: 0) {
                ForEach(categories) { category in
                    CategoryRow(
                        category: category,
                        isExpanded: expanded == category.id,
                        focusOnAppear: newlyAdded == category.id,
                        freeColors: editing.freeColors(excluding: category.id),
                        canDelete: editing.canDelete,
                        onToggle: { toggle(category.id) },
                        onRename: { editing.rename(category, to: $0) },
                        onRecolor: { color in
                            withAnimation(.smooth(duration: 0.2)) { editing.recolor(category, to: color) }
                            CalHaptics.tap(enabled: prefsStore.prefs.haptics)
                        },
                        onDelete: { pendingDelete = category },
                        isConfirmingDelete: Binding(
                            get: { pendingDelete?.id == category.id },
                            set: { if !$0 { pendingDelete = nil } }),
                        deleteDialog: pendingDelete?.id == category.id ? deleteDialog(category, copy) : nil,
                        onMove: { move(category.id, by: $0) },
                        grip: gripGesture(for: category.id)
                    )
                    .offset(y: drag?.id == category.id ? drag!.offset : 0)
                    .zIndex(drag?.id == category.id ? 1 : 0)
                    .background {
                        if drag?.id == category.id {
                            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(CalColor.bg2)
                                .offset(y: drag!.offset)
                                .shadow(color: Self.liftShadow, radius: 12, y: 6)
                        }
                    }
                }
                if editing.canAdd {
                    Button(action: add) {
                        RowContent(icon: "plus", title: copy("New category")) { EmptyView() }
                    }
                    .buttonStyle(RowPressStyle())
                }
            }
            .padding(.vertical, 2)
            .cardBackground()
            .animation(.smooth(duration: 0.25), value: order)
            .animation(.smooth(duration: 0.25), value: expanded)

            Note(editing.canAdd
                 ? copy("Tap a color to change it or delete. Drag the handle to reorder.")
                 : copy("Up to %lld categories, one for each color.", CategoryEditing.limit))
                .padding(.horizontal, 20)
                .padding(.top, 12)
        }
        .onAppear { order = editing.categories.map(\.id) }
        .onChange(of: store.categories) { _, new in
            guard drag == nil else { return }
            order = new.sorted { $0.order < $1.order }.map(\.id)
        }
    }

    /// Store order, or the live order while dragging.
    private var displayed: [CalCategory] { editing.displayed(order: order) }

    // MARK: Actions

    private func toggle(_ id: CalCategory.ID) {
        expanded = expanded == id ? nil : id
        CalHaptics.tap(enabled: prefsStore.prefs.haptics)
    }

    private func add() {
        guard let new = editing.addNew() else { return }
        newlyAdded = new.id
        expanded = new.id
        CalHaptics.tap(enabled: prefsStore.prefs.haptics)
    }

    private func move(_ id: CalCategory.ID, by step: Int) {
        guard let ids = CategoryEditing.moving(id, by: step, in: displayed.map(\.id)) else { return }
        order = ids
        editing.reorder(ids)
    }

    private func gripGesture(for id: CalCategory.ID) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if drag == nil {
                    expanded = nil
                    order = displayed.map(\.id)
                    drag = DragState(id: id, offset: 0)
                    CalHaptics.tap(enabled: prefsStore.prefs.haptics)
                }
                guard var state = drag, let start = order.firstIndex(of: id) else { return }
                // Offset relative to the row's original slot, then swap while past half a row.
                state.offset = value.translation.height - CGFloat(start - (startIndex ?? start)) * rowHeight
                var index = start
                while state.offset > rowHeight / 2, index < order.count - 1 {
                    order.swapAt(index, index + 1); index += 1; state.offset -= rowHeight
                    CalHaptics.tap(enabled: prefsStore.prefs.haptics)
                }
                while state.offset < -rowHeight / 2, index > 0 {
                    order.swapAt(index, index - 1); index -= 1; state.offset += rowHeight
                    CalHaptics.tap(enabled: prefsStore.prefs.haptics)
                }
                drag = state
                if startIndex == nil { startIndex = start }
            }
            .onEnded { _ in
                withAnimation(.smooth(duration: 0.22)) { drag = nil }
                startIndex = nil
                editing.reorder(order)
            }
    }

    @State private var startIndex: Int?

    // MARK: Delete copy

    private func deleteDialog(_ category: CalCategory, _ copy: Copy) -> DeleteDialog {
        let prompt = editing.deletePrompt(category)
        return DeleteDialog(
            title: prompt.title, message: prompt.message, cancel: prompt.cancel,
            options: prompt.choices.map { choice in .init(title: choice.title) { delete(category, to: choice.target) } })
    }

    private func delete(_ category: CalCategory, to target: CalCategory.ID) {
        let haptics = prefsStore.prefs.haptics
        let effects = EngineEffects(
            animate: { _, body in withAnimation(.smooth(duration: 0.25)) { body() } },
            haptic: { _ in CalHaptics.success(enabled: haptics) },
            showToast: showToast)
        guard editing.deleteWithUndo(category, moveItemsTo: target, effects: effects) else { return }
        expanded = nil
    }
}

/// One category: colour dot (opens the colour panel), name field, drag handle.
struct CategoryRow<Grip: Gesture>: View {
    var category: CalCategory
    var isExpanded: Bool
    var focusOnAppear: Bool
    var freeColors: Set<CategoryColor>
    var canDelete: Bool
    var onToggle: () -> Void
    var onRename: (String) -> Void
    var onRecolor: (CategoryColor) -> Void
    var onDelete: () -> Void
    @Binding var isConfirmingDelete: Bool
    var deleteDialog: DeleteDialog?
    var onMove: (Int) -> Void
    var grip: Grip
    @Environment(\.clock) private var clock
    @State private var draft: String?
    @FocusState private var focused: Bool
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 56

    var body: some View {
        let copy = clock.copy
        let shown = category.localizedName(locale: clock.locale)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button(action: onToggle) {
                    Circle()
                        .fill(category.color)
                        .frame(width: 22, height: 22)
                        .overlay { Circle().strokeBorder(CalColor.bg3.opacity(0.6), lineWidth: isExpanded ? 3 : 0) }
                        .frame(width: 32, height: 44)
                        .padding(.horizontal, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.calPress)
                .padding(.horizontal, -6)
                .accessibilityLabel(copy("Color and delete"))
                .accessibilityValue(colorName(category.colorToken, copy))

                InlineField(placeholder: shown,
                            text: Binding(get: { draft ?? shown }, set: { draft = String($0.prefix(24)) }),
                            focus: $focused) {
                    if let draft { onRename(draft) }
                    draft = nil
                }
                .accessibilityLabel(copy("Name"))

                GripHandle()
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .highPriorityGesture(grip)
                    .accessibilityLabel(copy("Reorder"))
                    .accessibilityAction(named: copy("Move up")) { onMove(-1) }
                    .accessibilityAction(named: copy("Move down")) { onMove(1) }
                    .padding(.trailing, -10)
            }
            .padding(.leading, 14)
            .padding(.trailing, 16)
            .frame(minHeight: rowHeight)

            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 0) {
                        ForEach(CategoryColor.allCases, id: \.self) { color in
                            Swatch(color: color, isSelected: color == category.colorToken,
                                   isFree: freeColors.contains(color), name: colorName(color, copy)) { onRecolor(color) }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    if canDelete {
                        Button(action: onDelete) {
                            HStack(spacing: 8) {
                                CalIcon("trash", size: 16)
                                Text(copy("Delete category")).calFont(.metaStrong)
                            }
                            .foregroundStyle(CalColor.danger)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.calPress)
                        // Anchored here so the popover points at "Delete category".
                        .confirmationDialog(deleteDialog?.title ?? "", isPresented: $isConfirmingDelete,
                                            titleVisibility: .visible) {
                            ForEach(deleteDialog?.options ?? []) { option in
                                Button(option.title, role: .destructive, action: option.action)
                            }
                            Button(deleteDialog?.cancel ?? "", role: .cancel) {}
                        } message: {
                            if let message = deleteDialog?.message { Text(message) }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, canDelete ? 2 : 12)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .clipped()
        .onAppear { if focusOnAppear { focused = true } }
    }

    private func colorName(_ color: CategoryColor, _ copy: Copy) -> String {
        CategoryEditing.colorName(color, copy: copy)
    }
}

/// Title, message and "Move N items to …" choices for deleting a category.
struct DeleteDialog {
    struct Option: Identifiable {
        let id = UUID()
        var title: String
        var action: () -> Void
    }
    var title: String
    var message: String?
    var cancel: String
    var options: [Option]
}

/// A colour choice; used colours are faded and can't be picked.
struct Swatch: View {
    var color: CategoryColor
    var isSelected: Bool
    var isFree: Bool
    var name: String
    var action: () -> Void
    @Environment(\.clock) private var clock

    var body: some View {
        Button(action: action) {
            ZStack {
                if isFree || isSelected {
                    Circle().fill(color.color).frame(width: 24, height: 24)
                } else {
                    // Taken by another category: an outline only.
                    Circle().strokeBorder(color.color.opacity(0.5), lineWidth: 2).frame(width: 22, height: 22)
                }
                if isSelected {
                    Circle().strokeBorder(color.color, lineWidth: 2).frame(width: 33, height: 33)
                }
            }
            // Flexible width: eight share the card (≈38 pt each at 375 pt), 44 pt tall.
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Circle())
        }
        .buttonStyle(.calPress)
        .disabled(!isFree && !isSelected)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(isFree || isSelected ? "" : clock.copy("Used by another category"))
    }
}

/// Three short lines.
struct GripHandle: View {
    var body: some View {
        VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { _ in Capsule().fill(CalColor.text3).frame(width: 18, height: 2) }
        }
    }
}

#Preview("Categories") {
    NavigationStack {
        CategoriesPage().settingsChrome()
    }
    .environment(\.calendarStore, InMemoryStore.preview())
    .environment(\.clock, .preview)
    .environment(\.prefsStore, PrefsStore(.preview))
    .preferredColorScheme(.dark)
}
