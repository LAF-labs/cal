import UIKit

/// Light haptics, gated by the user's Haptics preference (`Prefs.haptics`).
/// Prefer SwiftUI's `.sensoryFeedback` on views; use this from actions.
public enum CalHaptics {
    /// Ticks, completions, toggles.
    public static func tap(enabled: Bool = true) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// Saved, deleted.
    public static func success(enabled: Bool = true) {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
