#if DEBUG
import Foundation
import os
import CalData

/// `-initCloudKitSchema` (Debug only): creates the app's record types in the CloudKit Development
/// environment, logs the outcome and exits. Run it with `tools/cloudkit/init-schema.sh` on a
/// simulator signed in to iCloud, then deploy the schema to Production in the CloudKit console.
/// Not compiled into Release at all, nor is the launch argument (`LaunchOptions`).
enum CloudKitSchemaRun {
    /// The line the script waits for: "CLOUDKIT_SCHEMA OK …" or "CLOUDKIT_SCHEMA FAILED …".
    static let marker = "CLOUDKIT_SCHEMA"

    static func runAndExit() -> Never {
        let log = Logger(subsystem: "com.laflabs.cal", category: "cloudkit-schema")
        let line: String
        let code: Int32
        if let problems = CloudKitSchemaInitializer.managedObjectModel().map(CloudKitSchemaInitializer.cloudKitProblems),
           !problems.isEmpty {
            line = "\(marker) FAILED model not CloudKit-compatible: \(problems.joined(separator: "; "))"
            code = 2
        } else {
            do {
                let entities = try CloudKitSchemaInitializer.initialize()
                line = "\(marker) OK container=\(CalDataContainer.cloudKitContainerIdentifier) entities=\(entities.joined(separator: ","))"
                code = 0
            } catch {
                line = "\(marker) FAILED \(String(describing: error))"
                code = 1
            }
        }
        if code == 0 { log.notice("\(line, privacy: .public)") } else { log.error("\(line, privacy: .public)") }
        print(line)
        fflush(stdout)
        exit(code)
    }
}
#endif
