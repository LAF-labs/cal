import Foundation
import SwiftData
import CalCore

// CloudKit rules for every model here: every attribute optional or defaulted, no unique
// constraints, no required relationships (we use none: items point at categories by id).
//
// Changing the schema in an update (so nobody's data is wiped):
// 1. Copy `CalSchemaV1` to `CalSchemaV2` (versionIdentifier 2.0.0) and change the copy. Keep V1
//    untouched: it describes stores already on people's devices.
// 2. Only additive, CloudKit-compatible changes: new optional/defaulted attributes, new models.
//    Never rename or delete a synced attribute or change its type (older app versions on the
//    user's other devices still read and write it); CloudKit schemas can't drop fields anyway.
// 3. Append V2 to `CalMigrationPlan.schemas` and a `.lightweight(fromVersion: V1, toVersion: V2)`
//    stage (or `.custom` with a `didMigrate` to fill new fields from old ones).
// 4. Point the `EventRecord`… typealiases and `CalDataContainer.schema` at V2.
// 5. Deploy the new CloudKit schema to Production in the CloudKit console before release.
// `SchemaTests` checks the CloudKit rules and that the plan ends at the current version.

/// Version 1 of the on-disk schema (development builds only). Kept as is: stores on devices may
/// still be V1.
public enum CalSchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [Event.self, TaskItem.self, Category.self, ExternalMeta.self]
    }

    /// An app-owned event or the master of an app-owned recurring series.
    @Model
    public final class Event {
        public var id: UUID = UUID()
        public var title: String = ""
        public var start: Date = Date.distantPast
        public var end: Date = Date.distantPast
        public var isAllDay: Bool = false
        public var categoryID: String = CalCategory.personalID
        public var iconName: String?
        public var iconIsAuto: Bool = true
        /// Seconds before start.
        public var alertOffsets: [Double] = []
        /// `RecurrenceFrequency.rawValue`; nil = one-off.
        public var recurrenceFrequency: String?
        /// `RecurrenceEnd.on(day)`.
        public var recurrenceEndDay: Date?
        /// `RecurrenceEnd.afterOccurrences(n)`.
        public var recurrenceCount: Int?
        /// Occurrence days removed from the series ("delete this event" / "edit this event").
        /// Matched by day, so a later change of the series' time keeps them excluded.
        public var excludedDays: [Date] = []
        public var doNotDisturb: Bool = false
        public var modifiedAt: Date = Date.distantPast

        public init(id: UUID = UUID()) { self.id = id }
    }

    @Model
    public final class TaskItem {
        public var id: UUID = UUID()
        public var title: String = ""
        public var dueDay: Date?
        public var dueHour: Int?
        public var dueMinute: Int?
        public var categoryID: String = CalCategory.personalID
        public var isDone: Bool = false
        public var doneAt: Date?
        public var alertOffset: Double?
        public var order: Double = 0
        public var modifiedAt: Date = Date.distantPast

        public init(id: UUID = UUID()) { self.id = id }
    }

    @Model
    public final class Category {
        /// Built-ins use fixed ids ("work", …) so seeds from two devices merge.
        public var id: String = ""
        public var name: String = ""
        public var colorToken: String = CategoryColor.blue.rawValue
        public var order: Int = 0
        /// Seeds use `.distantPast` so a user's rename on another device always wins the dedupe.
        public var modifiedAt: Date = Date.distantPast

        public init(id: String) { self.id = id }
    }

    /// App-side extras for an EventKit event (category, icon, do-not-disturb), keyed by
    /// `calendarItemIdentifier`. Synced, so the choice follows the user to other devices.
    @Model
    public final class ExternalMeta {
        public var externalIdentifier: String = ""
        public var categoryID: String?
        public var iconName: String?
        public var iconIsAuto: Bool = true
        public var doNotDisturb: Bool = false
        public var modifiedAt: Date = Date.distantPast

        public init(externalIdentifier: String) { self.externalIdentifier = externalIdentifier }
    }
}

/// Version 2: date-only values are floating calendar days (see `DayFormat`), marked per row
/// by `dayFormat`. Everything else as V1.
public enum CalSchemaV2: VersionedSchema {
    public static let versionIdentifier = Schema.Version(2, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [Event.self, TaskItem.self, Category.self, ExternalMeta.self]
    }

    /// An app-owned event or the master of an app-owned recurring series.
    @Model
    public final class Event {
        public var id: UUID = UUID()
        public var title: String = ""
        public var start: Date = Date.distantPast
        public var end: Date = Date.distantPast
        public var isAllDay: Bool = false
        public var categoryID: String = CalCategory.personalID
        public var iconName: String?
        public var iconIsAuto: Bool = true
        /// Seconds before start.
        public var alertOffsets: [Double] = []
        /// `RecurrenceFrequency.rawValue`; nil = one-off.
        public var recurrenceFrequency: String?
        /// `RecurrenceEnd.on(day)`.
        public var recurrenceEndDay: Date?
        /// `RecurrenceEnd.afterOccurrences(n)`.
        public var recurrenceCount: Int?
        /// Occurrence days removed from the series ("delete this event" / "edit this event").
        /// Matched by day, so a later change of the series' time keeps them excluded.
        public var excludedDays: [Date] = []
        public var doNotDisturb: Bool = false
        public var modifiedAt: Date = Date.distantPast
        /// `DayFormat.rawValue` of `start`/`end` (all-day only), `recurrenceEndDay` and
        /// `excludedDays`. Rows written by V1 (or an older app on another device) are `.legacy`.
        public var dayFormat: Int = 0

        public init(id: UUID = UUID()) { self.id = id }
    }

    @Model
    public final class TaskItem {
        public var id: UUID = UUID()
        public var title: String = ""
        public var dueDay: Date?
        public var dueHour: Int?
        public var dueMinute: Int?
        public var categoryID: String = CalCategory.personalID
        public var isDone: Bool = false
        public var doneAt: Date?
        public var alertOffset: Double?
        public var order: Double = 0
        public var modifiedAt: Date = Date.distantPast
        /// `DayFormat.rawValue` of `dueDay`.
        public var dayFormat: Int = 0

        public init(id: UUID = UUID()) { self.id = id }
    }

    @Model
    public final class Category {
        /// Built-ins use fixed ids ("work", …) so seeds from two devices merge.
        public var id: String = ""
        public var name: String = ""
        public var colorToken: String = CategoryColor.blue.rawValue
        public var order: Int = 0
        /// Seeds use `.distantPast` so a user's rename on another device always wins the dedupe.
        public var modifiedAt: Date = Date.distantPast

        public init(id: String) { self.id = id }
    }

    /// App-side extras for an EventKit event (category, icon, do-not-disturb), keyed by
    /// `calendarItemIdentifier`. Synced, so the choice follows the user to other devices.
    @Model
    public final class ExternalMeta {
        public var externalIdentifier: String = ""
        public var categoryID: String?
        public var iconName: String?
        public var iconIsAuto: Bool = true
        public var doNotDisturb: Bool = false
        public var modifiedAt: Date = Date.distantPast

        public init(externalIdentifier: String) { self.externalIdentifier = externalIdentifier }
    }
}

/// Version 3: V2 plus event details (location, map place, notes, URL, time zone, availability).
public enum CalSchemaV3: VersionedSchema {
    public static let versionIdentifier = Schema.Version(3, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [Event.self, TaskItem.self, Category.self, ExternalMeta.self]
    }

    /// An app-owned event or the master of an app-owned recurring series.
    @Model
    public final class Event {
        public var id: UUID = UUID()
        public var title: String = ""
        public var start: Date = Date.distantPast
        public var end: Date = Date.distantPast
        public var isAllDay: Bool = false
        public var categoryID: String = CalCategory.personalID
        public var iconName: String?
        public var iconIsAuto: Bool = true
        /// Seconds before start.
        public var alertOffsets: [Double] = []
        /// `RecurrenceFrequency.rawValue`; nil = one-off.
        public var recurrenceFrequency: String?
        /// `RecurrenceEnd.on(day)`.
        public var recurrenceEndDay: Date?
        /// `RecurrenceEnd.afterOccurrences(n)`.
        public var recurrenceCount: Int?
        /// Occurrence days removed from the series ("delete this event" / "edit this event").
        /// Matched by day, so a later change of the series' time keeps them excluded.
        public var excludedDays: [Date] = []
        public var doNotDisturb: Bool = false
        public var modifiedAt: Date = Date.distantPast
        /// `DayFormat.rawValue` of `start`/`end` (all-day only), `recurrenceEndDay` and
        /// `excludedDays`. Rows written by V1 (or an older app on another device) are `.legacy`.
        public var dayFormat: Int = 0
        public var location: String?
        /// JSON of `EventPlace`.
        public var placeData: Data?
        public var notes: String?
        public var urlString: String?
        /// IANA id; nil = floating.
        public var timeZoneID: String?
        /// `EventAvailability.rawValue`.
        public var availability: String?

        public init(id: UUID = UUID()) { self.id = id }
    }

    @Model
    public final class TaskItem {
        public var id: UUID = UUID()
        public var title: String = ""
        public var dueDay: Date?
        public var dueHour: Int?
        public var dueMinute: Int?
        public var categoryID: String = CalCategory.personalID
        public var isDone: Bool = false
        public var doneAt: Date?
        public var alertOffset: Double?
        public var order: Double = 0
        public var modifiedAt: Date = Date.distantPast
        /// `DayFormat.rawValue` of `dueDay`.
        public var dayFormat: Int = 0

        public init(id: UUID = UUID()) { self.id = id }
    }

    @Model
    public final class Category {
        /// Built-ins use fixed ids ("work", …) so seeds from two devices merge.
        public var id: String = ""
        public var name: String = ""
        public var colorToken: String = CategoryColor.blue.rawValue
        public var order: Int = 0
        /// Seeds use `.distantPast` so a user's rename on another device always wins the dedupe.
        public var modifiedAt: Date = Date.distantPast

        public init(id: String) { self.id = id }
    }

    /// App-side extras for an EventKit event (category, icon, do-not-disturb), keyed by
    /// `calendarItemIdentifier`. Synced, so the choice follows the user to other devices.
    @Model
    public final class ExternalMeta {
        public var externalIdentifier: String = ""
        public var categoryID: String?
        public var iconName: String?
        public var iconIsAuto: Bool = true
        public var doNotDisturb: Bool = false
        public var modifiedAt: Date = Date.distantPast

        public init(externalIdentifier: String) { self.externalIdentifier = externalIdentifier }
    }
}

public typealias EventRecord = CalSchemaV3.Event
public typealias TaskRecord = CalSchemaV3.TaskItem
public typealias CategoryRecord = CalSchemaV3.Category
public typealias ExternalMetaRecord = CalSchemaV3.ExternalMeta

/// Every schema version ever shipped, oldest first, and how to get from each to the next.
public enum CalMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [CalSchemaV1.self, CalSchemaV2.self, CalSchemaV3.self] }
    public static var stages: [MigrationStage] { [v1ToV2, v2ToV3] }
    /// The version new stores are created with (the last in `schemas`).
    public static var current: any VersionedSchema.Type { CalSchemaV3.self }

    /// The zone V1 rows were written in. V1 stored local midnights, so converting them needs a
    /// guess: the device's zone at upgrade time. Tests set it.
    nonisolated(unsafe) static var legacyTimeZone: TimeZone?

    /// Adds the event detail attributes (all optional).
    static let v2ToV3 = MigrationStage.lightweight(fromVersion: CalSchemaV2.self, toVersion: CalSchemaV3.self)

    /// Adds `dayFormat`, then rewrites every V1 row's date-only values as floating days.
    static var v1ToV2: MigrationStage {
        .custom(
            fromVersion: CalSchemaV1.self, toVersion: CalSchemaV2.self, willMigrate: nil,
            didMigrate: { context in
                var calendar = Calendar(identifier: .gregorian)
                calendar.timeZone = legacyTimeZone ?? .current
                for r in try context.fetch(FetchDescriptor<CalSchemaV2.Event>()) where r.dayFormat == DayFormat.legacy.rawValue {
                    r.convertToFloating(from: calendar)
                }
                for r in try context.fetch(FetchDescriptor<CalSchemaV2.TaskItem>()) where r.dayFormat == DayFormat.legacy.rawValue {
                    r.convertToFloating(from: calendar)
                }
                try context.save()
            }
        )
    }
}

/// How a row stores date-only values (task due days, all-day event days, excluded days, the
/// "until" day of a series).
enum DayFormat: Int {
    /// The instant of local midnight where it was written (V1). Read as is; it shifts a day
    /// after a time-zone change, which is why V2 replaced it.
    case legacy = 0
    /// The calendar day at 00:00 GMT (`FloatingDay`): the same day in every time zone, like
    /// EventKit's all-day events.
    case floating = 1
}

/// Converts between in-memory days (local midnight in the app's calendar) and stored floating days.
enum FloatingDay {
    static let gmt: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "GMT")!
        return c
    }()

    private static func gregorian(_ zone: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c
    }

    /// The day `day` falls on in `calendar`'s zone, as 00:00 GMT of that date.
    static func store(_ day: Date, in calendar: Calendar) -> Date {
        let parts = gregorian(calendar.timeZone).dateComponents([.year, .month, .day], from: day)
        return gmt.date(from: parts) ?? day
    }

    /// The stored date's day, as the start of that day in `calendar`'s zone.
    static func load(_ stored: Date, in calendar: Calendar) -> Date {
        let local = gregorian(calendar.timeZone)
        let parts = gmt.dateComponents([.year, .month, .day], from: stored)
        return local.date(from: parts).map { local.startOfDay(for: $0) } ?? stored
    }
}


// MARK: - Value <-> record mapping

/// An app-owned event as kept in memory: the value plus the series' excluded days.
struct StoredEvent: Hashable, Sendable {
    var event: CalEvent
    var excludedDays: [Date] = []
}

extension EventRecord {
    /// The event as kept in memory: date-only values as local midnights in `calendar`.
    func stored(calendar: Calendar) -> StoredEvent {
        let floating = dayFormat == DayFormat.floating.rawValue
        func day(_ d: Date) -> Date { floating ? FloatingDay.load(d, in: calendar) : d }
        var s = start, e = end
        if isAllDay { s = day(start); e = day(end) }
        return StoredEvent(
            event: CalEvent(
                id: id, title: title, start: s, end: e, isAllDay: isAllDay,
                categoryID: categoryID, iconName: iconName, iconIsAuto: iconIsAuto,
                alertOffsets: alertOffsets, recurrence: recurrence(day),
                externalIdentifier: nil, isReadOnly: false, doNotDisturb: doNotDisturb,
                location: location, place: placeData.flatMap { try? JSONDecoder().decode(EventPlace.self, from: $0) },
                notes: notes, url: urlString.flatMap(URL.init(string:)), timeZoneID: timeZoneID,
                availability: availability.flatMap(EventAvailability.init(rawValue:))
            ),
            excludedDays: excludedDays.map(day)
        )
    }

    private func recurrence(_ day: (Date) -> Date) -> Recurrence? {
        guard let raw = recurrenceFrequency, let frequency = RecurrenceFrequency(rawValue: raw) else { return nil }
        if let end = recurrenceEndDay { return Recurrence(frequency, end: .on(day(end))) }
        if let count = recurrenceCount { return Recurrence(frequency, end: .afterOccurrences(count)) }
        return Recurrence(frequency)
    }

    /// Writes `s`, storing date-only values as floating days of `calendar`.
    func apply(_ s: StoredEvent, now: Date, calendar: Calendar) {
        func day(_ d: Date) -> Date { FloatingDay.store(d, in: calendar) }
        let e = s.event
        title = e.title
        start = e.isAllDay ? day(e.start) : e.start
        end = e.isAllDay ? day(e.end) : e.end
        isAllDay = e.isAllDay
        categoryID = e.categoryID
        iconName = e.iconName
        iconIsAuto = e.iconIsAuto
        alertOffsets = e.alertOffsets
        recurrenceFrequency = e.recurrence?.frequency.rawValue
        recurrenceEndDay = nil
        recurrenceCount = nil
        switch e.recurrence?.end {
        case .on(let d)?: recurrenceEndDay = day(d)
        case .afterOccurrences(let n)?: recurrenceCount = n
        case .never?, nil: break
        }
        excludedDays = s.excludedDays.map(day)
        doNotDisturb = e.doNotDisturb
        location = e.location
        placeData = e.place.flatMap { try? JSONEncoder().encode($0) }
        notes = e.notes
        urlString = e.url?.absoluteString
        timeZoneID = e.timeZoneID
        availability = e.availability?.rawValue
        dayFormat = DayFormat.floating.rawValue
        modifiedAt = now
    }
}

extension TaskRecord {
    func value(calendar: Calendar) -> CalTask {
        var time: DateComponents?
        if let dueHour { time = DateComponents(hour: dueHour, minute: dueMinute ?? 0) }
        let day = dayFormat == DayFormat.floating.rawValue ? dueDay.map { FloatingDay.load($0, in: calendar) } : dueDay
        return CalTask(
            id: id, title: title, dueDay: day, dueTime: time, categoryID: categoryID,
            isDone: isDone, doneAt: doneAt, alertOffset: alertOffset, order: order
        )
    }

    func apply(_ t: CalTask, now: Date, calendar: Calendar) {
        title = t.title
        dueDay = t.dueDay.map { FloatingDay.store($0, in: calendar) }
        dueHour = t.dueTime?.hour
        dueMinute = t.dueTime == nil ? nil : (t.dueTime?.minute ?? 0)
        categoryID = t.categoryID
        isDone = t.isDone
        doneAt = t.doneAt
        alertOffset = t.alertOffset
        order = t.order
        dayFormat = DayFormat.floating.rawValue
        modifiedAt = now
    }

}

extension CategoryRecord {
    var value: CalCategory {
        CalCategory(id: id, name: name, colorToken: CategoryColor.decoding(colorToken), order: order)
    }

    func apply(_ c: CalCategory, now: Date) {
        name = c.name
        colorToken = c.colorToken.rawValue
        order = c.order
        modifiedAt = now
    }
}

// MARK: - Migration helpers (on the historical V2 models the stage runs on)

extension CalSchemaV2.Event {
    /// V1 → V2: local midnights (in `calendar`'s zone) to floating days. Doesn't touch `modifiedAt`.
    func convertToFloating(from calendar: Calendar) {
        func day(_ d: Date) -> Date { FloatingDay.store(d, in: calendar) }
        if isAllDay {
            start = day(start)
            end = day(end)
        }
        recurrenceEndDay = recurrenceEndDay.map(day)
        excludedDays = excludedDays.map(day)
        dayFormat = DayFormat.floating.rawValue
    }
}

extension CalSchemaV2.TaskItem {
    /// V1 → V2, as `CalSchemaV2.Event.convertToFloating`.
    func convertToFloating(from calendar: Calendar) {
        dueDay = dueDay.map { FloatingDay.store($0, in: calendar) }
        dayFormat = DayFormat.floating.rawValue
    }
}

// MARK: - Content fingerprints (dedupe tie-breaks)

/// A stable text of a record's content, the same on every device (date-only values as stored,
/// so no time zone is involved).
enum Fingerprint {
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = .sortedKeys
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    private static func json<T: Encodable>(_ value: T) -> String {
        (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    static func category(_ r: CategoryRecord) -> String { "\(r.name)|\(r.colorToken)|\(r.order)" }

    static func event(_ r: EventRecord) -> String {
        json(r.stored(calendar: FloatingDay.gmt).event) + "|" + json(r.excludedDays) + "|\(r.dayFormat)"
    }

    static func task(_ r: TaskRecord) -> String { json(r.value(calendar: FloatingDay.gmt)) + "|\(r.dayFormat)" }

    static func meta(_ r: ExternalMetaRecord) -> String {
        "\(r.categoryID ?? "")|\(r.iconName ?? "")|\(r.iconIsAuto)|\(r.doNotDisturb)"
    }
}
