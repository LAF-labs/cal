import Foundation
import MetricKit
import OSLog
import UIKit

/// On-device diagnostics, no third parties: MetricKit payloads (crashes, hangs, launch, hitches,
/// CPU/disk exceptions, daily metrics) saved as JSON in Application Support, plus this run's
/// `com.laflabs.cal` log. Settings › About › Diagnostics exports one text file the owner can share.
///
/// Nothing leaves the device unless the user shares the file.
nonisolated final class Diagnostics: NSObject, MXMetricManagerSubscriber, Sendable {
    static let shared = Diagnostics()
    static let subsystem = "com.laflabs.cal"

    /// Log categories used across the app (CalData uses the same subsystem and names).
    enum Category: String, CaseIterable {
        case launch, sync, eventkit, notifications, diagnostics
    }

    static func logger(_ category: Category) -> Logger { Logger(subsystem: subsystem, category: category.rawValue) }
    static func signposter(_ category: Category) -> OSSignposter { OSSignposter(subsystem: subsystem, category: category.rawValue) }

    /// How many payload files are kept (oldest go first).
    static let keep = 40

    private let log = Diagnostics.logger(.diagnostics)

    /// `Application Support/Diagnostics`.
    var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Diagnostics", isDirectory: true)
    }

    /// Subscribes to MetricKit. Payloads arrive at most daily (diagnostics: on the next launch after
    /// the event), on a background queue.
    func start() {
        MXMetricManager.shared.add(self)
        // Diagnostics delivered before this launch subscribed (e.g. the crash that ended the last run).
        save(MXMetricManager.shared.pastDiagnosticPayloads.map { ("diagnostic", $0.jsonRepresentation(), $0.timeStampEnd) })
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        save(payloads.map { ("metrics", $0.jsonRepresentation(), $0.timeStampEnd) })
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        save(payloads.map { ("diagnostic", $0.jsonRepresentation(), $0.timeStampEnd) })
    }

    private func save(_ items: [(kind: String, json: Data, end: Date)]) {
        guard !items.isEmpty else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        for item in items {
            let stamp = Self.fileStamp.string(from: item.end)
            let url = folder.appendingPathComponent("\(stamp)-\(item.kind).json")
            if !fm.fileExists(atPath: url.path) { try? item.json.write(to: url, options: .atomic) }
        }
        log.notice("saved \(items.count, privacy: .public) MetricKit payload(s)")
        prune()
    }

    private func prune() {
        let files = payloadFiles()
        guard files.count > Self.keep else { return }
        for url in files.prefix(files.count - Self.keep) { try? FileManager.default.removeItem(at: url) }
    }

    /// Saved payloads, oldest first (file names start with the UTC end time).
    func payloadFiles() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    // MARK: Export

    /// Writes one plain-text report to the temporary folder and returns it: device and app facts,
    /// every saved MetricKit payload, and this run's Cal log (OSLogStore, current process).
    func exportReport() async -> URL? {
        await Task.detached(priority: .userInitiated) { [self] in
            var text = header()
            text += "\n== MetricKit payloads (\(payloadFiles().count)) ==\n"
            for url in payloadFiles() {
                text += "\n--- \(url.lastPathComponent)\n"
                text += (try? String(contentsOf: url, encoding: .utf8)) ?? "(unreadable)"
                text += "\n"
            }
            text += "\n== Log, this run (subsystem \(Self.subsystem)) ==\n"
            text += logLines().joined(separator: "\n")
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("Cal-diagnostics-\(Self.fileStamp.string(from: Date())).txt")
            do {
                try text.write(to: url, atomically: true, encoding: .utf8)
                return url
            } catch {
                log.error("export failed: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }.value
    }

    private func header() -> String {
        let info = Bundle.main.infoDictionary
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        var machine = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.machine", &machine, &size, nil, 0)
        let model = String(decoding: machine.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return """
        Cal diagnostics
        Created: \(ISO8601DateFormatter().string(from: Date()))
        App: \(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))
        iOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
        Device: \(model)
        Locale: \(Locale.current.identifier), time zone \(TimeZone.current.identifier)
        Contents: MetricKit payloads (crash, hang, launch, hitch, CPU and disk diagnostics; daily metrics)
        and Cal's own log lines. No events, tasks or names are logged.

        """
    }

    /// Cal's log lines from this process (iOS only lets an app read its own current run).
    private func logLines() -> [String] {
        guard let store = try? OSLogStore(scope: .currentProcessIdentifier) else { return ["(log unavailable)"] }
        let predicate = NSPredicate(format: "subsystem == %@", Self.subsystem)
        guard let entries = try? store.getEntries(matching: predicate) else { return ["(log unavailable)"] }
        let time = DateFormatter()
        time.dateFormat = "HH:mm:ss.SSS"
        return entries.compactMap { $0 as? OSLogEntryLog }.suffix(2_000).map {
            "\(time.string(from: $0.date)) [\($0.category)] \($0.composedMessage)"
        }
    }

    private static let fileStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return f
    }()
}
