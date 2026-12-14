import Foundation
import CalCore

/// Account-wide flags in iCloud key-value storage. They reach every device signed in to the
/// account even when CloudKit records don't (a zone that was deleted, a device that was offline).
public enum AccountFlagKey {
    /// The built-in categories were seeded on some device of this account (seed once).
    public static let categoriesSeeded = "cal.categories.seeded"
    /// Ids of built-in categories the user deleted ([String]); never seeded again.
    public static let deletedBuiltIns = "cal.categories.deletedBuiltIns"
    /// When Delete account ran (Date). Every device drops records last changed before it.
    public static let accountDeletedAt = "cal.account.deletedAt"
}

/// What a store read needs besides the database. Sendable, so background reads take a copy.
public struct ReadOptions: Sendable {
    /// Date-only values become local midnights of this calendar's zone.
    public var calendar: Calendar
    var seedCategories = true
    var skippedBuiltIns: Set<String> = []
    var purgeBefore: Date?

    public init(calendar: Calendar) { self.calendar = calendar }

    init(calendar: Calendar, seedCategories: Bool, skippedBuiltIns: Set<String>, purgeBefore: Date?) {
        self.calendar = calendar
        self.seedCategories = seedCategories
        self.skippedBuiltIns = skippedBuiltIns
        self.purgeBefore = purgeBefore
    }

    /// The options at launch, read straight from the key-value store (thread-safe) so the first
    /// read can run before the main actor is free.
    nonisolated static func atLaunch(syncsWithICloud: Bool, kvs: NSUbiquitousKeyValueStore = .default) -> ReadOptions {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return ReadOptions(
            calendar: calendar,
            seedCategories: !(syncsWithICloud && kvs.bool(forKey: AccountFlagKey.categoriesSeeded)),
            skippedBuiltIns: Set(kvs.array(forKey: AccountFlagKey.deletedBuiltIns) as? [String] ?? []),
            purgeBefore: kvs.object(forKey: AccountFlagKey.accountDeletedAt) as? Date
        )
    }
}
