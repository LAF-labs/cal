import SwiftUI
import CalCore
import CalDesign

// MARK: - Top row: ✕ · Event/Task · ✓

struct EditorTopRow: View {
    @Bindable var model: EditorModel
    var onClose: () -> Void
    var onSave: () -> Void

    var body: some View {
        HStack {
            CircleButton("x", label: L.close, action: onClose)
            Spacer(minLength: 8)
            if model.isLocked {
                // Its kind can't change (read-only calendar, invitation): say so where the
                // Event / Task switch would be.
                Text(model.isReadOnly ? L.readOnlyBadge : L.invitationBadge)
                    .editorFont(.metaStrong, maxScale: 1.4)
                    .foregroundStyle(CalColor.text2)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(EditorFill.well))
                    .accessibilityLabel(model.isReadOnly ? L.readOnly : L.invitation)
            } else {
                KindSegment(kind: model.form.kind) { kind in
                    withAnimation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.28)) {
                        model.draft.convert(to: kind, clock: model.clock, prefs: model.prefs)
                    }
                }
            }
            Spacer(minLength: 8)
            CircleButton("check", style: .go, label: model.saveLabel, action: onSave)
                .disabled(!model.canSave)
                // A read-only event or invitation shows ✓ only once something it allows changed.
                .opacity(model.isLocked && !model.canSave ? 0 : 1)
                .accessibilityHidden(model.isLocked && !model.canSave)
        }
        .padding(.horizontal, -4)
    }
}

/// The Event / Task segmented control: a 44 pt track with a sliding #3B3B40 thumb.
struct KindSegment: View {
    var kind: ItemKind
    var onSelect: (ItemKind) -> Void
    @Namespace private var thumb
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 0) {
            segment(.event, L.event)
            segment(.task, L.task)
        }
        .padding(4)
        .frame(minHeight: 44)
        .background(Capsule().fill(EditorFill.well))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L.itemType)
    }

    private func segment(_ k: ItemKind, _ title: String) -> some View {
        let on = kind == k
        return Button { if !on { onSelect(k) } } label: {
            Text(title)
                .editorFont(.metaStrong, maxScale: 1.4)
                .foregroundStyle(on ? CalColor.text : CalColor.text2)
                .padding(.horizontal, 20)
                .frame(maxHeight: .infinity)
                .background {
                    if on {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(CalColor.bg4)
                            .overlay(alignment: .top) {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(LinearGradient(colors: [EditorFill.thumbEdge, .clear], startPoint: .top, endPoint: .center), lineWidth: 1)
                            }
                            .matchedGeometryEffect(id: "thumb", in: thumb)
                    }
                }
                .contentShape(Rectangle())
                .opacity(isEnabled || on ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Title block: circle · title

struct EditorTitleBlock: View {
    @Bindable var model: EditorModel
    var focus: FocusState<Bool>.Binding

    @Environment(\.dynamicTypeSize) private var dynamicType
    private var lineScale: CGFloat { min(1.6, EditorScale.factor(dynamicType)) }

    var body: some View {
        // The date and time live in their chips only (the owner removed the "tomorrow at 12:30"
        // line that used to repeat them under the title).
        HStack(alignment: .top, spacing: 10) {
            LeadingMark(model: model)
                .frame(height: 36 * lineScale)
            TitleField(model: model, focus: focus)
        }
    }
}

/// The category-coloured icon circle (events) or the done ring (tasks) left of the title.
struct LeadingMark: View {
    @Bindable var model: EditorModel
    @Environment(\.prefsStore) private var prefsStore

    var body: some View {
        let color = model.category.color
        if model.form.isTask {
            Button {
                withAnimation(.timingCurve(0.3, 0.8, 0.35, 1, duration: 0.25)) {
                    model.draft.toggleDone(now: model.clock.now())
                }
                CalHaptics.tap(enabled: prefsStore.prefs.haptics)
            } label: {
                TaskRing(color: color, isDone: model.form.isDone)
                    .scaleEffect(1.27)
                    .frame(width: 36, height: 36)
                    .contentShape(Circle())
            }
            .buttonStyle(CalPressStyle(scale: 0.88))
            .frame(width: 44, height: 44)
            .padding(.horizontal, -4)
            .accessibilityLabel(model.form.isDone ? L.markNotDone : L.markDone)
            .accessibilityAddTraits(model.form.isDone ? .isSelected : [])
            .disabled(model.isReadOnly)
        } else {
            Button { model.toggle(.category) } label: {
                CalIcon(model.draft.resolvedIcon, size: 20, stroke: 1.9)
                    .foregroundStyle(CalColor.onCategory)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(color))
                    .contentTransition(.opacity)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(CalPressStyle(scale: 0.9))
            .padding(.horizontal, -4)
            .accessibilityLabel(L.changeIcon)
            .accessibilityValue(model.category.localizedName(locale: model.clock.locale))
            .disabled(!model.canEditCategory)
        }
    }
}

/// The title, typed in place. Reads only the title and the kind, so picker edits don't touch the
/// text field (and keystrokes touch nothing else but the icon guess and the ✓).
struct TitleField: View {
    @Bindable var model: EditorModel
    var focus: FocusState<Bool>.Binding
    @Environment(\.editorStaticRender) private var staticRender

    var body: some View {
        let placeholder = model.kind == .task ? L.newTask : L.newEvent
        let title = model.title
        if staticRender || model.isLocked {
            Text(title.isEmpty ? placeholder : title)
                .editorFont(.headline)
                .foregroundStyle(title.isEmpty ? CalColor.text3 : CalColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(L.title)
                .accessibilityValue(title)
        } else {
            TextField(text: Binding(
                get: { model.title },
                set: { new in
                    let input = TitleInput(old: model.title, new: new)
                    if input.endsEditing { focus.wrappedValue = false }
                    model.draft.setTitle(input.text)
                }
            ), prompt: Text(placeholder).foregroundStyle(CalColor.text3), axis: .vertical) {
                Text(L.title)
            }
            .editorFont(.headline)
            .foregroundStyle(CalColor.text)
            .tint(CalColor.sun)
            .lineLimit(1...4)
            .submitLabel(.done)
            .focused(focus)
            .onSubmit { focus.wrappedValue = false }
            .textInputAutocapitalization(.sentences)
            .accessibilityLabel(L.title)
        }
    }
}

/// What a keystroke in the title field means. The field is multi-line (it wraps), so the
/// keyboard's ✓ arrives as a newline: that only ends editing and adds nothing. It used to become a
/// space, so ✓ on an empty title left " " behind and the "New event" placeholder disappeared.
/// A newline inside pasted text still becomes a space (`EditorDraft.setTitle`).
struct TitleInput: Equatable {
    var text: String
    var endsEditing: Bool

    init(text: String, endsEditing: Bool) {
        self.text = text
        self.endsEditing = endsEditing
    }

    init(old: String, new: String) {
        guard new.contains("\n") else { self.text = new; self.endsEditing = false; return }
        endsEditing = true
        let typedReturn = new.filter { $0 == "\n" }.count == 1 && new.replacingOccurrences(of: "\n", with: "") == old
        text = typedReturn ? old : new
    }
}

// MARK: - Chips

struct EditorChips: View {
    @Bindable var model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            line {
                chip(.date, model.dateChip, icon: "cal", muted: model.form.day == nil, label: L.date)
                if model.showsTimeChip {
                    chip(.time, model.timeChip, icon: "clock",
                         muted: model.form.isTask && model.form.taskTime == nil, label: L.time)
                }
            }
            // Category, alert and (events) repeat: as many per row as fit.
            FlowLayout(spacing: 8) {
                chip(.category, model.category.localizedName(locale: model.clock.locale),
                     dot: model.category.color, label: L.category)
                if model.showsAlertChip {
                    chip(.alert, model.alertChip, icon: "bell", muted: model.form.alert == nil, label: L.alert)
                }
                if model.showsRepeatChip {
                    chip(.recurrence, model.repeatChip, repeatGlyph: true,
                         muted: model.form.recurrence == nil && !model.form.recurrenceIsReadOnly, label: L.repeatLabel)
                }
            }
        }
    }

    /// Two chips side by side; stacked when they don't fit (large Dynamic Type).
    private func line<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        let c = content()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { c }
            VStack(alignment: .leading, spacing: 8) { c }
        }
    }

    private func chip(_ panel: EditorModel.Panel, _ title: String, icon: String? = nil, dot: Color? = nil,
                      repeatGlyph: Bool = false, muted: Bool = false, label: String) -> some View {
        let on = model.panel == panel
        return Button {
            withAnimation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.26)) { model.toggle(panel) }
        } label: {
            HStack(spacing: 8) {
                if let icon {
                    CalIcon(icon, size: 16).foregroundStyle(on ? CalColor.text : CalColor.text2)
                }
                if repeatGlyph {
                    RepeatGlyph().frame(width: 16, height: 16).foregroundStyle(on ? CalColor.text : CalColor.text2)
                }
                if let dot {
                    Circle().fill(dot).frame(width: 8, height: 8).padding(.horizontal, 4)
                }
                Text(title)
                    .editorFont(.metaStrong, maxScale: 1.8)
                    .lineLimit(1)
                    .foregroundStyle(muted && !on ? CalColor.text2 : CalColor.text)
            }
            .padding(.leading, 12)
            .padding(.trailing, 14)
            .frame(minHeight: CalMetrics.chipHeight)
            .background(Capsule().fill(on ? CalColor.bg4 : EditorFill.raised))
            .contentShape(Capsule().inset(by: -4))
            .animation(.easeOut(duration: 0.2), value: on)
        }
        .buttonStyle(CalPressStyle())
        .disabled(!model.canOpen(panel))
        .accessibilityLabel(label)
        .accessibilityValue(title)
        .accessibilityHint(model.canOpen(panel) ? L.opensPicker : "")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The repeat chip's mark, drawn like the CalDesign icons (24 pt design space, 1.6 pt round
/// strokes): two arrows chasing each other round a loop.
struct RepeatGlyph: View {
    var body: some View {
        RepeatGlyphShape()
            .stroke(.foreground, style: StrokeStyle(lineWidth: CalIcon.opticalStroke, lineCap: .round, lineJoin: .round))
            .accessibilityHidden(true)
    }
}

nonisolated struct RepeatGlyphShape: Shape {
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * k, y: rect.minY + y * k) }
        var path = Path()
        // Top arrow head and the upper run, turning down on the left.
        path.move(to: p(17, 2)); path.addLine(to: p(21, 6)); path.addLine(to: p(17, 10))
        path.move(to: p(21, 6)); path.addLine(to: p(7, 6))
        path.addQuadCurve(to: p(3, 10), control: p(3, 6)); path.addLine(to: p(3, 11))
        // Bottom arrow head and the lower run, turning up on the right.
        path.move(to: p(7, 22)); path.addLine(to: p(3, 18)); path.addLine(to: p(7, 14))
        path.move(to: p(3, 18)); path.addLine(to: p(17, 18))
        path.addQuadCurve(to: p(21, 14), control: p(21, 18)); path.addLine(to: p(21, 13))
        return path
    }
}
