import Foundation
import CloudKit

/// Removes Cal's records from the user's CloudKit private database (Delete account).
@MainActor
public protocol CloudDataEraser: AnyObject {
    /// Deletes everything Cal stored in iCloud. Succeeds when there was nothing to delete.
    func eraseAll() async throws
}

/// Deletes Core Data's mirroring zone, which holds every record SwiftData synced for Cal.
///
/// Only create it where the CloudKit entitlement exists (`CKContainer` traps otherwise):
/// `CalDataStack` does so only after the store has opened with CloudKit on this device.
@MainActor
public final class CloudKitZoneEraser: CloudDataEraser {
    /// The zone `NSPersistentCloudKitContainer` (and so SwiftData) mirrors into.
    public static let zoneName = "com.apple.coredata.cloudkit.zone"
    public let containerIdentifier: String

    public init(containerIdentifier: String) {
        self.containerIdentifier = containerIdentifier
    }

    public func eraseAll() async throws {
        let database = CKContainer(identifier: containerIdentifier).privateCloudDatabase
        let zone = CKRecordZone.ID(zoneName: Self.zoneName, ownerName: CKCurrentUserDefaultName)
        do {
            _ = try await database.deleteRecordZone(withID: zone)
        } catch let error as CKError where error.code == .zoneNotFound || error.code == .unknownItem || error.code == .userDeletedZone {
            // Already gone.
        }
    }
}

/// What happened to the copy in iCloud when the account was deleted.
public enum CloudErasure: Hashable, Sendable {
    /// Removed from iCloud now.
    case erased
    /// This iPhone never synced Cal with iCloud, so there was nothing there to remove.
    case notNeeded
    /// iCloud couldn't be reached (offline, signed out, storage problem). Cal removes the copy
    /// the next time it opens with iCloud available; until then other devices may still show it.
    case pending
}

/// Device flags for iCloud erasure. UserDefaults, this device only.
enum CloudEraseFlags {
    /// Set once the store has opened with CloudKit on this device.
    static let cloudUsed = "cal.cloudKitUsed"
    /// Date of a Delete account whose iCloud part is still to do.
    static let pendingSince = "cal.pendingCloudEraseSince"
}

/// The iCloud half of Delete account, apart from the stack so tests can drive it.
@MainActor
public final class CloudErase {
    let defaults: UserDefaults
    let eraser: CloudDataEraser?
    let isReachable: @MainActor () -> Bool

    /// - Parameters:
    ///   - eraser: nil when CloudKit was never used on this device.
    ///   - isReachable: iCloud signed in and the store syncing right now.
    public init(defaults: UserDefaults, eraser: CloudDataEraser?, isReachable: @escaping @MainActor () -> Bool) {
        self.defaults = defaults
        self.eraser = eraser
        self.isReachable = isReachable
    }

    public var everUsedCloud: Bool { defaults.bool(forKey: CloudEraseFlags.cloudUsed) }
    public var isPending: Bool { defaults.object(forKey: CloudEraseFlags.pendingSince) != nil }

    /// Call after the local records are gone. `date`: when the deletion started.
    public func eraseAfterLocalDeletion(at date: Date) async -> CloudErasure {
        guard everUsedCloud else { return .notNeeded }
        guard let eraser, isReachable() else {
            markPending(date)
            return .pending
        }
        do {
            try await eraser.eraseAll()
            defaults.removeObject(forKey: CloudEraseFlags.pendingSince)
            return .erased
        } catch {
            markPending(date)
            return .pending
        }
    }

    /// Finishes an earlier deletion that couldn't reach iCloud: erases the zone, then
    /// `dropImported(since)` removes whatever synced down from it before it was erased.
    /// Returns true when nothing is pending any more.
    @discardableResult
    public func finishPending(dropImported: @MainActor (Date) throws -> Void) async -> Bool {
        guard let since = defaults.object(forKey: CloudEraseFlags.pendingSince) as? Date else { return true }
        guard let eraser, isReachable() else { return false }
        do {
            try await eraser.eraseAll()
            try dropImported(since)
            defaults.removeObject(forKey: CloudEraseFlags.pendingSince)
            return true
        } catch {
            return false
        }
    }

    private func markPending(_ date: Date) {
        // Keep the earliest date: everything changed before it belongs to the deleted account.
        if !isPending { defaults.set(date, forKey: CloudEraseFlags.pendingSince) }
    }
}
