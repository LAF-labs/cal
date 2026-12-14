#if DEBUG
import Foundation
import CoreData
import SwiftData
import Testing
@testable import CalData

/// `CloudKitSchemaInitializer` (Debug only): everything that can be checked without iCloud. The
/// upload itself (`initialize`) needs a signed-in account: `tools/cloudkit/init-schema.sh`.
@Suite struct CloudKitSchemaTests {
    @Test func modelHasEveryCurrentModelType() throws {
        let model = try #require(CloudKitSchemaInitializer.managedObjectModel())
        let names = Set(model.entities.compactMap(\.name))
        #expect(names.count == CalMigrationPlan.current.models.count)
        for type in CalMigrationPlan.current.models {
            #expect(names.contains(String(describing: type)), "\(type) missing from the CloudKit model")
        }
    }

    @Test func modelIsCloudKitCompatible() throws {
        let model = try #require(CloudKitSchemaInitializer.managedObjectModel())
        #expect(CloudKitSchemaInitializer.cloudKitProblems(in: model) == [])
    }

    /// The schema pushed to CloudKit is the one the app's store is made with.
    @Test func modelMatchesTheAppStore() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "CalCKSchema-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "Cal.store")
        do { _ = try CalDataContainer.make(.localOnly, url: url) }
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: url)
        let model = try #require(CloudKitSchemaInitializer.managedObjectModel())
        #expect(model.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
    }

    @Test func storeDescriptionMatchesTheAppContainer() throws {
        let url = URL(fileURLWithPath: "/tmp/x/Cal.store")
        let description = CloudKitSchemaInitializer.storeDescription(url: url)
        let options = try #require(description.cloudKitContainerOptions)
        #expect(options.containerIdentifier == CalDataContainer.cloudKitContainerIdentifier)
        #expect(options.containerIdentifier == "iCloud.com.laflabs.cal")
        #expect(options.databaseScope == .private)
        #expect(description.url == url)
        #expect(!description.shouldAddStoreAsynchronously)
        #expect(description.options[NSPersistentHistoryTrackingKey] as? NSNumber == true)
        #expect(description.options[NSPersistentStoreRemoteChangeNotificationPostOptionKey] as? NSNumber == true)
    }

    @Test func scratchStoreIsFreshAndTemporary() throws {
        let a = try CloudKitSchemaInitializer.scratchStoreURL()
        let b = try CloudKitSchemaInitializer.scratchStoreURL()
        defer {
            try? FileManager.default.removeItem(at: a.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: b.deletingLastPathComponent())
        }
        #expect(a != b)
        #expect(a.lastPathComponent == "Cal.store")
        #expect(a.path.hasPrefix(FileManager.default.temporaryDirectory.path))
        #expect(FileManager.default.fileExists(atPath: a.deletingLastPathComponent().path))
        #expect(!FileManager.default.fileExists(atPath: a.path))
    }

    @Test func problemsAreFound() {
        let entity = NSEntityDescription()
        entity.name = "Bad"
        let required = NSAttributeDescription()
        required.name = "title"
        required.attributeType = .stringAttributeType
        required.isOptional = false
        let unique = NSAttributeDescription()
        unique.name = "key"
        unique.attributeType = .stringAttributeType
        entity.properties = [required, unique]
        entity.uniquenessConstraints = [["key"]]
        let model = NSManagedObjectModel()
        model.entities = [entity]
        #expect(CloudKitSchemaInitializer.cloudKitProblems(in: model) == ["Bad.title: required without a default", "Bad: unique constraint"])
    }
}
#endif
