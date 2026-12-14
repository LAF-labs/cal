import Foundation
import os

/// Cal's unified-log categories and signpost intervals (subsystem `com.laflabs.cal`), read by the
/// app's diagnostics export. Privacy: only counts, durations, states and error codes are public;
/// never titles, names, notes or identifiers.
enum CalLog {
    static let subsystem = "com.laflabs.cal"

    /// Store open, CloudKit import/export, background reloads. Intervals "storeOpen", "reload".
    static let sync = Logger(subsystem: subsystem, category: "sync")
    static let syncSignposts = OSSignposter(subsystem: subsystem, category: "sync")

    /// Calendar access changes and EventKit refreshes. Interval "ekRefresh".
    static let eventKit = Logger(subsystem: subsystem, category: "eventkit")
    static let eventKitSignposts = OSSignposter(subsystem: subsystem, category: "eventkit")

    /// Notification reschedule passes. Interval "reschedule".
    static let notifications = Logger(subsystem: subsystem, category: "notifications")
    static let notificationSignposts = OSSignposter(subsystem: subsystem, category: "notifications")

    /// Milliseconds since `start`, for log lines.
    static func ms(since start: ContinuousClock.Instant) -> Int {
        let d = ContinuousClock.now - start
        return Int(d.components.seconds * 1_000 + d.components.attoseconds / 1_000_000_000_000_000)
    }

    /// An error as "domain code", without its (possibly personal) description.
    static func code(_ error: any Error) -> String {
        let ns = error as NSError
        return "\(ns.domain) \(ns.code)"
    }
}
