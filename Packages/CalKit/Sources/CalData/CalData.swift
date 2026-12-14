import Foundation
import SwiftData
import EventKit
import CalCore

/// Everything the app needs from the data layer, wired together.
///
/// At launch, without blocking the first frame:
/// ```swift
/// let prefs = CalDataStack.startPrefs(prefsStore)            // in App.init (cheap; appearance needs it)
/// let data = await CalDataStack.make(prefs: prefs)           // store opened off the main actor
/// ```
/// Or synchronously (tests, previews):
/// ```swift
/// let data = CalDataStack(prefsStore: prefsStore)
/// RootView()
///     .environment(\.calendarStore, data.store)
///     .modelContainer(data.container)               // optional
/// // on scenePhase == .active: data.becameActive()
/// // prefs changes update data.store.clock and notifications automatically
/// // data.store.onError = { showToast(Toast($0.message())) }
/// ```
@MainActor
public final class CalDataStack {
    public let container: ModelContainer
    public let location: CalStoreLocation
    /// Set when the store on disk couldn't be opened and was moved aside (see
    /// `CalDataContainer.open`); the app may tell the user their data is being restored.
    public let recoveredStore: URL?
    /// What happened to the store on disk at launch (DS-4). `.unavailable`: the app runs on an
    /// empty in-memory store; tell the user, and don't let them think edits are kept.
    public let recovery: StoreRecovery
    public let store: LiveStore
    public let sync: SyncMonitor
    public let prefs: PrefsPersistence
    public let notifications: NotificationScheduler
    public let eventKit: EventKitSource
    /// Removes Cal's data from iCloud on Delete account (nil when CloudKit was never used here).
    public let cloudEraser: CloudDataEraser?
    /// The iCloud half of Delete account.
    public let cloudErase: CloudErase
    /// Account-wide flags (category seeding, Delete account), shared with `store`.
    let accountFlags: CloudKeyValueStore
    private var observers: [NSObjectProtocol] = []

    isolated deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// Loads saved prefs into `prefsStore` and starts saving and syncing them. Cheap (no iCloud
    /// round trip), so the app can call it before its first frame.
    public static func startPrefs(_ prefsStore: PrefsStore, defaults: UserDefaults = .standard) -> PrefsPersistence {
        let prefs = PrefsPersistence(store: prefsStore, defaults: defaults)
        prefs.start()
        return prefs
    }

    /// The slow part of launch, under way on a background thread: the ubiquity token, opening the
    /// SwiftData + CloudKit store, the first read and EventKit's connection.
    public struct Opening: Sendable {
        struct Opened: Sendable {
            var container: ModelContainer
            var location: CalStoreLocation
            var recoveredStore: URL?
            var recovery: StoreRecovery
            var hasICloudAccount: Bool
            var snapshot: StoreSnapshot
        }
        let task: Task<Opened, Never>
    }

    /// Starts opening the store right away, off the main actor. Call as early as possible (App
    /// init) so it runs while SwiftUI builds the first frame; then `make(prefs:opening:)`.
    public nonisolated static func beginOpening() -> Opening {
        Opening(task: Task.detached(priority: .userInitiated) {
            let hasAccount = FileManager.default.ubiquityIdentityToken != nil
            let store = CalDataContainer.open(hasICloudAccount: hasAccount)
            let options = ReadOptions.atLaunch(syncsWithICloud: store.location.syncsWithICloud)
            let snapshot = LiveStore.snapshot(from: ModelContext(store.container), options: options)
            // The first call loads EventKit's connection (~30 ms cold); later ones are cheap.
            _ = EKEventStore.authorizationStatus(for: .event)
            return Opening.Opened(container: store.container, location: store.location, recoveredStore: store.recoveredStore,
                                  recovery: store.recovery, hasICloudAccount: hasAccount, snapshot: snapshot)
        })
    }

    /// Waits for the store to open (see `beginOpening`), then wires everything up on the main actor.
    public static func make(
        prefs: PrefsPersistence, opening: Opening = beginOpening(), defaults: UserDefaults = .standard
    ) async -> CalDataStack {
        let opened = await opening.task.value
        return CalDataStack(prefs: prefs, defaults: defaults, container: opened.container, location: opened.location,
                            recoveredStore: opened.recoveredStore, recovery: opened.recovery,
                            hasICloudAccount: opened.hasICloudAccount, snapshot: opened.snapshot)
    }

    /// Opens everything on the calling (main) thread. Prefer `make(prefs:)` at launch.
    public convenience init(prefsStore: PrefsStore, defaults: UserDefaults = .standard) {
        let prefs = Self.startPrefs(prefsStore, defaults: defaults)
        let hasAccount = FileManager.default.ubiquityIdentityToken != nil
        let store = CalDataContainer.open(hasICloudAccount: hasAccount)
        self.init(prefs: prefs, defaults: defaults, container: store.container, location: store.location,
                  recoveredStore: store.recoveredStore, recovery: store.recovery, hasICloudAccount: hasAccount, snapshot: nil)
    }

    private init(
        prefs: PrefsPersistence, defaults: UserDefaults, container: ModelContainer, location: CalStoreLocation,
        recoveredStore: URL?, recovery: StoreRecovery, hasICloudAccount: Bool, snapshot: StoreSnapshot?
    ) {
        self.recoveredStore = recoveredStore
        self.recovery = recovery
        self.prefs = prefs
        let prefsStore = prefs.store
        self.container = container
        self.location = location
        let containerID = CalDataContainer.cloudKitContainerIdentifier
        if location.syncsWithICloud { defaults.set(true, forKey: CloudEraseFlags.cloudUsed) }
        // CloudKit APIs trap without the entitlement; having opened the store with CloudKit on this
        // device proves it's there.
        let cloudKitUsable = defaults.bool(forKey: CloudEraseFlags.cloudUsed)
        let eraser: CloudDataEraser? = cloudKitUsable ? CloudKitZoneEraser(containerIdentifier: containerID) : nil
        let sync = SyncMonitor(
            location: location,
            accountStatus: cloudKitUsable ? SyncMonitor.liveAccountStatus(containerIdentifier: containerID) : nil,
            initiallyAvailable: hasICloudAccount
        )
        self.cloudEraser = eraser
        self.sync = sync
        self.cloudErase = CloudErase(defaults: defaults, eraser: eraser, isReachable: {
            sync.state.isOn && sync.location.syncsWithICloud && FileManager.default.ubiquityIdentityToken != nil
        })
        self.eventKit = EventKitSource()
        self.notifications = NotificationScheduler()
        let flags = NSUbiquitousKeyValueStore.default
        self.accountFlags = flags
        self.store = LiveStore(
            container: container, clock: .live(prefs: prefsStore.prefs), external: eventKit,
            accountFlags: flags, syncsWithICloud: location.syncsWithICloud, initialSnapshot: snapshot
        )
        store.prefs = { prefsStore.prefs }
        if location != .inMemory {
            store.notifications = notifications
            store.snapshotDirectory = CalSharedContainer.directory()
        }
        // else: the real store couldn't be opened (`recovery`). Planning reminders or a widget
        // snapshot from an empty store would delete the good ones (RL-2), so neither runs.
        prefs.didChange = { [weak store] new in
            store?.clock = .live(prefs: new)
            store?.prefsDidChange(new)
        }
        let center = NotificationCenter.default
        // Travel: date-only values are floating days, re-read for the new zone right away.
        observers.append(center.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.store.clock = .live(prefs: self.prefs.store.prefs)
            }
        })
        // Another device seeded or deleted a category, or deleted the account.
        let flagKeys: Set<String> = [AccountFlagKey.categoriesSeeded, AccountFlagKey.deletedBuiltIns, AccountFlagKey.accountDeletedAt]
        observers.append(center.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: flags, queue: .main) { [weak self] note in
            let keys = Set(note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? [])
            guard !keys.isDisjoint(with: flagKeys) else { return }
            MainActor.assumeIsolated { self?.store.refreshFromStore() }
        })
        if location.syncsWithICloud, cloudErase.isPending {
            Task { await self.finishPendingCloudErase() }
        }
    }

    /// Settings → Delete account without waiting for iCloud: erases app data (here and, via
    /// CloudKit mirroring, on other devices), synced prefs, device choices and notifications.
    /// Prefer `deleteAccount()`, which also deletes the iCloud copy directly and says how it went.
    public func deleteAccountData() throws {
        try deleteAccountData(at: Date())
    }

    private func deleteAccountData(at date: Date) throws {
        try store.deleteAllData()
        // Every device of the account drops what it still has from before `date`, also when the
        // zone deletion or per-record deletions never reach it. The account starts fresh: seed
        // the built-ins again, none deleted.
        accountFlags.set(date, forKey: AccountFlagKey.accountDeletedAt)
        accountFlags.removeObject(forKey: AccountFlagKey.categoriesSeeded)
        accountFlags.removeObject(forKey: AccountFlagKey.deletedBuiltIns)
        store.reload()
        store.forgetDeviceChoices()
        prefs.eraseAll()
        // Copies of the store kept after a recovery are the user's data too (DS-13).
        try? CalDataContainer.discardMovedAsideStores()
        // `reload` and the prefs reset asked for alerts again; Delete account schedules none.
        store.pauseNotifications()
    }

    // MARK: Recovery

    /// Stores moved aside after a damaged or incompatible open, oldest first (also from
    /// earlier launches), for a "Restore" notice.
    public var movedAsideStores: [URL] { CalDataContainer.movedAsideStores() }

    /// Merges what a moved-aside store holds into the live one (newer edits win, nothing is
    /// deleted), then removes that copy. Throws `StoreRestoreError.unreadable` when this app
    /// version still can't read it: the copy is kept (an update may read it).
    @discardableResult
    public func restoreMovedAsideStore(_ folder: URL) async throws -> BackupImportSummary {
        let backup = try await CalDataContainer.backup(fromMovedAside: folder)
        let summary = try store.importBackup(backup, mode: .merge)
        try? FileManager.default.removeItem(at: folder)
        return summary
    }

    /// The user doesn't want the moved-aside copies.
    public func discardMovedAsideStores() throws {
        try CalDataContainer.discardMovedAsideStores()
    }

    /// Settings → Delete account (App Store guideline 5.1.1(v)). Deletes, in order:
    /// every app-owned record on this iPhone (mirrored as deletions to other devices), this
    /// device's calendar choices, synced and local prefs, pending and delivered notifications,
    /// then Cal's zone in the user's iCloud private database.
    ///
    /// Throws only when the local store can't be emptied (nothing in iCloud is touched then).
    /// When iCloud can't be reached the result is `.pending`, and the next launch with iCloud
    /// available finishes it. Forgetting the Sign in with Apple link is the app's part.
    public func deleteAccount() async throws -> CloudErasure {
        let started = Date()
        try deleteAccountData(at: started)
        notifications.removeAllDelivered()
        return await cloudErase.eraseAfterLocalDeletion(at: started)
    }

    /// Finishes a Delete account that couldn't reach iCloud at the time (runs at launch).
    func finishPendingCloudErase() async {
        await cloudErase.finishPending { [store] since in try store.deleteRecords(modifiedBefore: since) }
    }

    /// True while a Delete account still has to remove the iCloud copy.
    public var cloudErasePending: Bool { cloudErase.isPending }

    /// Call when the app comes to the foreground: refresh EventKit, sync status, notifications.
    public func becameActive() {
        store.clock = .live(prefs: prefs.store.prefs)
        store.refreshExternal()
        sync.checkAccount()
        // Back from iOS Settings with notifications allowed: plan the summary and alerts now.
        store.refreshNotifications(mayAsk: false)
    }

    /// Settings › Notifications turned on: asks iOS (the first time), then plans everything.
    public func requestNotifications() async -> Bool {
        let allowed = await notifications.requestAuthorization()
        store.refreshNotifications(mayAsk: false)
        return allowed
    }
}

/// Namespace marker kept for the smoke test.
public enum CalDataModule {
    public static let name = "CalData"
}
