import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif
import CalCore

/// The App Group shared by the app and any extension (widgets, intents, watch). The app keeps a
/// small read-only snapshot of the coming days there, so an extension never opens the SwiftData
/// store (which only the app may write, and which CloudKit mirrors).
public enum CalSharedContainer {
    /// Must match the App Group entitlement of the app and its extensions.
    public static let appGroupIdentifier = "group.com.laflabs.cal"
    static let snapshotFileName = "upcoming.json"

    /// The shared directory; nil without the App Group entitlement (then nothing is written).
    public static func directory(fileManager: FileManager = .default) -> URL? {
        fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
    }

    /// The latest snapshot the app wrote. Nil when there is none, it can't be read, or it was
    /// written by a newer, incompatible app version. Safe from any process and thread.
    public static func readSnapshot(from directory: URL? = directory()) -> UpcomingSnapshot? {
        guard let directory,
              let data = try? Data(contentsOf: directory.appending(path: snapshotFileName)),
              let snapshot = try? UpcomingSnapshot.decoder.decode(UpcomingSnapshot.self, from: data),
              snapshot.version <= UpcomingSnapshot.currentVersion else { return nil }
        return snapshot
    }

    /// Writes atomically, so a reader never sees half a file.
    static func write(_ snapshot: UpcomingSnapshot, to directory: URL) throws {
        let data = try UpcomingSnapshot.encoder.encode(snapshot)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appending(path: snapshotFileName), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// What an extension needs to show the coming days without the store: events (Cal's and
/// EventKit's, hidden calendars left out) and tasks per day, the overdue count, and categories.
/// Versioned: readers ignore a snapshot newer than they understand.
public struct UpcomingSnapshot: Codable, Hashable, Sendable {
    public static let currentVersion = 1

    public struct Event: Codable, Hashable, Sendable, Identifiable {
        /// The occurrence's series id plus its start, unique within the snapshot.
        public var id: String
        public var eventID: UUID
        public var title: String
        public var start: Date
        public var end: Date
        public var isAllDay: Bool
        public var categoryID: CalCategory.ID
        public var iconName: String
        public var location: String?
        public var isExternal: Bool
    }

    public struct Task: Codable, Hashable, Sendable, Identifiable {
        public var id: UUID
        public var title: String
        /// Minutes after midnight of a timed task; nil = any time that day.
        public var dueMinutes: Int?
        public var isDone: Bool
        public var categoryID: CalCategory.ID
        public var iconName: String
    }

    public struct Day: Codable, Hashable, Sendable {
        /// "yyyy-MM-dd" in `UpcomingSnapshot.timeZoneID`.
        public var date: String
        public var events: [Event]
        public var tasks: [Task]
    }

    public var version: Int
    public var generatedAt: Date
    /// The zone the days were cut in (the app's when it wrote this).
    public var timeZoneID: String
    public var categories: [CalCategory]
    /// Open tasks due before the first day.
    public var overdueCount: Int
    /// Consecutive days from the day it was written.
    public var days: [Day]

    /// The day `date` falls on in the snapshot's zone, if covered.
    public func day(containing date: Date) -> Day? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        let key = Self.key(for: date, calendar: cal)
        return days.first { $0.date == key }
    }

    public func category(id: CalCategory.ID) -> CalCategory? { categories.first { $0.id == id } }

    static func key(for date: Date, calendar: Calendar) -> String {
        let p = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = .sortedKeys
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

extension LiveStore {
    /// The coming `days` days (from today), as an extension would show them.
    public func upcomingSnapshot(days: Int = 14) -> UpcomingSnapshot {
        let cal = clock.calendar
        let today = clock.startOfDay(clock.now())
        var result: [UpcomingSnapshot.Day] = []
        for offset in 0..<max(1, days) {
            let day = clock.day(today, plus: offset)
            let events = events(on: day).map { e in
                UpcomingSnapshot.Event(
                    id: e.id.uuidString + "@" + String(Int(e.start.timeIntervalSince1970)), eventID: e.id, title: e.title,
                    start: e.start, end: e.end, isAllDay: e.isAllDay, categoryID: e.categoryID,
                    iconName: e.resolvedIconName, location: e.location, isExternal: e.externalIdentifier != nil
                )
            }
            let tasks = tasks(on: day).map { t in
                UpcomingSnapshot.Task(
                    id: t.id, title: t.title, dueMinutes: t.dueTime.map { ($0.hour ?? 0) * 60 + ($0.minute ?? 0) },
                    isDone: t.isDone, categoryID: t.categoryID, iconName: IconGuesser.guess(title: t.title, category: t.categoryID)
                )
            }
            result.append(UpcomingSnapshot.Day(date: UpcomingSnapshot.key(for: day, calendar: cal), events: events, tasks: tasks))
        }
        return UpcomingSnapshot(
            version: UpcomingSnapshot.currentVersion, generatedAt: clock.now(), timeZoneID: cal.timeZone.identifier,
            categories: categories, overdueCount: overdueTasks(today: today).count, days: result
        )
    }

    /// Rewrites the shared snapshot shortly after changes settle (when `snapshotDirectory` is
    /// set), then asks widgets to reload.
    /// Also rewrites it just after the next midnight, so "today" moves on with no change (DS-14).
    func scheduleSnapshot() {
        guard snapshotDirectory != nil else { return }
        snapshotTask?.cancel()
        snapshotTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.writeSnapshotNow()
            // Holds the store only while writing, so a dropped store isn't kept alive.
            while !Task.isCancelled, let clock = self?.clock {
                let now = clock.now()
                let wait = clock.day(now, plus: 1).timeIntervalSince(now) + 1
                guard wait > 0, wait < 26 * 3600 else { return }
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                self?.writeSnapshotNow()
            }
        }
    }

    /// Writes the shared snapshot right away (also called by tests and on background).
    public func writeSnapshotNow() {
        guard let directory = snapshotDirectory else { return }
        let snapshot = upcomingSnapshot(days: snapshotDays)
        guard snapshot.days != lastSnapshot?.days || snapshot.categories != lastSnapshot?.categories
                || snapshot.overdueCount != lastSnapshot?.overdueCount || snapshot.timeZoneID != lastSnapshot?.timeZoneID else { return }
        do {
            try CalSharedContainer.write(snapshot, to: directory)
            lastSnapshot = snapshot
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        } catch {
            // A full disk or a locked device: the next change tries again.
        }
    }
}
