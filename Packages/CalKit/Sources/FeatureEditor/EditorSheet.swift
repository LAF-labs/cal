import SwiftUI
import CalCore
import CalDesign

/// The new / edit item sheet. The detail sheet IS the edit sheet: the title is typed in place,
/// the chips and the "when" line open one picker at a time where the keyboard would be.
///
/// Present it with `.itemEditorSheet(_:transition:)` (Liquid Glass sheet, 48 pt corners,
/// sized to its content, zooming out of the tapped row / + button), or put it in your own
/// `.sheet(item:)`. Reads `\.calendarStore`, `\.clock`, `\.prefsStore`, `\.showToast`.
public struct EditorSheet: View {
    public let request: EditorRequest

    @Environment(\.calendarStore) private var store
    @Environment(\.clock) private var clock
    @Environment(\.prefsStore) private var prefsStore

    public init(request: EditorRequest) {
        self.request = request
    }

    public var body: some View {
        EditorHost(request: request, store: store, clock: clock, prefs: prefsStore.prefs)
    }
}

/// Owns the model for one presentation. The model is built once, on the first body: `State`
/// keeps only the first initial value, but `State(initialValue:)` would still build (and throw
/// away) a model, with its occurrence lookup, on every parent re-render.
struct EditorHost: View {
    let request: EditorRequest
    let store: any CalendarStore
    let clock: Clock
    let prefs: Prefs
    @State private var holder = ModelHolder()

    /// Not observed: filled once, from the first body.
    @MainActor final class ModelHolder {
        var model: EditorModel?
        static var built = 0
    }

    init(request: EditorRequest, store: any CalendarStore, clock: Clock, prefs: Prefs) {
        self.request = request
        self.store = store
        self.clock = clock
        self.prefs = prefs
    }

    var body: some View {
        PresentedEditor(model: model)
    }

    private var model: EditorModel {
        if let m = holder.model { return m }
        let m = EditorModel(request: request, store: store, clock: clock, prefs: prefs)
        holder.model = m
        ModelHolder.built += 1
        return m
    }
}

/// Live sheet: the body plus presentation behaviour (height, dismissal guard, focus, toasts).
struct PresentedEditor: View {
    @Bindable var model: EditorModel
    @FocusState private var titleFocused: Bool
    @State private var contentHeight: CGFloat = 420
    @Environment(\.dismiss) private var dismiss
    @Environment(\.showToast) private var showToast
    @Environment(\.editorNotifications) private var notifications
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { outer in
            ScrollView {
                Group {
                    if model.prompt != nil {
                        ConfirmPanel(model: model, actions: actions)
                    } else {
                        EditorBody(model: model, focus: $titleFocused, actions: actions)
                    }
                }
                .animation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.26), value: model.prompt)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.never)
            .frame(width: outer.size.width)
            .background {
                if Self.isCapped(content: contentHeight, sheet: outer.size.height) {
                    EditorFill.cappedSheetBacking.ignoresSafeArea()
                }
            }
        }
        .modifier(IconSheetPresentation(model: model))
        .presentationDetents([.height(contentHeight)])
        .presentationCornerRadius(CalRadius.sheet)
        .presentationDragIndicator(.hidden)
        .presentationContentInteraction(.scrolls)
        .interactiveDismissDisabled(model.isDirty || model.prompt != nil)
        .background(DismissAttemptObserver { attemptClose() })
        .accessibilityAction(.escape) { attemptClose() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.sheetLabel)
        .onChange(of: titleFocused) { _, focused in
            if focused, model.panel != nil { withAnimation(.snappy) { model.panel = nil } }
        }
        .onChange(of: model.panel) { _, panel in
            if panel != nil { titleFocused = false }
        }
        .task { await model.refreshNotifications(notifications) }
        .onChange(of: scenePhase) { _, phase in
            // Back from Settings: the "notifications are off" hint follows the switch.
            guard phase == .active else { return }
            Task { await model.refreshNotifications(notifications) }
        }
        .onChange(of: model.isMissing) { _, gone in
            // Deleted elsewhere while open (EL-10): the sheet goes, nothing is written.
            if gone { dismiss() }
        }
        .task {
            if model.isMissing { dismiss(); return }
            guard !model.isEditing else { return }
            // The zoom presentation can swallow an early focus request: retry until the field
            // has it, unless the person has already opened a panel.
            for delay in [350, 300, 400, 600] {
                try? await Task.sleep(for: .milliseconds(delay))
                if titleFocused || model.panel != nil || Task.isCancelled { return }
                titleFocused = true
            }
        }
        .animation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.3), value: contentHeight)
    }

    /// The content is taller than the sheet can grow: the sheet sits at full height (opaque).
    static func isCapped(content: CGFloat, sheet: CGFloat) -> Bool { sheet > 0 && content > sheet + 1 }

    private var actions: EditorActions {
        EditorActions(
            close: { attemptClose() },
            save: { save() },
            delete: { delete() },
            choose: { action in
                if model.choose(action, notifications: notifications, finish: finish) { dismiss() }
            }
        )
    }

    private func attemptClose() {
        titleFocused = false
        switch model.requestClose() {
        case .close: dismiss()
        case .ask: break
        }
    }

    private func save() {
        titleFocused = false
        model.save(notifications: notifications, finish: finish)
    }

    private func delete() {
        titleFocused = false
        model.delete(finish: finish)
    }

    @Environment(\.editorToastSink) private var toastSink

    private func finish(_ toast: Toast?) {
        CalHaptics.success(enabled: model.prefs.haptics)
        if let toast {
            if let toastSink { toastSink(toast) } else { showToast(toast) }
        }
        dismiss()
    }
}

struct EditorActions {
    var close: () -> Void
    var save: () -> Void
    var delete: () -> Void
    /// A confirmation button (Keep editing, Discard, a scope, Cancel).
    var choose: (EditorPromptContent.Button.Action) -> Void

    static let none = EditorActions(close: {}, save: {}, delete: {}, choose: { _ in })
}

/// The sheet's content: top row, title, chips, then one panel or the day track, then Delete.
struct EditorBody: View {
    @Bindable var model: EditorModel
    var focus: FocusState<Bool>.Binding
    var actions: EditorActions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            EditorTopRow(model: model, onClose: actions.close, onSave: actions.save)
            EditorTitleBlock(model: model, focus: focus)
                .padding(.top, 26)
            EditorChips(model: model)
                .padding(.top, 20)
            Group {
                switch model.panel {
                case .date?: DatePanel(model: model)
                case .time?: TimePanel(model: model)
                case .category?: CategoryPanel(model: model)
                case .alert?: AlertPanel(model: model)
                case .recurrence?: RepeatPanel(model: model)
                case nil: DayTrackWell(model: model)
                }
            }
            .id(model.panel)
            .transition(EditorMotion.panel(reduceMotion))
            if model.isEditing && model.panel == nil && !model.isReadOnly {
                Button(action: actions.delete) {
                    HStack(spacing: 8) {
                        CalIcon("trash", size: 18)
                        Text(model.form.isTask ? L.deleteTask : L.deleteEvent)
                            .editorFont(.option)
                    }
                    .foregroundStyle(CalColor.danger)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(EditorPressStyle())
                .padding(.top, 12)
            }
        }
        .padding(EdgeInsets(top: 16, leading: CalMetrics.gutter, bottom: 34, trailing: CalMetrics.gutter))
        .foregroundStyle(CalColor.text)
        .animation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.26), value: model.panel)
    }
}

// MARK: - Confirmations

/// Discard changes / repeating-event scope. Takes the body's place, so the sheet shrinks to the question.
struct ConfirmPanel: View {
    @Bindable var model: EditorModel
    var actions: EditorActions
    @AccessibilityFocusState private var firstFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let content = model.promptContent {
            VStack(alignment: .leading, spacing: 0) {
                Text(content.title)
                    .editorFont(.title2)
                    .foregroundStyle(CalColor.text)
                    .accessibilityAddTraits(.isHeader)
                    .modifier(FocusOnAppear(focused: $firstFocused))
                Text(content.message)
                    .editorFont(CalTextStyle(.text, size: 15, weight: .medium, lineHeight: 21))
                    .foregroundStyle(CalColor.text2)
                    .padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 8) {
                    ForEach(content.buttons) { item in
                        button(item.title, fill: fill(item), color: color(item)) { tapped(item.action) }
                    }
                }
                .padding(.top, 18)
            }
            .padding(EdgeInsets(top: 24, leading: 20, bottom: 34, trailing: 20))
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(EditorMotion.prompt(reduceMotion))
            .onAppear { firstFocused = true }
        }
    }

    private func tapped(_ action: EditorPromptContent.Button.Action) {
        switch action {
        case .keepEditing, .cancel:
            withAnimation(.easeOut(duration: 0.2)) { actions.choose(action) }
        case .discard, .scope:
            actions.choose(action)
        }
    }

    private func fill(_ item: EditorPromptContent.Button) -> Color {
        switch item.emphasis {
        case .first: CalColor.bg4
        case .raised: EditorFill.raised
        case .quiet: .clear
        }
    }

    private func color(_ item: EditorPromptContent.Button) -> Color {
        if item.emphasis == .quiet { return CalColor.text2 }
        return item.isDestructive ? CalColor.danger : CalColor.text
    }

    private func button(_ title: String, fill: Color, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .editorFont(.bodyStrong, maxScale: 1.5)
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(CalPressStyle(scale: 0.98))
    }
}

/// Moves VoiceOver to the prompt's title when it appears (skipped in ImageRenderer snapshots,
/// which drop views carrying accessibility focus state).
private struct FocusOnAppear: ViewModifier {
    var focused: AccessibilityFocusState<Bool>.Binding
    @Environment(\.editorStaticRender) private var staticRender

    func body(content: Content) -> some View {
        if staticRender { content } else { content.accessibilityFocused(focused) }
    }
}

// MARK: - Presentation

extension View {
    /// Presents `EditorSheet` for the request as a Liquid Glass sheet (48 pt corners, sized to
    /// its content). With a namespace, the sheet zooms out of the view marked as its source
    /// (`.editorTransitionSource(EditorTransition.sourceID(for:))` in CalDesign).
    ///
    /// The undo / "Added to …" toast is shown after the sheet has gone, through the
    /// `\.showToast` visible *here*, so apply this inside (before) `.toastHost()`.
    public func itemEditorSheet(_ request: Binding<EditorRequest?>, transition namespace: Namespace.ID? = nil) -> some View {
        modifier(ItemEditorPresenter(request: request, namespace: namespace))
    }
}

private struct ItemEditorPresenter: ViewModifier {
    @Binding var request: EditorRequest?
    var namespace: Namespace.ID?
    @Environment(\.showToast) private var showToast
    @Environment(\.dismissToast) private var dismissToast

    func body(content: Content) -> some View {
        content
            // A toast from before (a task's "Done … · Undo") would sit behind the sheet, dimmed and
            // out of reach: close it as the sheet opens. The sheet's own toasts come after it closes.
            .onChange(of: request != nil) { _, open in if open { dismissToast() } }
            .sheet(item: $request) { r in
                EditorSheet(request: r)
                    .environment(\.editorToastSink, EditorToastSink { toast in
                        // Once the sheet is mostly gone (onDismiss comes 1–2 s late after a zoom,
                        // which would eat into the 4.8 s Undo window).
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(320))
                            showToast(toast)
                        }
                    })
                    .modifier(EditorZoom(id: EditorTransition.sourceID(for: r), namespace: namespace))
            }
    }
}

extension EnvironmentValues {
    /// Set by `itemEditorSheet`: the presenter shows the toast once the sheet is gone.
    @Entry var editorToastSink: EditorToastSink? = nil
}

/// The presenter's toast hand-off, wrapped in a struct: an environment value that is a bare
/// closure can't be compared, so it would invalidate every reader on each update.
struct EditorToastSink {
    let send: (Toast) -> Void
    func callAsFunction(_ toast: Toast) { send(toast) }
}

private struct EditorZoom: ViewModifier {
    var id: String
    var namespace: Namespace.ID?

    func body(content: Content) -> some View {
        if let namespace {
            content.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            content
        }
    }
}
