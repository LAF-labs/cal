import SwiftUI
import CalCore

/// The pill-shaped toast (52 pt): optional category dot, text, optional sun action. Dark in both schemes.
public struct ToastView: View {
    public var toast: Toast
    public var dotColor: Color?
    public var onAction: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The scheme of the screen underneath (the pill itself always renders dark).
    @Environment(\.colorScheme) private var scheme

    public init(_ toast: Toast, dotColor: Color?, onAction: @escaping () -> Void) {
        self.toast = toast
        self.dotColor = dotColor
        self.onAction = onAction
    }

    public var body: some View {
        HStack(spacing: 10) {
            // Dot + message read as one element; the action stays its own button, so VoiceOver
            // and UI tests reach (and tap) Undo itself rather than the middle of the pill.
            HStack(spacing: 10) {
                if let dotColor {
                    Circle().fill(dotColor).frame(width: 8, height: 8)
                }
                message
                    .calFont(.callout)
                    .foregroundStyle(CalColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(toast.fullText)
            .accessibilityIdentifier(CalA11yID.toast)
            if let title = toast.actionTitle {
                Button(action: onAction) {
                    Text(title)
                        .calFont(Self.actionStyle)
                        .foregroundStyle(CalColor.sun)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.calPress)
                .accessibilityIdentifier(CalA11yID.toastAction)
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 6)
        .padding(.vertical, 4)
        .frame(minHeight: 52)
        .background {
            // A solid pill (the old 90 % fill over a material looked the same but cost a backdrop
            // blur), with the shadow on the shape only, not on the composited text and button.
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(CalColor.toastFill)
                .shadow(color: .black.opacity(scheme == .dark ? 0.35 : 0.18), radius: 15, y: 10)
            RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(
                LinearGradient(colors: [.white.opacity(0.1), .clear], startPoint: .top, endPoint: .center), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        // The toast is the same dark pill in both schemes (a high-contrast snackbar over daylight
        // screens): every token inside resolves to its dark value, so Undo stays sun-yellow.
        .environment(\.colorScheme, .dark)
    }

    /// One line, as designed (wraps to two only at accessibility sizes). With a subject, only the
    /// subject truncates; the words around it (the Korean verb, "Moved … to tomorrow") stay whole.
    /// The action ("Undo"): Text 15 bold, scaled with Dynamic Type like the message.
    static let actionStyle = CalTextStyle(.text, size: 15, weight: .bold, lineHeight: 20, relativeTo: .callout)

    @ViewBuilder private var message: some View {
        if let parts = toast.subjectParts, let subject = toast.subject, !typeSize.isAccessibilitySize {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if !parts.before.isEmpty { Text(parts.before).fixedSize() }
                Text(subject).lineLimit(1).truncationMode(.tail).layoutPriority(-1)
                if !parts.after.isEmpty { Text(parts.after).fixedSize() }
            }
        } else {
            Text(toast.fullText)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                .truncationMode(.tail)
        }
    }
}

extension View {
    /// Installs `\.showToast` and shows toasts above the tab island. One toast at a time;
    /// a new one replaces the old. Auto-dismisses after 4.8 s.
    /// - Parameters:
    ///   - bottom: distance from the bottom screen edge (96 above the island, 30 in Settings).
    ///   - keepsContentSafeArea: false (the app shell): the content reaches the bottom screen edge
    ///     and places its own chrome. True: the content keeps its bottom safe area, keyboard
    ///     included, and only the toast layer reaches the edge. Use it on a screen with a text field
    ///     and bottom buttons (onboarding): ignoring the container's bottom edge also dropped the
    ///     keyboard's, so the buttons stayed behind the keyboard.
    public func toastHost(bottom: CGFloat = CalMetrics.toastBottom, keepsContentSafeArea: Bool = false) -> some View {
        modifier(ToastHostModifier(bottom: bottom, keepsContentSafeArea: keepsContentSafeArea))
    }
}

/// `ignoresSafeArea(.container, edges: .bottom)` when `active`.
private struct IgnoresBottomContainer: ViewModifier {
    var active: Bool
    func body(content: Content) -> some View {
        if active { content.ignoresSafeArea(.container, edges: .bottom) } else { content }
    }
}

private struct ToastHostModifier: ViewModifier {
    let bottom: CGFloat
    var keepsContentSafeArea = false
    @State private var current: Toast?
    @State private var dismissTask: Task<Void, Never>?
    @Environment(\.calendarStore) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .environment(\.showToast, ShowToastAction { toast in show(toast) })
            .environment(\.dismissToast, DismissToastAction { dismiss() })
            .overlay(alignment: .bottom) {
                ZStack {
                    if let toast = current {
                        ToastView(toast, dotColor: toast.categoryID.flatMap { store.category(id: $0)?.color }) {
                            dismiss()
                            toast.action?()
                        }
                        .id(toast.id)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 12)))
                    }
                }
                .padding(.horizontal, CalMetrics.gutter)
                .padding(.bottom, bottom)
                .animation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.23), value: current?.id)
                .modifier(IgnoresBottomContainer(active: keepsContentSafeArea))
            }
            .modifier(IgnoresBottomContainer(active: !keepsContentSafeArea))
    }

    private func show(_ toast: Toast) {
        current = toast
        AccessibilityNotification.Announcement(toast.fullText).post()
        dismissTask?.cancel()
        dismissTask = Task {
            try? await Task.sleep(for: .seconds(4.8))
            guard !Task.isCancelled else { return }
            if current?.id == toast.id { current = nil }
        }
    }

    private func dismiss() {
        dismissTask?.cancel()
        current = nil
    }
}

/// Hides the toast on screen now (if any). Set by `toastHost`; the item sheet calls it when it
/// opens, so an earlier "Done … · Undo" doesn't linger behind the sheet.
public struct DismissToastAction: Sendable {
    private let action: @MainActor @Sendable () -> Void
    public init(_ action: @escaping @MainActor @Sendable () -> Void) { self.action = action }
    @MainActor public func callAsFunction() { action() }
}

extension EnvironmentValues {
    @Entry public var dismissToast = DismissToastAction {}
}

#Preview("Toast") {
    struct Demo: View {
        @Environment(\.showToast) private var showToast
        var body: some View {
            VStack(spacing: 12) {
                Button("Deleted") {
                    showToast(Toast("Deleted “Team sync”", actionTitle: "Undo", categoryID: CalCategory.workID) {})
                }
                Button("Plain") { showToast(Toast("3 tasks moved to today")) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CalColor.bg)
        }
    }
    return Demo().toastHost()
}

#Preview("Toast view") {
    VStack {
        ToastView(Toast("Added to tomorrow", actionTitle: "Show"), dotColor: CalColor.coral) {}
        ToastView(Toast("Done “Call Grandma”", actionTitle: "Undo"), dotColor: nil) {}
        ToastView(Toast("Moved “%@” to tomorrow", subject: "Book flights to Lisbon and the hotel", actionTitle: "Undo"), dotColor: CalColor.coral) {}
        ToastView(Toast("‘%@’을 내일로 옮겼어요", subject: "리스본 항공권과 호텔 예약하기", actionTitle: "실행 취소"), dotColor: CalColor.coral) {}
    }
    .padding(20)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(CalColor.bg)
}
