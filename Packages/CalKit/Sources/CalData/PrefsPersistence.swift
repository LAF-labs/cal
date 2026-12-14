import Foundation
import CalCore

/// The slice of `NSUbiquitousKeyValueStore` we use (a fake stands in for it in tests).
@MainActor
public protocol CloudKeyValueStore: AnyObject {
    func object(forKey key: String) -> Any?
    func set(_ value: Any?, forKey key: String)
    func removeObject(forKey key: String)
    @discardableResult func synchronize() -> Bool
}

extension NSUbiquitousKeyValueStore: CloudKeyValueStore {}

/// Persists `Prefs`: everything in UserDefaults (works offline, survives iCloud sign-out), and
/// the personal fields in iCloud key-value storage so they follow the user to other devices.
/// Haptics stay per device.
///
/// Usage (App): `let sync = PrefsPersistence(store: prefsStore); sync.start()` — keep it alive.
@MainActor
public final class PrefsPersistence {
    public let store: PrefsStore
    private let defaults: UserDefaults
    private let cloud: CloudKeyValueStore?
    private var observer: NSObjectProtocol?
    private var applyingRemote = false
    /// Called after every prefs change (local or from another device). `PrefsStore.onChange` is
    /// taken by this class, so hook here instead.
    public var didChange: (@MainActor (Prefs) -> Void)?

    static let localKey = "cal.prefs.v1"

    enum CloudKey {
        static let name = "prefs.name"
        static let weekStart = "prefs.weekStart"
        static let hour24 = "prefs.hour24"
        static let defaultLength = "prefs.defaultLength"
        static let defaultAlert = "prefs.defaultAlert"
        static let morningSummary = "prefs.morningSummary"
        /// Sentinel stored for "nil" so a cleared value syncs too.
        static let none = "none"
    }

    /// - Parameter cloud: `NSUbiquitousKeyValueStore.default` in the app (needs the
    ///   `com.apple.developer.ubiquity-kvstore-identifier` entitlement); nil = local only.
    public init(store: PrefsStore, defaults: UserDefaults = .standard, cloud: CloudKeyValueStore? = NSUbiquitousKeyValueStore.default) {
        self.store = store
        self.defaults = defaults
        self.cloud = cloud
    }

    isolated deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    /// Loads saved prefs into the store, then saves every change and follows other devices.
    public func start() {
        var prefs = loadLocal() ?? store.prefs
        // No `synchronize()` here: it blocks launch, and the system syncs the key-value store on its
        // own; values that arrive later come through `didChangeExternallyNotification`.
        if let cloud { prefs = Self.merge(cloud: cloud, into: prefs) }
        applyingRemote = true
        store.prefs = prefs
        applyingRemote = false
        saveLocal(prefs)

        store.onChange = { [weak self] prefs in self?.persist(prefs) }

        if let kvs = cloud as? NSUbiquitousKeyValueStore {
            observer = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: kvs, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.cloudDidChange() }
            }
        }
    }

    /// Re-reads iCloud values (called on external change; tests call it directly).
    public func cloudDidChange() {
        guard let cloud else { return }
        let merged = Self.merge(cloud: cloud, into: store.prefs)
        guard merged != store.prefs else { return }
        applyingRemote = true
        store.prefs = merged
        applyingRemote = false
        saveLocal(merged)
    }

    /// Forgets synced prefs (Delete account). Local defaults are reset too.
    public func eraseAll() {
        defaults.removeObject(forKey: Self.localKey)
        for key in [CloudKey.name, CloudKey.weekStart, CloudKey.hour24, CloudKey.defaultLength, CloudKey.defaultAlert, CloudKey.morningSummary] {
            cloud?.removeObject(forKey: key)
        }
        cloud?.synchronize()
        applyingRemote = true
        store.prefs = Prefs()
        applyingRemote = false
    }

    private func persist(_ prefs: Prefs) {
        saveLocal(prefs)
        didChange?(prefs)
        guard !applyingRemote, let cloud else { return }
        Self.write(prefs, to: cloud)
    }

    private func loadLocal() -> Prefs? {
        guard let data = defaults.data(forKey: Self.localKey) else { return nil }
        return try? JSONDecoder().decode(Prefs.self, from: data)
    }

    private func saveLocal(_ prefs: Prefs) {
        if let data = try? JSONEncoder().encode(prefs) { defaults.set(data, forKey: Self.localKey) }
    }

    // MARK: Cloud mapping

    /// Writes the keys whose value differs from iCloud's. A key iCloud doesn't have yet is
    /// written only when it isn't the default: resetting prefs (Delete account) must leave the
    /// key-value store empty, not fill it with defaults that then sync everywhere.
    static func write(_ p: Prefs, to cloud: CloudKeyValueStore) {
        let d = Prefs()
        func put(_ value: Any?, default fallback: Any?, _ key: String) {
            let v = value ?? CloudKey.none
            let current = cloud.object(forKey: key)
            if current == nil, isEqual(v, fallback ?? CloudKey.none) { return }
            if !isEqual(current, v) { cloud.set(v, forKey: key) }
        }
        put(p.name, default: d.name, CloudKey.name)
        put(p.weekStart, default: d.weekStart, CloudKey.weekStart)
        put(p.hour24, default: d.hour24, CloudKey.hour24)
        put(p.defaultLength, default: d.defaultLength, CloudKey.defaultLength)
        put(p.defaultAlert, default: d.defaultAlert, CloudKey.defaultAlert)
        put(p.morningSummary, default: d.morningSummary, CloudKey.morningSummary)
    }

    /// Cloud values win for keys that exist there; missing keys keep the local value.
    static func merge(cloud: CloudKeyValueStore, into local: Prefs) -> Prefs {
        var p = local
        func value(_ key: String) -> Any?? {
            guard let v = cloud.object(forKey: key) else { return nil }        // never synced
            if let s = v as? String, s == CloudKey.none { return .some(nil) }  // synced as nil
            return .some(v)
        }
        if case let s as String = value(CloudKey.name) ?? nil { p.name = s }
        if let v = value(CloudKey.weekStart) { p.weekStart = (v as? NSNumber)?.intValue }
        if let v = value(CloudKey.hour24) { p.hour24 = (v as? NSNumber)?.boolValue }
        if case let n as NSNumber = value(CloudKey.defaultLength) ?? nil { p.defaultLength = n.doubleValue }
        if let v = value(CloudKey.defaultAlert) { p.defaultAlert = (v as? NSNumber)?.doubleValue }
        if case let n as NSNumber = value(CloudKey.morningSummary) ?? nil { p.morningSummary = n.boolValue }
        return p
    }

    private static func isEqual(_ a: Any?, _ b: Any) -> Bool {
        guard let a = a as? NSObject, let b = b as? NSObject else { return false }
        return a.isEqual(b)
    }
}
