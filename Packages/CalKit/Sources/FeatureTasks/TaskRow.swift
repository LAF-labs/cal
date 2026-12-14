import SwiftUI
import UIKit
import CalCore
import CalDesign

/// Callbacks a row sends up to the screen.
struct TaskRowActions {
    var toggleDone: () -> Void
    var edit: () -> Void
    var moveToTomorrow: (() -> Void)?
    var pickDate: () -> Void
    var duplicate: () -> Void
    var delete: () -> Void
    /// The row opened (or closed, nil) its swipe actions.
    var setOpen: (TasksScreenModel.OpenSwipe.Edge?) -> Void
}

/// One 52 pt task row: ring (44 pt target), title, due label. Swipe right = done,
/// swipe left = Tomorrow + Delete. Long press = context menu.
struct TaskRow: View {
    /// Words and state from CalEngine (`TasksScreen.Row`).
    let row: TasksScreen.Row
    let color: Color
    let actions: TaskRowActions

    private var task: CalTask { row.task }
    /// "10:00", "Yesterday 18:00", "Tue" …; empty = nothing.
    private var dueLabel: String { row.dueLabel }
    private var isLate: Bool { row.isLate }
    private var openEdge: TasksScreenModel.OpenSwipe.Edge? { row.openEdge }
    /// Another row has its swipe actions open: a tap or long press here only closes that row.
    private var otherRowOpen: Bool { row.otherRowOpen }

    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Live finger translation; 0 when not dragging.
    @State private var drag: CGFloat = 0
    @State private var dragging = false
    @State private var pastCommit = false

    // Geometry of the swipe actions.
    static let actionSize: CGFloat = 44
    static let actionGap: CGFloat = 8
    /// Trailing: Tomorrow + Delete (or Delete alone) + the gap to the content.
    private var trailingWidth: CGFloat {
        let n: CGFloat = actions.moveToTomorrow == nil ? 1 : 2
        return n * Self.actionSize + (n - 1) * Self.actionGap + 12
    }
    private let leadingWidth: CGFloat = 44 + 12
    /// Past this a leading swipe ticks the task on release.
    private let commitDistance: CGFloat = 96

    private var restingOffset: CGFloat {
        switch openEdge {
        case .trailing: -trailingWidth
        case .leading: leadingWidth
        case nil: 0
        }
    }

    private var offset: CGFloat {
        let raw = restingOffset + drag
        // Rubber band past the revealed actions.
        if raw < -trailingWidth { return -trailingWidth - rubber(-trailingWidth - raw) }
        if raw > commitDistance + 24 { return commitDistance + 24 + rubber(raw - commitDistance - 24) }
        return raw
    }

    private func rubber(_ x: CGFloat) -> CGFloat { 48 * (1 - 1 / (x / 120 + 1)) }

    var body: some View {
        ZStack {
            swipeBackground
            content
                .background(CalColor.bg3)
                .offset(x: offset)
        }
        // 52 pt rows; at accessibility text sizes the row grows so the title can wrap.
        .frame(minHeight: CalMetrics.taskRow, maxHeight: typeSize.isAccessibilitySize ? nil : CalMetrics.taskRow)
        .gesture(HorizontalPan(onChange: dragChanged, onEnd: dragEnded))
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: CalRadius.row, style: .continuous))
        .contextMenu { if !otherRowOpen { menu } }
        .overlay {
            if otherRowOpen {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { actions.setOpen(nil) }
                    .onLongPressGesture(minimumDuration: 0.25) { actions.setOpen(nil) }
                    .accessibilityHidden(true)
            }
        }
        .animation(dragging ? nil : reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.32, bounce: 0.12), value: openEdge)
    }

    // MARK: Content

    private var content: some View {
        HStack(spacing: 10) {
            TaskRingButton(color: color, isDone: task.isDone, title: row.ringLabel, action: actions.toggleDone)
                .accessibilityIdentifier(CalA11yID.taskRing)
                .padding(.leading, -2)
                .accessibilityActions { accessibilityActionsList }
            Button(action: bodyTapped) {
                let large = typeSize.isAccessibilitySize
                let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                                   : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    Text(task.title)
                        .calFont(.body)
                        .foregroundStyle(task.isDone ? CalColor.text3 : CalColor.text)
                        .strikethrough(task.isDone, pattern: .solid, color: CalColor.text3)
                        .lineLimit(large ? 4 : 1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .animation(.easeOut(duration: 0.2), value: task.isDone)
                    if !dueLabel.isEmpty {
                        Text(dueLabel)
                            .calFont(.meta)
                            .foregroundStyle(isLate ? CalColor.late : task.isDone ? CalColor.text3 : CalColor.text2)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .padding(.vertical, large ? 10 : 0)
                .padding(.trailing, 2)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(TaskBodyPressStyle())
            .accessibilityLabel(row.bodyLabel)
            .accessibilityHint(TasksCopy.edit)
            .accessibilityActions { accessibilityActionsList }
        }
    }

    private func bodyTapped() {
        if openEdge != nil { actions.setOpen(nil) } else { actions.edit() }
    }

    // MARK: Swipe

    @ViewBuilder
    private var swipeBackground: some View {
        let reveal = offset
        HStack(spacing: Self.actionGap) {
            if reveal > 0 {
                let progress = min(1, reveal / leadingWidth)
                Button(action: actions.toggleDone) {
                    actionCircle(icon: task.isDone ? "x" : "check", fill: color, ink: CalColor.onCategory)
                        .scaleEffect(pastCommit ? 1.12 : 0.6 + 0.4 * progress)
                        .opacity(Double(progress))
                }
                .buttonStyle(.calPress)
                // On the Button, not its content, so VoiceOver names the button itself.
                .accessibilityLabel(TasksCopy.swipeDone(isDone: task.isDone))
                .animation(.spring(duration: 0.25, bounce: 0.3), value: pastCommit)
                Spacer(minLength: 0)
            } else if reveal < 0 {
                let progress = min(1, -reveal / trailingWidth)
                Spacer(minLength: 0)
                if let tomorrow = actions.moveToTomorrow {
                    Button(action: tomorrow) {
                        actionCircle(icon: "sun", fill: CalColor.sunFill, ink: CalColor.ink)
                    }
                    .buttonStyle(.calPress)
                    .accessibilityLabel(TasksCopy.tomorrow)
                    .accessibilityIdentifier(CalA11yID.taskSwipeTomorrow)
                    .scaleEffect(0.6 + 0.4 * progress)
                    .opacity(Double(progress))
                }
                Button(action: actions.delete) {
                    actionCircle(icon: "trash", fill: CalColor.danger, ink: CalColor.onDanger)
                }
                .buttonStyle(.calPress)
                .accessibilityLabel(TasksCopy.delete)
                .accessibilityIdentifier(CalA11yID.taskSwipeDelete)
                .scaleEffect(0.6 + 0.4 * progress)
                .opacity(Double(progress))
            }
        }
        // Empty while the row is closed; once swiped open, VoiceOver can reach the labelled buttons
        // (the row's own actions rotor offers the same actions at any time).
    }

    private func actionCircle(icon: String, fill: Color, ink: Color) -> some View {
        CalIcon(CalIcon.exists(icon) ? icon : "check", size: 20, stroke: 1.8)
            .foregroundStyle(ink)
            .frame(width: Self.actionSize, height: Self.actionSize)
            .background(Circle().fill(fill))
            .contentShape(Circle())
    }

    private func dragChanged(_ x: CGFloat) {
        dragging = true
        // No leading swipe from the trailing-open state beyond closing it, and vice versa.
        var d = x
        if openEdge == .trailing { d = min(d, trailingWidth + commitDistance) }
        drag = d
        let committing = restingOffset + d > commitDistance
        if committing != pastCommit {
            pastCommit = committing
            if committing { CalHaptics.tap(enabled: prefsStore.prefs.haptics) }
        }
    }

    private func dragEnded(_ x: CGFloat, _ velocity: CGFloat) {
        let final = restingOffset + x
        let projected = final + velocity * 0.12
        let wasCommitting = pastCommit
        dragging = false
        pastCommit = false
        let spring = reduceMotion ? Animation.easeOut(duration: 0.2) : .spring(duration: 0.32, bounce: 0.12)
        withAnimation(spring) {
            drag = 0
            if wasCommitting {
                actions.setOpen(nil)
                actions.toggleDone()
            } else if final > 24 && projected > leadingWidth * 0.6 {
                actions.setOpen(.leading)
            } else if final < -24 && projected < -trailingWidth * 0.5 {
                actions.setOpen(.trailing)
            } else {
                actions.setOpen(nil)
            }
        }
    }

    // MARK: Menu and accessibility

    @ViewBuilder
    private var menu: some View {
        Button(action: actions.toggleDone) {
            if task.isDone {
                Label { Text(TasksCopy.markNotDone) } icon: { Image(systemName: "circle") }
            } else {
                Label { Text(TasksCopy.markDone) } icon: { Image(systemName: "checkmark.circle") }
            }
        }
        Button(action: actions.edit) {
            Label { Text(TasksCopy.edit) } icon: { Image(systemName: "pencil") }
        }
        if let tomorrow = actions.moveToTomorrow {
            Button(action: tomorrow) {
                Label { Text(TasksCopy.moveToTomorrow) } icon: { Image(systemName: "sun.max") }
            }
        }
        Button(action: actions.pickDate) {
            Label { Text(TasksCopy.pickADate) } icon: { Image(systemName: "calendar") }
        }
        Button(action: actions.duplicate) {
            Label { Text(TasksCopy.duplicate) } icon: { Image(systemName: "plus.square.on.square") }
        }
        Divider()
        Button(role: .destructive, action: actions.delete) {
            Label { Text(TasksCopy.delete) } icon: { Image(systemName: "trash") }
        }
    }

    @ViewBuilder
    private var accessibilityActionsList: some View {
        Button(TasksCopy.markLabel(isDone: task.isDone), action: actions.toggleDone)
        if let tomorrow = actions.moveToTomorrow {
            Button(TasksCopy.moveToTomorrow, action: tomorrow)
        }
        Button(TasksCopy.pickADate, action: actions.pickDate)
        Button(TasksCopy.duplicate, action: actions.duplicate)
        Button(TasksCopy.delete, action: actions.delete)
    }
}

/// Dims the title while the body is pressed (prototype `.body:active .tt{opacity:.7}`).
private struct TaskBodyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Horizontal pan

/// A pan that only begins when the finger moves mostly sideways, so vertical scrolling and the
/// chip strip keep working. Reports the x translation and, on release, the x velocity.
struct HorizontalPan: UIGestureRecognizerRepresentable {
    var onChange: (CGFloat) -> Void
    var onEnd: (CGFloat, CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        pan.maximumNumberOfTouches = 1
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let x = pan.translation(in: pan.view).x
        switch pan.state {
        case .began, .changed: onChange(x)
        case .ended: onEnd(x, pan.velocity(in: pan.view).x)
        case .cancelled, .failed: onEnd(0, 0)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y) * 1.3
        }
    }
}
