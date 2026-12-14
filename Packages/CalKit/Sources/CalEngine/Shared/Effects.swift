import Foundation
import CalCore

/// Which motion a state change should run with. Each view maps these to its own animations;
/// the engine only says what kind of change it is.
public enum EngineMotion: Hashable, Sendable {
    /// A task ticked or unticked (Today: spring 0.36 s).
    case toggle
    /// Items moved between days or sections (Today: the prototype ease, 0.3 s).
    case move
    /// Rows reorder, collapse or change group (Tasks: 0.31 s ease).
    case reorder
}

/// Haptic feedback the engine asks for; the view plays it when the person has haptics on.
public enum EngineHaptic: Hashable, Sendable {
    case tap, success
}

/// What a model may do to the screen besides changing its own state: animate a store write, play
/// a haptic, show a toast. Views build one from their environment; tests use `.immediate`.
public struct EngineEffects: Sendable {
    public var animate: @MainActor @Sendable (EngineMotion, () -> Void) -> Void
    public var haptic: @MainActor @Sendable (EngineHaptic) -> Void
    public var showToast: ShowToastAction

    public init(animate: @escaping @MainActor @Sendable (EngineMotion, () -> Void) -> Void,
                haptic: @escaping @MainActor @Sendable (EngineHaptic) -> Void,
                showToast: ShowToastAction) {
        self.animate = animate
        self.haptic = haptic
        self.showToast = showToast
    }

    /// Runs changes at once, no haptics, toasts go to `toasts` (tests).
    public static func immediate(toasts: (@MainActor @Sendable (Toast) -> Void)? = nil) -> EngineEffects {
        EngineEffects(animate: { _, body in body() }, haptic: { _ in },
                      showToast: ShowToastAction { toasts?($0) })
    }
}
