import Foundation
import SwiftData
import CoreData
import CalCore

/// Where the SwiftData store lives.
public enum CalStoreLocation: Hashable, Sendable {
    /// On disk, mirrored to the user's CloudKit private database.
    case iCloud(containerIdentifier: String)
    /// On disk, this device only (iCloud signed out, or CloudKit failed to load).
    case localOnly
    /// Memory only (tests, previews).
    case inMemory

    /// For logs.
    var logName: String {
        switch self {
        case .iCloud: "iCloud"
        case .localOnly: "localOnly"
        case .inMemory: "inMemory"
        }
    }

    public var syncsWithICloud: Bool {
        if case .iCloud = self { return true }
        return false
    }
}

/// Builds the app's `ModelContainer`.
public enum CalDataContainer {
    /// Must match the app's iCloud entitlement.
    public static let cloudKitContainerIdentifier = "iCloud.com.laflabs.cal"
    /// Same file for iCloud and local-only, so turning iCloud on later uploads what's there.
    public static let storeName = "Cal"

    public static var schema: Schema { Schema(versionedSchema: CalSchemaV3.self) }

    /// - Parameter url: a store file to use instead of the default one in Application Support
    ///   (tests). Ignored for `.inMemory`.
    public static func make(_ location: CalStoreLocation, url: URL? = nil) throws -> ModelContainer {
        let configuration: ModelConfiguration
        switch location {
        case .localOnly where url != nil:
            configuration = ModelConfiguration(storeName, schema: schema, url: url!, allowsSave: true, cloudKitDatabase: .none)
        case .iCloud(let id) where url != nil:
            configuration = ModelConfiguration(storeName, schema: schema, url: url!, allowsSave: true, cloudKitDatabase: .private(id))
        case .iCloud(let id):
            configuration = ModelConfiguration(
                storeName, schema: schema, isStoredInMemoryOnly: false,
                allowsSave: true, groupContainer: .none, cloudKitDatabase: .private(id)
            )
        case .localOnly:
            configuration = ModelConfiguration(
                storeName, schema: schema, isStoredInMemoryOnly: false,
                allowsSave: true, groupContainer: .none, cloudKitDatabase: .none
            )
        case .inMemory:
            configuration = ModelConfiguration(
                storeName + "-memory-" + UUID().uuidString, schema: schema, isStoredInMemoryOnly: true,
                allowsSave: true, groupContainer: .none, cloudKitDatabase: .none
            )
        }
        return try ModelContainer(for: schema, migrationPlan: CalMigrationPlan.self, configurations: [configuration])
    }

    /// iCloud when the device has an iCloud account, else local-only; falls back to local-only
    /// if CloudKit can't load (missing entitlement, …) and to memory if even that fails.
    /// Never throws, so the app always starts. See `open` for recovery of a damaged store.
    /// - Parameter hasICloudAccount: whether an iCloud account is signed in, if the caller already
    ///   knows (the ubiquity token is slow to read at launch); nil = read it here.
    public static func makeBest(
        containerIdentifier: String = cloudKitContainerIdentifier,
        hasICloudAccount: Bool? = nil
    ) -> (container: ModelContainer, location: CalStoreLocation) {
        let opened = open(containerIdentifier: containerIdentifier, hasICloudAccount: hasICloudAccount)
        return (opened.container, opened.location)
    }

    /// The result of `open`.
    public struct Opened: Sendable {
        public var container: ModelContainer
        public var location: CalStoreLocation
        /// Where a store that couldn't be opened was moved (nil = none). See `recovery`.
        public var recoveredStore: URL?
        /// What happened to the store on disk, for a notice (nil-free: `.none` when it opened).
        public var recovery: StoreRecovery = .none
    }

    /// Opens the store as `makeBest` does. Never throws, and never loses the file on disk:
    /// - It opens: `.none`.
    /// - It can't be opened *right now* (protected data not available before the first unlock,
    ///   a full disk, any error a later launch or an app update may not have): the file stays
    ///   where it is and the app runs on an empty in-memory store, `.unavailable` (DS-4).
    /// - It is damaged (not a readable SQLite store), or was written by a newer app version and
    ///   iCloud can rebuild it: it's moved to "Cal Recovered/<date>/" next to it, kept until the
    ///   user restores or discards it (`restoreMovedAsideStore`, `discardMovedAsideStores`) or
    ///   deletes the account, and a fresh store is made, which CloudKit fills again with iCloud;
    ///   `.movedAside`. A newer store of a local-only user stays put (`.unavailable(.newerVersion)`):
    ///   updating the app opens it.
    /// - Parameters:
    ///   - directory: where the store lives (tests); nil = Application Support.
    ///   - readHeader: reads the first bytes of a file (tests can make it fail as a locked file).
    public static func open(
        containerIdentifier: String = cloudKitContainerIdentifier,
        hasICloudAccount: Bool? = nil,
        directory: URL? = nil,
        fileManager: FileManager = .default,
        readHeader: @Sendable (URL) throws -> Data = StoreDiagnosis.readHeader
    ) -> Opened {
        let signpost = CalLog.syncSignposts.beginInterval("storeOpen")
        let started = ContinuousClock.now
        defer { CalLog.syncSignposts.endInterval("storeOpen", signpost) }
        let url = directory.map { $0.appending(path: storeName + ".store") }
        let wantsICloud = hasICloudAccount ?? (fileManager.ubiquityIdentityToken != nil)
        var errors: [any Error] = []
        func attempt() -> Opened? {
            if wantsICloud {
                do { return Opened(container: try make(.iCloud(containerIdentifier: containerIdentifier), url: url),
                                   location: .iCloud(containerIdentifier: containerIdentifier)) }
                catch { errors.append(error) }
            }
            do { return Opened(container: try make(.localOnly, url: url), location: .localOnly) }
            catch { errors.append(error) }
            return nil
        }
        if let opened = attempt() {
            CalLog.sync.info("store open: \(opened.location.logName, privacy: .public) in \(CalLog.ms(since: started), privacy: .public) ms")
            return opened
        }
        // Both failed with the same file (local-only needs no entitlement): find out why.
        let file = url ?? defaultStoreURL
        let problem = StoreDiagnosis.diagnose(file, errors: errors, fileManager: fileManager, readHeader: readHeader)
        CalLog.sync.error("store open failed: \(problem.logName, privacy: .public)")
        let movable = problem == .damaged || (problem == .newerVersion && wantsICloud)
        if movable {
            errors = []
            if let moved = try? moveAside(file, fileManager: fileManager), var opened = attempt() {
                opened.recoveredStore = moved
                opened.recovery = .movedAside(problem: problem, movedTo: moved, rebuildsFromICloud: opened.location.syncsWithICloud)
                CalLog.sync.error("store open: store moved aside (\(problem.logName, privacy: .public)), rebuilt as \(opened.location.logName, privacy: .public) in \(CalLog.ms(since: started), privacy: .public) ms")
                return opened
            }
        }
        CalLog.sync.fault("store open: running in memory, store left in place (\(problem.logName, privacy: .public))")
        // A working app beats a crash on launch; nothing durable is written meanwhile (see `CalDataStack`).
        var opened = Opened(container: try! make(.inMemory), location: .inMemory)
        opened.recovery = .unavailable(problem)
        return opened
    }

    /// Where SwiftData keeps the store by default.
    static var defaultStoreURL: URL {
        ModelConfiguration(storeName, schema: schema, isStoredInMemoryOnly: false, allowsSave: true,
                           groupContainer: .none, cloudKitDatabase: .none).url
    }

    /// The folder moved-aside stores go to, next to the store.
    static func recoveredRoot(for store: URL) -> URL {
        store.deletingLastPathComponent().appending(path: "\(store.deletingPathExtension().lastPathComponent) Recovered", directoryHint: .isDirectory)
    }

    /// Moves the store file and its companions (`-wal`, `-shm`, the CloudKit support folder) to
    /// "Cal Recovered/<timestamp>/" in the same directory. Every such folder is kept (they're
    /// removed by `discardMovedAsideStores` and Delete account, never by age). Returns the new
    /// folder; nil if there was nothing to move.
    @discardableResult
    static func moveAside(_ store: URL, fileManager: FileManager = .default, now: Date = Date()) throws -> URL? {
        let dir = store.deletingLastPathComponent()
        let base = store.lastPathComponent // "Cal.store"
        let stem = store.deletingPathExtension().lastPathComponent // "Cal"
        let names = (try? fileManager.contentsOfDirectory(atPath: dir.path)) ?? []
        let companions = names.filter { $0.hasPrefix(base) || $0 == ".\(stem)_SUPPORT" || $0.hasPrefix("\(stem)_ckAssets") }
        guard !companions.isEmpty else { return nil }
        let root = recoveredRoot(for: store)
        let stamp = ISO8601DateFormatter().string(from: now).replacingOccurrences(of: ":", with: "-")
        var target = root.appending(path: stamp, directoryHint: .isDirectory)
        var n = 1
        while fileManager.fileExists(atPath: target.path) { n += 1; target = root.appending(path: "\(stamp)-\(n)", directoryHint: .isDirectory) }
        try fileManager.createDirectory(at: target, withIntermediateDirectories: true)
        for name in companions {
            try fileManager.moveItem(at: dir.appending(path: name), to: target.appending(path: name))
        }
        return target
    }

    /// Stores moved aside so far (oldest first), each a folder holding "Cal.store" and its companions.
    /// - Parameter directory: where the store lives (tests); nil = Application Support.
    public static func movedAsideStores(directory: URL? = nil, fileManager: FileManager = .default) -> [URL] {
        let root = recoveredRoot(for: directory.map { $0.appending(path: storeName + ".store") } ?? defaultStoreURL)
        let names = ((try? fileManager.contentsOfDirectory(atPath: root.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
        return names.map { root.appending(path: $0, directoryHint: .isDirectory) }
    }

    /// Removes every moved-aside store (the user discarded them, or Delete account, DS-13).
    public static func discardMovedAsideStores(directory: URL? = nil, fileManager: FileManager = .default) throws {
        let root = recoveredRoot(for: directory.map { $0.appending(path: storeName + ".store") } ?? defaultStoreURL)
        guard fileManager.fileExists(atPath: root.path) else { return }
        try fileManager.removeItem(at: root)
    }

    /// Reads what a moved-aside store holds, as a backup, without changing it (it's copied first).
    /// Throws `StoreRestoreError.unreadable` when this app version still can't open it (damaged,
    /// or newer: try again after an update).
    public static func backup(fromMovedAside folder: URL, fileManager: FileManager = .default) async throws -> CalBackup {
        let source = folder.appending(path: storeName + ".store")
        guard fileManager.fileExists(atPath: source.path) else { throw StoreRestoreError.notFound }
        let scratch = fileManager.temporaryDirectory.appending(path: "cal-restore-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: scratch) }
        for name in try fileManager.contentsOfDirectory(atPath: folder.path) where name.hasPrefix(storeName + ".store") {
            try fileManager.copyItem(at: folder.appending(path: name), to: scratch.appending(path: name))
        }
        let container: ModelContainer
        do { container = try make(.localOnly, url: scratch.appending(path: storeName + ".store")) }
        catch { throw StoreRestoreError.unreadable(String(describing: error)) }
        return try await MainActor.run {
            let reader = LiveStore(container: container, clock: .live(), defaults: UserDefaults(suiteName: "cal-restore-\(UUID().uuidString)") ?? .standard)
            return try reader.makeBackup()
        }
    }

    /// Fresh in-memory container for tests and previews.
    public static func inMemory() -> ModelContainer {
        try! make(.inMemory)
    }
}

// MARK: - Recovery

/// What happened to the store on disk at launch (`CalDataContainer.open`). The app can tell
/// the user; nothing here is shown by CalData itself.
public enum StoreRecovery: Hashable, Sendable {
    /// It opened.
    case none
    /// It was damaged (or newer than this app, with iCloud to rebuild it): it was moved to
    /// `movedTo` and kept, and a fresh store made. With `rebuildsFromICloud`, CloudKit is
    /// importing everything again; edits not uploaded yet are only in the moved-aside copy
    /// (`CalDataStack.restoreMovedAsideStore`).
    case movedAside(problem: StoreOpenProblem, movedTo: URL, rebuildsFromICloud: Bool)
    /// It couldn't be opened and was left where it is. The app runs on an empty in-memory store
    /// that writes nothing durable (no reminders are removed, no snapshot is replaced); a later
    /// launch (after the first unlock, with free space, or after an update) opens it.
    case unavailable(StoreOpenProblem)

    /// The user should be told something.
    public var needsNotice: Bool { self != .none }
}

/// Why the store on disk couldn't be opened.
public enum StoreOpenProblem: Hashable, Sendable {
    /// Protected data isn't available (launched in the background before the first unlock).
    case locked
    /// No room to open or migrate it.
    case diskFull
    /// Not a readable SQLite store.
    case damaged
    /// Written by a newer version of the app.
    case newerVersion
    /// Anything else: kept as is (an app update may open it).
    case other(String)

    var logName: String {
        switch self {
        case .locked: "locked"
        case .diskFull: "diskFull"
        case .damaged: "damaged"
        case .newerVersion: "newerVersion"
        case .other(let code): "other " + code
        }
    }
}

public enum StoreRestoreError: Error, Hashable, Sendable {
    case notFound
    /// This app version can't open it.
    case unreadable(String)
}

/// Classifies a store that failed to open. Only a file that is provably not a SQLite store, or
/// one whose model matches none of `CalMigrationPlan.schemas`, counts as damaged or newer:
/// everything else might open later, so it's left alone.
public enum StoreDiagnosis {
    static let sqliteHeader = Data("SQLite format 3\u{0}".utf8)

    /// The first 16 bytes of `url`.
    @Sendable public static func readHeader(_ url: URL) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try handle.read(upToCount: 16) ?? Data()
    }

    static func diagnose(_ file: URL, errors: [any Error], fileManager: FileManager,
                         readHeader: (URL) throws -> Data) -> StoreOpenProblem {
        let codes = errors.flatMap(errorCodes)
        let sqliteCodes = Set(codes.filter { $0.domain == "NSSQLiteErrorDomain" }.map(\.code))
        let fileCodes = Set(codes.filter { $0.domain == NSCocoaErrorDomain }.map(\.code))
        let posixCodes = Set(codes.filter { $0.domain == NSPOSIXErrorDomain }.map(\.code))
        func summary() -> String { codes.prefix(3).map { "\($0.domain)#\($0.code)" }.joined(separator: ",") }

        guard fileManager.fileExists(atPath: file.path) else {
            // Nothing on disk to be damaged: the directory itself is the problem.
            if posixCodes.contains(Int(EPERM)) || posixCodes.contains(Int(EACCES)) || fileCodes.contains(NSFileReadNoPermissionError) { return .locked }
            return .other(summary())
        }
        let header: Data
        do {
            header = try readHeader(file)
        } catch {
            let c = errorCodes(error)
            if c.contains(where: { ($0.domain == NSPOSIXErrorDomain && ($0.code == Int(EPERM) || $0.code == Int(EACCES)))
                || ($0.domain == NSCocoaErrorDomain && ($0.code == NSFileReadNoPermissionError || $0.code == NSFileReadUnknownError)) }) {
                return .locked
            }
            return .other(summary())
        }
        if sqliteCodes.contains(13) || fileCodes.contains(NSFileWriteOutOfSpaceError) || posixCodes.contains(Int(ENOSPC)) { return .diskFull }
        if sqliteCodes.contains(23) || posixCodes.contains(Int(EPERM)) || posixCodes.contains(Int(EACCES)) { return .locked }
        // An empty file is a valid (empty) SQLite database.
        if !header.isEmpty && header != sqliteHeader { return .damaged }
        if header.isEmpty { return .other(summary()) }
        guard let metadata = try? NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: file) else {
            return sqliteCodes.contains(11) || sqliteCodes.contains(26) ? .damaged : .other(summary())
        }
        let known = CalMigrationPlan.schemas.contains { schema in
            NSManagedObjectModel.makeManagedObjectModel(for: schema.models)?
                .isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata) ?? false
        }
        if !known { return .newerVersion }
        if sqliteCodes.contains(11) || sqliteCodes.contains(26) { return .damaged }
        return .other(summary())
    }

    /// Every (domain, code) in an error and the errors under it.
    static func errorCodes(_ error: any Error) -> [(domain: String, code: Int)] {
        var out: [(String, Int)] = []
        var seen = 0
        func walk(_ e: NSError) {
            seen += 1
            guard seen < 32 else { return }
            out.append((e.domain, e.code))
            if let sqlite = e.userInfo["NSSQLiteErrorDomain"] as? Int { out.append(("NSSQLiteErrorDomain", sqlite)) }
            if let under = e.userInfo[NSUnderlyingErrorKey] as? NSError { walk(under) }
            for d in e.userInfo[NSDetailedErrorsKey] as? [NSError] ?? [] { walk(d) }
            if #available(iOS 14.5, macOS 11.3, *) { for u in e.underlyingErrors { walk(u as NSError) } }
        }
        walk(error as NSError)
        return out.map { (domain: $0.0, code: $0.1) }
    }
}
