#if DEBUG
import Foundation
import CoreData
import SwiftData

/// Debug-only: creates the app's record types in the CloudKit **Development** environment, so they
/// can be deployed to Production in the CloudKit console before release. SwiftData only creates the
/// schema lazily, when a signed-in device first syncs, so a fresh container has none.
///
/// Runs `initializeCloudKitSchema` on an `NSPersistentCloudKitContainer` built from the current
/// SwiftData schema (`CalMigrationPlan.current`), with the same container id and private
/// database as the app, on a throwaway store that's removed afterwards. Apple's documented pattern
/// for SwiftData ("Syncing model data across a person's devices"). It uploads sample records and
/// deletes them again; the user's real store is never opened.
///
/// Not compiled into Release: the app's `-initCloudKitSchema` launch argument (App/LaunchOptions)
/// and `tools/cloudkit/init-schema.sh` are the only callers.
public enum CloudKitSchemaInitializer {
    /// The managed object model CloudKit sees: every `@Model` type of the current schema version.
    public static func managedObjectModel() -> NSManagedObjectModel? {
        NSManagedObjectModel.makeManagedObjectModel(for: CalMigrationPlan.current.models)
    }

    /// The store description the app's iCloud store would use (private database of
    /// `containerIdentifier`), at `url`. Loads synchronously so `initialize` can run right after.
    public static func storeDescription(url: URL,
                                        containerIdentifier: String = CalDataContainer.cloudKitContainerIdentifier)
        -> NSPersistentStoreDescription {
        let description = NSPersistentStoreDescription(url: url)
        let options = NSPersistentCloudKitContainerOptions(containerIdentifier: containerIdentifier)
        options.databaseScope = .private
        description.cloudKitContainerOptions = options
        description.shouldAddStoreAsynchronously = false
        // SwiftData's CloudKit stores keep history and post remote changes; match them.
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
        return description
    }

    /// A fresh folder for the throwaway store, under the temporary directory.
    public static func scratchStoreURL(fileManager: FileManager = .default) throws -> URL {
        let folder = fileManager.temporaryDirectory
            .appending(path: "cal-cloudkit-schema-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: CalDataContainer.storeName + ".store")
    }

    /// Model problems CloudKit would refuse, found without iCloud: every attribute optional or
    /// defaulted, no unique constraints, every relationship optional with an inverse. Empty = fine.
    public static func cloudKitProblems(in model: NSManagedObjectModel) -> [String] {
        var problems: [String] = []
        for entity in model.entities {
            let name = entity.name ?? "?"
            if !entity.uniquenessConstraints.isEmpty { problems.append("\(name): unique constraint") }
            for (key, attribute) in entity.attributesByName where !attribute.isOptional && attribute.defaultValue == nil {
                problems.append("\(name).\(key): required without a default")
            }
            for (key, relationship) in entity.relationshipsByName {
                if !relationship.isOptional { problems.append("\(name).\(key): required relationship") }
                if relationship.inverseRelationship == nil { problems.append("\(name).\(key): no inverse") }
                if relationship.deleteRule == .denyDeleteRule { problems.append("\(name).\(key): deny delete rule") }
            }
        }
        return problems.sorted()
    }

    public enum Failure: Error, CustomStringConvertible {
        case noModel
        case loadStore(String)
        public var description: String {
            switch self {
            case .noModel: "could not build the managed object model from CalMigrationPlan.current"
            case .loadStore(let reason): "could not load the throwaway CloudKit store: \(reason)"
            }
        }
    }

    /// Creates the schema in the Development environment. Needs the iCloud entitlement and a
    /// signed-in iCloud account; throws CloudKit's error otherwise. Blocks until done.
    /// - Returns: the entity names it pushed.
    @discardableResult
    public static func initialize(containerIdentifier: String = CalDataContainer.cloudKitContainerIdentifier,
                                  fileManager: FileManager = .default) throws -> [String] {
        guard let model = managedObjectModel() else { throw Failure.noModel }
        let url = try scratchStoreURL(fileManager: fileManager)
        defer { try? fileManager.removeItem(at: url.deletingLastPathComponent()) }
        let container = NSPersistentCloudKitContainer(name: CalDataContainer.storeName, managedObjectModel: model)
        container.persistentStoreDescriptions = [storeDescription(url: url, containerIdentifier: containerIdentifier)]
        var loadError: (any Error)?
        container.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw Failure.loadStore(String(describing: loadError)) }
        defer {
            for store in container.persistentStoreCoordinator.persistentStores {
                try? container.persistentStoreCoordinator.remove(store)
            }
        }
        try container.initializeCloudKitSchema(options: [])
        return model.entities.compactMap(\.name).sorted()
    }
}
#endif
