import Foundation
import UserNotifications

/// The sheet's view of notification permission: whether alerts can arrive (for the "notifications
/// are off" hint) and the system prompt, asked before the first save that schedules an alert so the
/// prompt doesn't cover the "added" toast and its Undo. Inject a fake with `.environment(\.editorNotifications, …)`.
public struct EditorNotifications: Sendable {
    public enum Status: Sendable, Hashable { case allowed, denied, notDetermined, unknown }

    public var status: @MainActor @Sendable () async -> Status
    /// Shows the system prompt (only when not determined yet). Returns the status afterwards.
    public var request: @MainActor @Sendable () async -> Status
    /// Whether `status` can tell anything. A save that would schedule an alert while the status
    /// is still `.unknown` (the first read hasn't finished) reads it first, so the system prompt
    /// still comes before the toast (E-6, EL-16). False for `.none`, which never knows.
    public var readsStatus: Bool

    public init(status: @escaping @MainActor @Sendable () async -> Status,
                request: @escaping @MainActor @Sendable () async -> Status,
                readsStatus: Bool = true) {
        self.status = status
        self.request = request
        self.readsStatus = readsStatus
    }

    /// The real notification center (only inside an app bundle: test runners have no center).
    public static let live = EditorNotifications(
        status: {
            guard isAppBundle else { return .unknown }
            return Self.map(await UNUserNotificationCenter.current().notificationSettings().authorizationStatus)
        },
        request: {
            guard isAppBundle else { return .unknown }
            let center = UNUserNotificationCenter.current()
            let now = Self.map(await center.notificationSettings().authorizationStatus)
            guard now == .notDetermined else { return now }
            // Same options as the app's scheduler.
            let ok = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            return ok ? .allowed : .denied
        })

    /// Permission unknown, nothing asked (previews, snapshots).
    public static let none = EditorNotifications(status: { .unknown }, request: { .unknown }, readsStatus: false)

    private static var isAppBundle: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    private static func map(_ s: UNAuthorizationStatus) -> Status {
        switch s {
        case .authorized, .provisional, .ephemeral: .allowed
        case .denied: .denied
        case .notDetermined: .notDetermined
        @unknown default: .unknown
        }
    }
}
