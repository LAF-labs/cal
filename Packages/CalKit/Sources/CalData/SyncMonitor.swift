import Foundation
import Observation
import CoreData
import CloudKit
import CalCore

/// iCloud sync state for Settings' "iCloud sync" row.
public enum SyncState: Hashable, Sendable {
    /// Store is local-only (no iCloud account, iCloud Drive off, or restricted).
    case iCloudOff
    /// Checking the account at launch.
    case checking
    /// An import or export is running.
    case syncing
    /// Last sync finished (nil date = nothing has run yet this launch).
    case upToDate(Date?)
    /// The last sync failed; CloudKit retries on its own (see `SyncProblem`).
    case failed(SyncProblem)
    /// The account became available after launch; the app picks iCloud up on next launch.
    case restartNeeded

    /// Row value: "Up to date", "Syncing…", "iCloud is off".
    public func label(locale: Locale = .current) -> String {
        let l = Localizer(locale: locale, bundle: .module, table: "Data")
        switch self {
        case .iCloudOff: return l("iCloud is off")
        case .checking, .syncing: return l("Syncing…")
        case .upToDate: return l("Up to date")
        case .failed(.networkUnavailable): return l("Waiting for network")
        case .failed(.quotaExceeded): return l("iCloud storage full")
        case .failed(.accountTemporarilyUnavailable): return l("Sign in to iCloud")
        case .failed: return l("Sync paused")
        case .restartNeeded: return l("Reopen the app to turn on")
        }
    }

    public var isOn: Bool {
        switch self {
        case .iCloudOff, .restartNeeded: false
        default: true
        }
    }
}

/// Why the last CloudKit sync failed. CloudKit retries every kind on its own; these only decide
/// what Settings says and whether the user can do something about it.
public enum SyncProblem: Hashable, Sendable {
    /// The user's iCloud storage is full; changes stay on this iPhone until there's room.
    case quotaExceeded
    /// Offline or CloudKit is busy; it resumes when the connection is back.
    case networkUnavailable
    /// The iCloud account needs attention (e.g. sign in again in Settings).
    case accountTemporarilyUnavailable
    /// Anything else (the error's description, for logs).
    case other(String)

    /// Maps an error from a mirroring event (a `CKError`, possibly wrapped or partial).
    public init(_ error: (any Error)?) {
        self = Self.classify(error, depth: 0) ?? .other(error.map { String(describing: $0) } ?? "")
    }

    private static func classify(_ error: (any Error)?, depth: Int) -> SyncProblem? {
        guard let error, depth < 4 else { return nil }
        let ns = error as NSError
        if ns.domain == CKErrorDomain, let code = CKError.Code(rawValue: ns.code) {
            switch code {
            case .quotaExceeded: return .quotaExceeded
            case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy:
                return .networkUnavailable
            case .accountTemporarilyUnavailable, .notAuthenticated: return .accountTemporarilyUnavailable
            case .partialFailure:
                let parts = (ns.userInfo[CKPartialErrorsByItemIDKey] as? [AnyHashable: any Error])?.values ?? [:].values
                let inner = parts.compactMap { classify($0, depth: depth + 1) }
                for problem in [SyncProblem.quotaExceeded, .accountTemporarilyUnavailable, .networkUnavailable] where inner.contains(problem) {
                    return problem
                }
                return inner.first
            default: break
            }
        }
        if ns.domain == NSURLErrorDomain { return .networkUnavailable }
        return classify(ns.userInfo[NSUnderlyingErrorKey] as? any Error, depth: depth + 1)
    }
}

/// Why iCloud sync is off, when it can be told apart.
public enum ICloudOffReason: Hashable, Sendable {
    /// No iCloud account on this iPhone, or iCloud is off for Cal.
    case noAccount
    /// Screen Time, a device-management profile or parental controls block iCloud.
    case restricted
    /// Cal couldn't open its storage on disk and is running from memory this launch.
    case storageUnavailable
}

/// Follows CloudKit mirroring events and the iCloud account.
///
/// Uses the ubiquity identity token rather than `CKContainer` for the account check:
/// `CKContainer` traps in a process without the CloudKit entitlement (tests, unsigned builds).
@MainActor
@Observable
public final class SyncMonitor {
    public private(set) var state: SyncState
    /// Set while `state` is `.iCloudOff` (nil otherwise).
    public private(set) var offReason: ICloudOffReason?
    public let location: CalStoreLocation

    @ObservationIgnored private var running: Set<UUID> = []
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private let accountAvailable: @MainActor () -> Bool
    @ObservationIgnored private let accountStatus: (@MainActor () async -> CloudAccountStatus)?
    @ObservationIgnored private var statusTask: Task<Void, Never>?

    /// CloudKit's account status, without importing CloudKit into callers.
    public enum CloudAccountStatus: Sendable { case available, noAccount, restricted, temporarilyUnavailable, unknown }

    /// - Parameters:
    ///   - accountAvailable: whether an iCloud account is signed in (cheap; ubiquity token).
    ///   - accountStatus: CloudKit's account status, to tell "restricted" and "needs sign-in" apart.
    ///     Only pass it where the CloudKit entitlement exists (`CKContainer` traps otherwise);
    ///     `CalDataStack` passes `liveAccountStatus` when the store opened with CloudKit.
    public init(
        location: CalStoreLocation,
        accountAvailable: @escaping @MainActor () -> Bool = { FileManager.default.ubiquityIdentityToken != nil },
        accountStatus: (@MainActor () async -> CloudAccountStatus)? = nil,
        initiallyAvailable: Bool? = nil
    ) {
        self.location = location
        self.accountAvailable = accountAvailable
        self.accountStatus = accountStatus
        self.state = location.syncsWithICloud ? .checking : .iCloudOff
        self.offReason = location == .inMemory ? .storageUnavailable : (location.syncsWithICloud ? nil : .noAccount)
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main) { [weak self] note in
            guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey] as? NSPersistentCloudKitContainer.Event else { return }
            let signedOut = (event.error as? CKError)?.code == .notAuthenticated && FileManager.default.ubiquityIdentityToken == nil
            let info = EventInfo(id: event.identifier, finished: event.endDate, succeeded: event.succeeded, problem: event.error.map { SyncProblem($0) }, signedOut: signedOut)
            Self.log(event)
            MainActor.assumeIsolated { self?.handle(info) }
        })
        observers.append(center.addObserver(forName: .NSUbiquityIdentityDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkAccount() }
        })
        // At launch the caller has usually just read the ubiquity token; don't read it again.
        update(available: initiallyAvailable ?? accountAvailable())
    }

    isolated deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        statusTask?.cancel()
    }

    /// `CKContainer.accountStatus()` for the app's container. Only call where the entitlement exists.
    public static func liveAccountStatus(containerIdentifier: String) -> @MainActor () async -> CloudAccountStatus {
        {
            let status = try? await CKContainer(identifier: containerIdentifier).accountStatus()
            return switch status {
            case .available?: .available
            case .noAccount?: .noAccount
            case .restricted?: .restricted
            case .temporarilyUnavailable?: .temporarilyUnavailable
            default: .unknown
            }
        }
    }

    /// One CloudKit mirroring event, in the `sync` log (kind, outcome, duration, error code).
    nonisolated static func log(_ event: NSPersistentCloudKitContainer.Event) {
        let kind = switch event.type {
        case .setup: "setup"
        case .import: "import"
        case .export: "export"
        @unknown default: "other"
        }
        guard let end = event.endDate else {
            CalLog.sync.info("cloudkit \(kind, privacy: .public) started")
            return
        }
        let ms = Int(end.timeIntervalSince(event.startDate) * 1_000)
        if let error = event.error {
            CalLog.sync.error("cloudkit \(kind, privacy: .public) failed after \(ms, privacy: .public) ms: \(CalLog.code(error), privacy: .public)")
        } else {
            CalLog.sync.info("cloudkit \(kind, privacy: .public) \(event.succeeded ? "ok" : "not ok", privacy: .public) in \(ms, privacy: .public) ms")
        }
    }

    struct EventInfo: Sendable {
        var id: UUID
        var finished: Date?
        var succeeded: Bool
        var problem: SyncProblem?
        var signedOut = false
    }

    func handle(_ e: EventInfo) {
        guard location.syncsWithICloud else { return }
        if e.finished == nil {
            running.insert(e.id)
            state = .syncing
            return
        }
        running.remove(e.id)
        if e.signedOut {
            setOff(.noAccount)
        } else if !e.succeeded {
            state = .failed(e.problem ?? .other(""))
        } else if running.isEmpty {
            state = .upToDate(e.finished)
        }
    }

    /// Re-checks the account (launch, account change, app foreground).
    public func checkAccount() {
        update(available: accountAvailable())
    }

    private func update(available: Bool) {
        switch location {
        case .iCloud:
            if !available {
                setOff(.noAccount)
            } else {
                switch state {
                case .checking, .iCloudOff, .failed(.accountTemporarilyUnavailable): setOn(.upToDate(nil))
                default: break
                }
            }
            refineWithAccountStatus()
        case .localOnly:
            // The store was opened without CloudKit; it can only switch on at the next launch.
            if available { setOn(.restartNeeded) } else { setOff(.noAccount) }
        case .inMemory:
            setOff(.storageUnavailable)
        }
    }

    private func setOff(_ reason: ICloudOffReason) {
        state = .iCloudOff
        offReason = reason
    }

    private func setOn(_ new: SyncState) {
        state = new
        offReason = nil
    }

    /// Asks CloudKit for the account status (when allowed) to spot "restricted" and "sign in again".
    private func refineWithAccountStatus() {
        guard let accountStatus else { return }
        statusTask?.cancel()
        statusTask = Task { [weak self] in
            let status = await accountStatus()
            guard !Task.isCancelled else { return }
            self?.apply(status)
        }
    }

    func apply(_ status: CloudAccountStatus) {
        switch status {
        case .restricted: setOff(.restricted)
        case .noAccount: setOff(.noAccount)
        case .temporarilyUnavailable: setOn(.failed(.accountTemporarilyUnavailable))
        case .available:
            if case .iCloudOff = state { setOn(.upToDate(nil)) }
            if case .failed(.accountTemporarilyUnavailable) = state { setOn(.upToDate(nil)) }
        case .unknown: break
        }
    }
}
