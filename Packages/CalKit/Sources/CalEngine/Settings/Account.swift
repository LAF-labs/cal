import Foundation
import Observation
import Security
@preconcurrency import AuthenticationServices
import CalCore

/// The Sign in with Apple link and the onboarding flag, for this device.
///
/// Cal has no server: signing in only remembers the Apple user id (Keychain) so Settings can say
/// "Signed in with Apple" and fill the name. Plans sync through the user's own iCloud either way.
/// The App owns one (`@State var account = AccountStore()`), injects it with
/// `.environment(account)` and calls `refreshCredentialState()` at launch and when active.
@MainActor @Observable
public final class AccountStore {
    /// Apple's stable user id for this app, when signed in.
    public private(set) var appleUserID: String?
    /// Whether the welcome screens have been finished (or skipped) on this device.
    public private(set) var hasOnboarded: Bool

    public var isSignedIn: Bool { appleUserID != nil }
    /// Set when iOS reports the Apple ID link was stopped or removed (Settings › Sign in with Apple)
    /// while Cal thought it was signed in. Settings says so once; the user's plans are untouched.
    public private(set) var appleIDWasDisconnected = false
    /// Delete account's confirmation. The welcome screen covers the app's toast host, so it shows
    /// the message itself once it appears (`onboarding(_:)`), then clears it.
    public var farewellMessage: String?

    @ObservationIgnored private let storage: AccountStorage
    @ObservationIgnored private let credentialState: @Sendable (String) async -> CredentialState
    @ObservationIgnored nonisolated(unsafe) private var revokeObserver: NSObjectProtocol?

    public enum CredentialState: Sendable { case authorized, revoked, notFound, unknown }

    /// Live: Keychain + UserDefaults + `ASAuthorizationAppleIDProvider`.
    public convenience init() {
        self.init(storage: KeychainAccountStorage(), credentialState: AccountStore.appleCredentialState)
        revokeObserver = NotificationCenter.default.addObserver(
            forName: ASAuthorizationAppleIDProvider.credentialRevokedNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.disconnected() }
        }
    }

    public init(storage: AccountStorage, credentialState: @escaping @Sendable (String) async -> CredentialState) {
        self.storage = storage
        self.credentialState = credentialState
        self.appleUserID = storage.appleUserID
        self.hasOnboarded = storage.hasOnboarded
    }

    deinit {
        if let revokeObserver { NotificationCenter.default.removeObserver(revokeObserver) }
    }

    /// Previews/tests: signed in, onboarded, nothing persisted.
    public static func preview(signedIn: Bool = true, onboarded: Bool = true) -> AccountStore {
        let storage = MemoryAccountStorage()
        storage.appleUserID = signedIn ? "preview.user" : nil
        storage.hasOnboarded = onboarded
        return AccountStore(storage: storage) { _ in .authorized }
    }

    // MARK: Sign in with Apple

    /// Handles a finished Sign in with Apple request. Returns the given name Apple shares on the
    /// first sign-in only (nil afterwards), so the caller can fill an empty name.
    @discardableResult
    public func completeSignIn(_ result: Result<ASAuthorization, any Error>) -> String? {
        guard case .success(let authorization) = result,
              let credential = authorization.credential as? ASAuthorizationAppleIDCredential else { return nil }
        signedIn(userID: credential.user)
        let given = credential.fullName?.givenName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return given?.isEmpty == false ? given : nil
    }

    public func signedIn(userID: String) {
        appleUserID = userID
        storage.appleUserID = userID
        appleIDWasDisconnected = false
    }

    /// Settings › Sign out: forgets the Apple ID link on this iPhone. Plans and iCloud sync stay.
    public func signOut() {
        forgetAppleID()
        appleIDWasDisconnected = false
    }

    /// The user has seen the "disconnected" note.
    public func dismissDisconnectedNotice() {
        appleIDWasDisconnected = false
    }

    /// Re-checks the Apple ID link (the user can stop using Sign in with Apple in iOS Settings).
    /// Revoked or not found → forget it locally; the user's data is untouched.
    public func refreshCredentialState() async {
        guard let id = appleUserID else { return }
        switch await credentialState(id) {
        case .revoked, .notFound: if appleUserID == id { disconnected() }
        case .authorized, .unknown: break
        }
    }

    public func forgetAppleID() {
        appleUserID = nil
        storage.appleUserID = nil
    }

    private func disconnected() {
        guard appleUserID != nil else { return }
        forgetAppleID()
        appleIDWasDisconnected = true
    }

    // MARK: Onboarding

    public func finishOnboarding() {
        hasOnboarded = true
        storage.hasOnboarded = true
    }

    /// Delete account: forget the Apple ID link and show the welcome screens again.
    public func reset() {
        forgetAppleID()
        appleIDWasDisconnected = false
        hasOnboarded = false
        storage.hasOnboarded = false
    }

    nonisolated private static func appleCredentialState(_ userID: String) async -> CredentialState {
        await withCheckedContinuation { continuation in
            ASAuthorizationAppleIDProvider().getCredentialState(forUserID: userID) { state, _ in
                switch state {
                case .authorized: continuation.resume(returning: .authorized)
                case .revoked: continuation.resume(returning: .revoked)
                case .notFound: continuation.resume(returning: .notFound)
                default: continuation.resume(returning: .unknown)
                }
            }
        }
    }
}

// MARK: - Storage

@MainActor
public protocol AccountStorage: AnyObject {
    var appleUserID: String? { get set }
    var hasOnboarded: Bool { get set }
}

/// Tests and previews.
@MainActor
public final class MemoryAccountStorage: AccountStorage {
    public var appleUserID: String?
    public var hasOnboarded = false
    public init() {}
}

/// Apple user id in the Keychain (this device only), onboarding flag in UserDefaults.
@MainActor
final class KeychainAccountStorage: AccountStorage {
    private let service = "com.laflabs.cal.account"
    private let account = "appleUserID"
    private let defaults = UserDefaults.standard
    private let onboardedKey = "settings.hasOnboarded"
    private let installKey = "settings.accountInstallMarker"

    /// Keychain items outlive the app; UserDefaults don't. A missing marker means a fresh install,
    /// so a link left by a previous install is dropped (it would show "Signed in with Apple"
    /// although the user deleted the app, and Cal has no server to re-check it against).
    init() {
        if !defaults.bool(forKey: installKey) {
            SecItemDelete(baseQuery as CFDictionary)
            defaults.set(true, forKey: installKey)
        }
    }

    var hasOnboarded: Bool {
        get { defaults.bool(forKey: onboardedKey) }
        set { defaults.set(newValue, forKey: onboardedKey) }
    }

    var appleUserID: String? {
        get {
            var query = baseQuery
            query[kSecReturnData as String] = true
            query[kSecMatchLimit as String] = kSecMatchLimitOne
            var item: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
                  let data = item as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        set {
            SecItemDelete(baseQuery as CFDictionary)
            guard let newValue, let data = newValue.data(using: .utf8) else { return }
            var item = baseQuery
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(item as CFDictionary, nil)
        }
    }

    private var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }
}
