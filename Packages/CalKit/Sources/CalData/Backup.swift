import Foundation
import SwiftData
import CalCore

/// A local backup of everything Cal owns: categories, Cal's own events and tasks, and Cal's
/// extras for EventKit events (category, icon, do-not-disturb). EventKit events themselves live
/// in the user's calendars and aren't included.
///
/// JSON, versioned. Date-only values (due days, all-day days, excluded days, "until" days) are
/// "yyyy-MM-dd" strings, so a backup restores to the same days in any time zone; instants are
/// ISO 8601. Readers accept every version up to `currentVersion` and refuse newer ones.
public struct CalBackup: Codable, Hashable, Sendable {
    public static let formatName = "com.laflabs.cal.backup"
    public static let currentVersion = 1

    public struct Category: Codable, Hashable, Sendable {
        public var id: String
        public var name: String
        public var colorToken: String
        public var order: Int
        /// Nil for a built-in the user never changed.
        public var modifiedAt: Date?
    }

    public struct RecurrenceRule: Codable, Hashable, Sendable {
        public var frequency: String
        /// "yyyy-MM-dd".
        public var untilDay: String?
        public var count: Int?
    }

    public struct Event: Codable, Hashable, Sendable {
        public var id: UUID
        public var title: String
        /// Timed events: instants. All-day events: `startDay`/`endDay` instead (end exclusive).
        public var start: Date?
        public var end: Date?
        public var startDay: String?
        public var endDay: String?
        public var isAllDay: Bool
        public var categoryID: String
        public var iconName: String?
        public var iconIsAuto: Bool
        public var alertOffsets: [Double]
        public var recurrence: RecurrenceRule?
        public var excludedDays: [String]
        public var doNotDisturb: Bool
        public var location: String?
        public var place: EventPlace?
        public var notes: String?
        public var url: String?
        public var timeZoneID: String?
        public var availability: String?
        public var modifiedAt: Date
    }

    public struct Task: Codable, Hashable, Sendable {
        public var id: UUID
        public var title: String
        public var dueDay: String?
        public var dueHour: Int?
        public var dueMinute: Int?
        public var categoryID: String
        public var isDone: Bool
        public var doneAt: Date?
        public var alertOffset: Double?
        public var order: Double
        public var modifiedAt: Date
    }

    /// Cal's extras for one EventKit event, keyed as in the store (shared id when known).
    public struct EventKitExtra: Codable, Hashable, Sendable {
        public var externalIdentifier: String
        public var categoryID: String?
        public var iconName: String?
        public var iconIsAuto: Bool
        public var doNotDisturb: Bool
        public var modifiedAt: Date
    }

    public var format: String
    public var version: Int
    public var exportedAt: Date
    public var categories: [Category]
    public var events: [Event]
    public var tasks: [Task]
    public var eventKitExtras: [EventKitExtra]

    public init(exportedAt: Date, categories: [Category], events: [Event], tasks: [Task], eventKitExtras: [EventKitExtra]) {
        format = Self.formatName
        version = Self.currentVersion
        self.exportedAt = exportedAt
        self.categories = categories
        self.events = events
        self.tasks = tasks
        self.eventKitExtras = eventKitExtras
    }

    public func encoded() throws -> Data { try Self.encoder.encode(self) }

    /// Reads a backup file. Throws `BackupError` for something that isn't one, a newer version,
    /// or damaged content.
    public static func decode(_ data: Data) throws(BackupError) -> CalBackup {
        struct Header: Decodable { var format: String?; var version: Int? }
        guard let header = try? decoder.decode(Header.self, from: data), header.format == formatName,
              let version = header.version else { throw .notABackup }
        guard version <= currentVersion else { throw .newerVersion(version) }
        do {
            return try decoder.decode(CalBackup.self, from: data)
        } catch {
            throw .damaged(String(describing: error))
        }
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys, .prettyPrinted]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    /// "yyyy-MM-dd" of a floating day (00:00 GMT).
    static func dayString(_ floating: Date) -> String {
        let p = FloatingDay.gmt.dateComponents([.year, .month, .day], from: floating)
        return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0)
    }

    /// The floating day (00:00 GMT) of "yyyy-MM-dd".
    static func floatingDay(_ s: String) throws(BackupError) -> Date {
        let parts = s.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let d = FloatingDay.gmt.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else {
            throw .damaged("bad day \"\(s)\"")
        }
        return d
    }
}

public enum BackupError: Error, Hashable, Sendable {
    case notABackup
    /// Made by a newer version of Cal.
    case newerVersion(Int)
    case damaged(String)
    case saveFailed(String)
}

/// How an import treats what's already there.
public enum BackupImportMode: Sendable {
    /// Adds what's missing; an item that exists on both sides takes the newer copy.
    case merge
    /// Deletes all of Cal's own data first (as Delete account does, minus iCloud and settings).
    case replace
}

public struct BackupImportSummary: Hashable, Sendable {
    public var added = 0
    public var updated = 0
    /// Items already there and newer (merge only).
    public var kept = 0
    /// Backup categories folded into an existing one (same name, or no room: the limit is
    /// `CalBackup.categoryLimit`); their items moved with them (merge only).
    public var mergedCategories = 0
}

extension CalBackup {
    /// At most this many categories (one per colour), as Settings allows.
    public static var categoryLimit: Int { min(8, CategoryColor.allCases.count) }
}

extension LiveStore {
    /// Everything Cal owns, as a backup (see `CalBackup`).
    public func makeBackup() throws -> CalBackup {
        let cal = clock.calendar
        let categories = try context.fetch(FetchDescriptor<CategoryRecord>(sortBy: [SortDescriptor(\.order)])).map { r in
            CalBackup.Category(id: r.id, name: r.name, colorToken: r.colorToken, order: r.order,
                               modifiedAt: r.modifiedAt == .distantPast ? nil : r.modifiedAt)
        }
        let events = try context.fetch(FetchDescriptor<EventRecord>()).map { r in
            Self.backupEvent(r, legacyCalendar: cal)
        }.sorted { $0.id.uuidString < $1.id.uuidString }
        let tasks = try context.fetch(FetchDescriptor<TaskRecord>()).map { r in
            let floating = r.dayFormat == DayFormat.floating.rawValue
            return CalBackup.Task(
                id: r.id, title: r.title,
                dueDay: r.dueDay.map { CalBackup.dayString(floating ? $0 : FloatingDay.store($0, in: cal)) },
                dueHour: r.dueHour, dueMinute: r.dueMinute, categoryID: r.categoryID, isDone: r.isDone,
                doneAt: r.doneAt, alertOffset: r.alertOffset, order: r.order, modifiedAt: r.modifiedAt
            )
        }.sorted { $0.id.uuidString < $1.id.uuidString }
        let extras = try context.fetch(FetchDescriptor<ExternalMetaRecord>()).map { r in
            CalBackup.EventKitExtra(externalIdentifier: r.externalIdentifier, categoryID: r.categoryID, iconName: r.iconName,
                                    iconIsAuto: r.iconIsAuto, doNotDisturb: r.doNotDisturb, modifiedAt: r.modifiedAt)
        }.sorted { $0.externalIdentifier < $1.externalIdentifier }
        return CalBackup(exportedAt: clock.now(), categories: categories, events: events, tasks: tasks, eventKitExtras: extras)
    }

    /// `makeBackup()` as JSON, for a file the user saves.
    public func exportBackup() throws -> Data { try makeBackup().encoded() }

    /// Restores a backup file. All or nothing: on any error nothing changes.
    @discardableResult
    public func importBackup(_ data: Data, mode: BackupImportMode) throws(BackupError) -> BackupImportSummary {
        try importBackup(CalBackup.decode(data), mode: mode)
    }

    @discardableResult
    public func importBackup(_ backup: CalBackup, mode: BackupImportMode) throws(BackupError) -> BackupImportSummary {
        guard backup.format == CalBackup.formatName else { throw .notABackup }
        guard backup.version <= CalBackup.currentVersion else { throw .newerVersion(backup.version) }
        // Imported items are written now: newer than a Delete account tombstone, and synced as new edits.
        let now = clock.now()
        var summary = BackupImportSummary()
        var folded: Set<String> = []
        do {
            writeGeneration += 1
            if mode == .replace {
                for r in try context.fetch(FetchDescriptor<EventRecord>()) { context.delete(r) }
                for r in try context.fetch(FetchDescriptor<TaskRecord>()) { context.delete(r) }
                for r in try context.fetch(FetchDescriptor<CategoryRecord>()) { context.delete(r) }
                for r in try context.fetch(FetchDescriptor<ExternalMetaRecord>()) { context.delete(r) }
            }
            func existing<R: PersistentModel>(_ all: [R], _ key: (R) -> String) -> [String: R] {
                Dictionary(all.map { (key($0), $0) }, uniquingKeysWith: { a, b in a })
            }
            func decide(_ current: Date?, _ incoming: Date?) -> Bool? {
                // nil = add, true = update, false = keep
                guard let current else { return nil }
                return (incoming ?? .distantPast) > current
            }
            let categories = mode == .replace ? [:] : existing(try context.fetch(FetchDescriptor<CategoryRecord>())) { $0.id }
            // Merge: a new category that has a local twin by name, or that doesn't fit under the
            // limit, is folded into a local one, and its items follow (DS-10).
            let plan = mode == .replace ? CategoryMergePlan(map: [:], colors: [:])
                : CategoryMergePlan(incoming: backup.categories, local: Array(categories.values))
            summary.mergedCategories = plan.map.count
            folded = Set(plan.map.keys)
            func categoryID(_ id: String) -> String { plan.map[id] ?? id }
            for c in backup.categories where plan.map[c.id] == nil {
                let r: CategoryRecord
                switch decide(categories[c.id]?.modifiedAt, c.modifiedAt) {
                case nil: r = CategoryRecord(id: c.id); context.insert(r); summary.added += 1
                case true?: r = categories[c.id]!; summary.updated += 1
                case false?: summary.kept += 1; continue
                }
                r.name = c.name
                r.colorToken = plan.colors[c.id]?.rawValue ?? CategoryColor(rawValue: c.colorToken)?.rawValue ?? CategoryColor.blue.rawValue
                r.order = c.order
                r.modifiedAt = c.modifiedAt == nil ? .distantPast : now
            }
            let events = mode == .replace ? [:] : existing(try context.fetch(FetchDescriptor<EventRecord>())) { $0.id.uuidString }
            for e in backup.events {
                let r: EventRecord
                switch decide(events[e.id.uuidString]?.modifiedAt, e.modifiedAt) {
                case nil: r = EventRecord(id: e.id); context.insert(r); summary.added += 1
                case true?: r = events[e.id.uuidString]!; summary.updated += 1
                case false?: summary.kept += 1; continue
                }
                try Self.restore(e, into: r)
                r.categoryID = categoryID(r.categoryID)
                r.modifiedAt = now
            }
            let tasks = mode == .replace ? [:] : existing(try context.fetch(FetchDescriptor<TaskRecord>())) { $0.id.uuidString }
            for t in backup.tasks {
                let r: TaskRecord
                switch decide(tasks[t.id.uuidString]?.modifiedAt, t.modifiedAt) {
                case nil: r = TaskRecord(id: t.id); context.insert(r); summary.added += 1
                case true?: r = tasks[t.id.uuidString]!; summary.updated += 1
                case false?: summary.kept += 1; continue
                }
                r.title = t.title
                r.dueDay = try t.dueDay.map(CalBackup.floatingDay)
                r.dueHour = t.dueHour
                r.dueMinute = t.dueMinute
                r.categoryID = categoryID(t.categoryID)
                r.isDone = t.isDone
                r.doneAt = t.doneAt
                r.alertOffset = t.alertOffset
                r.order = t.order
                r.dayFormat = DayFormat.floating.rawValue
                r.modifiedAt = now
            }
            let metas = mode == .replace ? [:] : existing(try context.fetch(FetchDescriptor<ExternalMetaRecord>())) { $0.externalIdentifier }
            for m in backup.eventKitExtras {
                let r: ExternalMetaRecord
                switch decide(metas[m.externalIdentifier]?.modifiedAt, m.modifiedAt) {
                case nil: r = ExternalMetaRecord(externalIdentifier: m.externalIdentifier); context.insert(r); summary.added += 1
                case true?: r = metas[m.externalIdentifier]!; summary.updated += 1
                case false?: summary.kept += 1; continue
                }
                r.categoryID = m.categoryID.map(categoryID)
                r.iconName = m.iconName
                r.iconIsAuto = m.iconIsAuto
                r.doNotDisturb = m.doNotDisturb
                r.modifiedAt = now
            }
            try context.save()
        } catch let error as BackupError {
            context.rollback()
            throw error
        } catch {
            context.rollback()
            throw .saveFailed(String(describing: error))
        }
        forgetUndo()
        // A built-in deleted since the backup is back for the account: no device may drop it
        // as a deleted seed again (DS-9).
        restoreBuiltIns(Set(backup.categories.map(\.id)).subtracting(folded))
        if notificationsPaused { resumeNotifications() }
        reload()
        return summary
    }

    static func backupEvent(_ r: EventRecord, legacyCalendar cal: Calendar) -> CalBackup.Event {
        let floating = r.dayFormat == DayFormat.floating.rawValue
        func day(_ d: Date) -> String { CalBackup.dayString(floating ? d : FloatingDay.store(d, in: cal)) }
        let rule = r.recurrenceFrequency.map {
            CalBackup.RecurrenceRule(frequency: $0, untilDay: r.recurrenceEndDay.map(day), count: r.recurrenceCount)
        }
        return CalBackup.Event(
            id: r.id, title: r.title,
            start: r.isAllDay ? nil : r.start, end: r.isAllDay ? nil : r.end,
            startDay: r.isAllDay ? day(r.start) : nil, endDay: r.isAllDay ? day(r.end) : nil,
            isAllDay: r.isAllDay, categoryID: r.categoryID, iconName: r.iconName, iconIsAuto: r.iconIsAuto,
            alertOffsets: r.alertOffsets, recurrence: rule, excludedDays: r.excludedDays.map(day),
            doNotDisturb: r.doNotDisturb, location: r.location,
            place: r.placeData.flatMap { try? JSONDecoder().decode(EventPlace.self, from: $0) },
            notes: r.notes, url: r.urlString, timeZoneID: r.timeZoneID, availability: r.availability, modifiedAt: r.modifiedAt
        )
    }

    static func restore(_ e: CalBackup.Event, into r: EventRecord) throws(BackupError) {
        r.title = e.title
        r.isAllDay = e.isAllDay
        if e.isAllDay {
            guard let s = e.startDay, let end = e.endDay else { throw .damaged("all-day event \(e.id) without days") }
            r.start = try CalBackup.floatingDay(s)
            r.end = try CalBackup.floatingDay(end)
        } else {
            guard let s = e.start, let end = e.end else { throw .damaged("event \(e.id) without times") }
            r.start = s
            r.end = end
        }
        guard r.end >= r.start else { throw .damaged("event \(e.id) ends before it starts") }
        r.categoryID = e.categoryID
        r.iconName = e.iconName
        r.iconIsAuto = e.iconIsAuto
        r.alertOffsets = e.alertOffsets
        if let rule = e.recurrence, RecurrenceFrequency(rawValue: rule.frequency) != nil {
            r.recurrenceFrequency = rule.frequency
            r.recurrenceEndDay = try rule.untilDay.map(CalBackup.floatingDay)
            r.recurrenceCount = rule.count
        } else {
            r.recurrenceFrequency = nil
            r.recurrenceEndDay = nil
            r.recurrenceCount = nil
        }
        r.excludedDays = try e.excludedDays.map(CalBackup.floatingDay)
        r.doNotDisturb = e.doNotDisturb
        r.location = e.location
        r.placeData = e.place.flatMap { try? JSONEncoder().encode($0) }
        r.notes = e.notes
        r.urlString = e.url
        r.timeZoneID = e.timeZoneID
        r.availability = e.availability.flatMap { EventAvailability(rawValue: $0)?.rawValue }
        r.dayFormat = DayFormat.floating.rawValue
    }
}

/// How a merge fits a backup's categories next to the local ones.
struct CategoryMergePlan {
    /// Backup category id → the local category its items go to.
    var map: [String: String]
    /// New colours for added categories whose colour a local one already has.
    var colors: [String: CategoryColor]

    init(map: [String: String], colors: [String: CategoryColor]) {
        self.map = map
        self.colors = colors
    }

    init(incoming: [CalBackup.Category], local: [CategoryRecord]) {
        var map: [String: String] = [:], colors: [String: CategoryColor] = [:]
        let localIDs = Set(local.map(\.id))
        var used = Set(local.map { CategoryColor.decoding($0.colorToken) })
        var count = local.count
        func key(_ name: String) -> String { name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let byName = Dictionary(local.map { (key($0.name), $0.id) }, uniquingKeysWith: { a, _ in a })
        let localByColor = Dictionary(local.map { (CategoryColor.decoding($0.colorToken), $0.id) }, uniquingKeysWith: { a, _ in a })
        let firstLocal = local.sorted { $0.order == $1.order ? $0.id < $1.id : $0.order < $1.order }.first?.id
        for c in incoming.sorted(by: { $0.order == $1.order ? $0.id < $1.id : $0.order < $1.order }) where !localIDs.contains(c.id) {
            let color = CategoryColor.decoding(c.colorToken)
            if let twin = byName[key(c.name)] {
                map[c.id] = twin
            } else if count < CalBackup.categoryLimit {
                count += 1
                if used.contains(color), let free = CategoryColor.allCases.first(where: { !used.contains($0) }) {
                    colors[c.id] = free
                    used.insert(free)
                } else {
                    used.insert(color)
                }
            } else if let target = localByColor[color] ?? firstLocal {
                map[c.id] = target
            }
        }
        self.map = map
        self.colors = colors
    }
}
