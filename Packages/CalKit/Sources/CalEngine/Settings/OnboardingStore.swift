import Foundation
import Observation
import CalCore

/// Whether this device has finished (or skipped) the welcome screens.
///
/// Cal has no accounts: plans live on this iPhone and in the user's own iCloud. (Sign in with
/// Apple was dropped for v1 by the owner, 2026-12-14.) The App owns one
/// (`@State var onboarding = OnboardingStore()`), injects it with `.environment(onboarding)` and
/// shows the welcome screens with `.onboarding(_:)` until `hasOnboarded`.
@MainActor @Observable
public final class OnboardingStore {
    /// Whether the welcome screens have been finished (or skipped) on this device.
    public private(set) var hasOnboarded: Bool
    /// The confirmation after erasing all data. The welcome screen covers the app's toast host,
    /// so it shows the message itself once it appears (`onboarding(_:)`), then clears it.
    public var farewellMessage: String?

    @ObservationIgnored private let storage: OnboardingStorage

    /// Live: the flag in UserDefaults (the same key as before, so existing installs stay onboarded).
    public convenience init() {
        self.init(storage: DefaultsOnboardingStorage())
    }

    public init(storage: OnboardingStorage) {
        self.storage = storage
        self.hasOnboarded = storage.hasOnboarded
    }

    /// Previews/tests: nothing persisted.
    public static func preview(onboarded: Bool = true) -> OnboardingStore {
        let storage = MemoryOnboardingStorage()
        storage.hasOnboarded = onboarded
        return OnboardingStore(storage: storage)
    }

    public func finishOnboarding() {
        hasOnboarded = true
        storage.hasOnboarded = true
    }

    /// After erasing all data: show the welcome screens again.
    public func reset() {
        hasOnboarded = false
        storage.hasOnboarded = false
    }
}

// MARK: - Storage

@MainActor
public protocol OnboardingStorage: AnyObject {
    var hasOnboarded: Bool { get set }
}

/// Tests and previews.
@MainActor
public final class MemoryOnboardingStorage: OnboardingStorage {
    public var hasOnboarded = false
    public init() {}
}

/// The flag in UserDefaults ("settings.hasOnboarded", unchanged since the first builds).
@MainActor
final class DefaultsOnboardingStorage: OnboardingStorage {
    private let defaults = UserDefaults.standard
    private let onboardedKey = "settings.hasOnboarded"

    var hasOnboarded: Bool {
        get { defaults.bool(forKey: onboardedKey) }
        set { defaults.set(newValue, forKey: onboardedKey) }
    }
}
