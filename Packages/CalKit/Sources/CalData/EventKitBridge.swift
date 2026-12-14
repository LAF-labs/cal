import Foundation
import EventKit
import CoreGraphics
import CoreLocation
import CalCore

// MARK: - Source abstraction (EventKit in the app, a fake in tests)

public enum CalendarAccess: String, Hashable, Sendable {
    case notDetermined, fullAccess, writeOnly, denied, restricted

    /// Whether external events can be read.
    public var canRead: Bool { self == .fullAccess }
}

/// EventKit span, without importing EventKit into callers.
public enum ExternalSpan: Hashable, Sendable {
    case thisEvent, futureEvents

    var ekSpan: EKSpan { self == .thisEvent ? .thisEvent : .futureEvents }
}

/// A calendar from EventKit (iCloud, Google, subscriptions, …).
public struct ExternalCalendar: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    /// Account name ("iCloud", "Gmail", "Subscribed Calendars").
    public var sourceTitle: String
    /// "#RRGGBB" of the calendar's colour.
    public var colorHex: String
    public var isReadOnly: Bool

    public init(id: String, title: String, sourceTitle: String, colorHex: String, isReadOnly: Bool) {
        self.id = id
        self.title = title
        self.sourceTitle = sourceTitle
        self.colorHex = colorHex
        self.isReadOnly = isReadOnly
    }
}

/// One EventKit occurrence, already in CalCore's conventions (exclusive end, offsets in seconds before).
public struct ExternalEvent: Hashable, Sendable {
    /// `calendarItemIdentifier` (shared by every occurrence of a series). Device-local.
    public var identifier: String
    /// `calendarItemExternalIdentifier`: the same on every device that syncs the calendar (nil
    /// until the calendar's server assigned one). Cal's own extras are keyed by it.
    public var sharedIdentifier: String?
    public var calendarID: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var alertOffsets: [TimeInterval]
    /// Nil also for rules CalCore can't express (see `hasUnsupportedRecurrence`).
    public var recurrence: Recurrence?
    /// The series has rules Cal can't express (several rules, positional, other intervals).
    /// Cal never rewrites them: edits leave the rules alone.
    public var hasUnsupportedRecurrence: Bool
    public var isReadOnly: Bool
    public var location: String?
    public var place: EventPlace?
    public var notes: String?
    public var url: URL?
    /// `EKEvent.timeZone`; nil = floating.
    public var timeZoneID: String?
    public var availability: EventAvailability?
    public var attendees: [EventParticipant]
    public var organizer: EventParticipant?
    /// An occurrence edited on its own (`EKEvent.isDetached`).
    public var isDetached: Bool
    /// The series' rules exactly as EventKit holds them (also the ones Cal can't express), so a
    /// deleted series can be re-created as it was.
    public var rules: [ExternalRule]
    /// Every alarm, including absolute and location-based ones (`alertOffsets` lists only the
    /// "before start" ones Cal can show and edit).
    public var alarms: [ExternalAlarm]

    public init(
        identifier: String, calendarID: String, title: String, start: Date, end: Date, isAllDay: Bool = false,
        alertOffsets: [TimeInterval] = [], recurrence: Recurrence? = nil, hasUnsupportedRecurrence: Bool = false,
        isReadOnly: Bool = false, sharedIdentifier: String? = nil,
        location: String? = nil, place: EventPlace? = nil, notes: String? = nil, url: URL? = nil,
        timeZoneID: String? = nil, availability: EventAvailability? = nil,
        attendees: [EventParticipant] = [], organizer: EventParticipant? = nil, isDetached: Bool = false,
        rules: [ExternalRule]? = nil, alarms: [ExternalAlarm]? = nil
    ) {
        self.rules = rules ?? recurrence.map { [ExternalRule($0)] } ?? []
        self.alarms = alarms ?? alertOffsets.map { ExternalAlarm(offset: $0) }
        self.location = location
        self.place = place
        self.notes = notes
        self.url = url
        self.timeZoneID = timeZoneID
        self.availability = availability
        self.attendees = attendees
        self.organizer = organizer
        self.isDetached = isDetached
        self.identifier = identifier
        self.sharedIdentifier = sharedIdentifier
        self.calendarID = calendarID
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.alertOffsets = alertOffsets
        self.recurrence = recurrence
        self.hasUnsupportedRecurrence = hasUnsupportedRecurrence
        self.isReadOnly = isReadOnly
    }
}

/// What to change on an external event. Nil fields are left alone.
public struct ExternalEventUpdate: Hashable, Sendable {
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var alertOffsets: [TimeInterval]?
    /// `.some(nil)` removes the repeat rule; `nil` leaves the rules untouched.
    public var recurrence: Recurrence??
    // Details: `nil` = leave alone, `.some(nil)` = clear.
    public var location: String??
    public var place: EventPlace??
    public var notes: String??
    public var url: URL??
    public var timeZoneID: String??
    /// Written only where the calendar supports it.
    public var availability: EventAvailability??
    /// Raw rules to write exactly (restoring a deleted or cut series); wins over `recurrence`.
    /// Nil = leave the rules to `recurrence`.
    public var rules: [ExternalRule]?
    /// Every alarm, replacing all of them (restores); wins over `alertOffsets`, which replaces
    /// only the "before start" alarms and keeps absolute and location-based ones.
    public var alarms: [ExternalAlarm]?

    public init(
        title: String, start: Date, end: Date, isAllDay: Bool, alertOffsets: [TimeInterval]? = nil, recurrence: Recurrence?? = nil,
        location: String?? = nil, place: EventPlace?? = nil, notes: String?? = nil, url: URL?? = nil,
        timeZoneID: String?? = nil, availability: EventAvailability?? = nil,
        rules: [ExternalRule]? = nil, alarms: [ExternalAlarm]? = nil
    ) {
        self.rules = rules
        self.alarms = alarms
        self.location = location
        self.place = place
        self.notes = notes
        self.url = url
        self.timeZoneID = timeZoneID
        self.availability = availability
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.alertOffsets = alertOffsets
        self.recurrence = recurrence
    }
}

extension ExternalEventUpdate {
    /// Whether any detail field (location, notes, …) is set.
    var changesAnything: Bool {
        location != nil || place != nil || notes != nil || url != nil || timeZoneID != nil || availability != nil
    }

    /// Everything `e` holds, to re-create it as it was (a restore after a delete).
    /// - Parameter withRules: false for one occurrence brought back on its own.
    init(restoring e: ExternalEvent, withRules: Bool) {
        self.init(
            title: e.title, start: e.start, end: e.end, isAllDay: e.isAllDay,
            location: .some(e.location), place: .some(e.place), notes: .some(e.notes), url: .some(e.url),
            timeZoneID: .some(e.timeZoneID), availability: .some(e.availability),
            rules: withRules ? e.rules : [], alarms: e.alarms
        )
    }
}

/// One EventKit recurrence rule, field for field (`EKRecurrenceRule`), as a value.
public struct ExternalRule: Hashable, Sendable {
    public enum Frequency: Int, Hashable, Sendable { case daily, weekly, monthly, yearly }
    /// `EKRecurrenceDayOfWeek`: weekday 1 = Sunday … 7 = Saturday; weekNumber 0 = every week.
    public struct Weekday: Hashable, Sendable {
        public var weekday: Int
        public var weekNumber: Int
        public init(weekday: Int, weekNumber: Int = 0) { self.weekday = weekday; self.weekNumber = weekNumber }
    }

    public var frequency: Frequency
    public var interval: Int
    public var firstDayOfTheWeek: Int
    public var daysOfTheWeek: [Weekday]?
    public var daysOfTheMonth: [Int]?
    public var monthsOfTheYear: [Int]?
    public var weeksOfTheYear: [Int]?
    public var daysOfTheYear: [Int]?
    public var setPositions: [Int]?
    /// The rule's end: a date, or a count (0 = none).
    public var endDate: Date?
    public var occurrenceCount: Int

    public init(
        frequency: Frequency, interval: Int = 1, firstDayOfTheWeek: Int = 0, daysOfTheWeek: [Weekday]? = nil,
        daysOfTheMonth: [Int]? = nil, monthsOfTheYear: [Int]? = nil, weeksOfTheYear: [Int]? = nil,
        daysOfTheYear: [Int]? = nil, setPositions: [Int]? = nil, endDate: Date? = nil, occurrenceCount: Int = 0
    ) {
        self.frequency = frequency
        self.interval = interval
        self.firstDayOfTheWeek = firstDayOfTheWeek
        self.daysOfTheWeek = daysOfTheWeek
        self.daysOfTheMonth = daysOfTheMonth
        self.monthsOfTheYear = monthsOfTheYear
        self.weeksOfTheYear = weeksOfTheYear
        self.daysOfTheYear = daysOfTheYear
        self.setPositions = setPositions
        self.endDate = endDate
        self.occurrenceCount = occurrenceCount
    }

    /// The rule Cal writes for `r` (the same as `EventKitSource.rule(_:calendar:)`), for fakes
    /// and snapshots that don't come from EventKit.
    public init(_ r: Recurrence, calendar: Calendar = .current) {
        var end: Date?, count = 0
        switch r.end {
        case .never: break
        case .on(let day): end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day))!.addingTimeInterval(-1)
        case .afterOccurrences(let n): count = max(1, n)
        }
        switch r.frequency {
        case .daily: self.init(frequency: .daily, endDate: end, occurrenceCount: count)
        case .weekdays: self.init(frequency: .weekly, daysOfTheWeek: (2...6).map { Weekday(weekday: $0) }, endDate: end, occurrenceCount: count)
        case .weekly: self.init(frequency: .weekly, endDate: end, occurrenceCount: count)
        case .biweekly: self.init(frequency: .weekly, interval: 2, endDate: end, occurrenceCount: count)
        case .monthly: self.init(frequency: .monthly, endDate: end, occurrenceCount: count)
        }
    }
}

/// One EventKit alarm (`EKAlarm`), as a value.
public struct ExternalAlarm: Hashable, Sendable {
    public enum Proximity: String, Hashable, Sendable { case none, enter, leave }

    /// Seconds before the start (EventKit's `-relativeOffset`); ignored when `absoluteDate` is set.
    public var offset: TimeInterval
    public var absoluteDate: Date?
    /// A location-based alarm fires on arriving at or leaving `place`, not at a time.
    public var proximity: Proximity
    public var place: EventPlace?

    public init(offset: TimeInterval = 0, absoluteDate: Date? = nil, proximity: Proximity = .none, place: EventPlace? = nil) {
        self.offset = offset
        self.absoluteDate = absoluteDate
        self.proximity = proximity
        self.place = place
    }

    /// A plain "before start" alarm: what `alertOffsets` shows and edits.
    public var isRelative: Bool { absoluteDate == nil && proximity == .none }
}

public enum ExternalCalendarError: Error, Hashable, Sendable {
    case noAccess
    case notFound
    case readOnly
    case saveFailed(String)
}

@MainActor
public protocol ExternalCalendarSource: AnyObject {
    var access: CalendarAccess { get }
    /// Shows the system prompt only when access is `.notDetermined`.
    func requestFullAccess() async -> CalendarAccess
    func calendars() -> [ExternalCalendar]
    func events(in interval: DateInterval) -> [ExternalEvent]
    /// The series' first occurrence (or the single event).
    func event(identifier: String) -> ExternalEvent?
    /// Every event of a series shares its `calendarItemExternalIdentifier`; nil when none is
    /// on this device. Finds events Cal hasn't read yet by the key its extras are stored under.
    func event(sharedIdentifier: String) -> ExternalEvent?
    /// - Parameter occurrenceStart: the occurrence to edit; nil = the first occurrence.
    /// - Returns: the edited event's identifier afterwards: a "this and following" edit of a
    ///   later occurrence splits the series, and the edited part gets a new one.
    @discardableResult
    func update(identifier: String, occurrenceStart: Date?, with update: ExternalEventUpdate, span: ExternalSpan) throws(ExternalCalendarError) -> String
    func delete(identifier: String, occurrenceStart: Date?, span: ExternalSpan) throws(ExternalCalendarError)
    /// Creates a new event in a writable calendar; returns its `calendarItemIdentifier`.
    /// `.notFound` when the calendar is gone, `.readOnly` when it can't take new events.
    func create(_ event: ExternalEventUpdate, calendarID: String) throws(ExternalCalendarError) -> String
    /// Called on the main actor whenever the calendar database changes (any app, any device).
    var onChange: (@MainActor () -> Void)? { get set }
}

// MARK: - EventKit implementation

@MainActor
public final class EventKitSource: ExternalCalendarSource {
    public var onChange: (@MainActor () -> Void)?
    private var observer: NSObjectProtocol?
    private var pendingChange: Task<Void, Never>?
    private var made: EKEventStore?

    /// The EventKit connection, made on first use. Reads check `access` first, so without
    /// calendar access (or before asking) no `EKEventStore` is created at all.
    public var store: EKEventStore {
        if let made { return made }
        let store = EKEventStore()
        attach(store)
        return store
    }

    /// - Parameter store: an existing store (tests); nil = make one when first needed.
    public init(store: EKEventStore? = nil) {
        if let store { attach(store) }
    }

    private func attach(_ store: EKEventStore) {
        made = store
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.databaseChanged() }
        }
    }

    isolated deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        pendingChange?.cancel()
    }

    /// EventKit posts changes in bursts (a sync brings many); refresh once they settle.
    private func databaseChanged() {
        pendingChange?.cancel()
        pendingChange = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            self?.pendingChange = nil
            self?.onChange?()
        }
    }

    public var access: CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: .notDetermined
        case .fullAccess: .fullAccess
        case .writeOnly: .writeOnly
        case .denied: .denied
        case .restricted: .restricted
        @unknown default: .denied
        }
    }

    public func requestFullAccess() async -> CalendarAccess {
        guard access == .notDetermined else { return access }
        _ = try? await store.requestFullAccessToEvents()
        return access
    }

    public func calendars() -> [ExternalCalendar] {
        guard access.canRead else { return [] }
        return store.calendars(for: .event).map { c in
            ExternalCalendar(
                id: c.calendarIdentifier, title: c.title, sourceTitle: c.source?.title ?? "",
                colorHex: Self.hex(c.cgColor), isReadOnly: !c.allowsContentModifications
            )
        }
    }

    public func events(in interval: DateInterval) -> [ExternalEvent] {
        guard access.canRead else { return [] }
        let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: nil)
        return store.events(matching: predicate).map(Self.snapshot)
    }

    public func event(identifier: String) -> ExternalEvent? {
        guard access.canRead, let ek = store.calendarItem(withIdentifier: identifier) as? EKEvent else { return nil }
        return Self.snapshot(ek)
    }

    public func event(sharedIdentifier: String) -> ExternalEvent? {
        guard access.canRead else { return nil }
        let items = store.calendarItems(withExternalIdentifier: sharedIdentifier).compactMap { $0 as? EKEvent }
        return items.min { $0.startDate < $1.startDate }.map(Self.snapshot)
    }

    @discardableResult
    public func update(identifier: String, occurrenceStart: Date?, with update: ExternalEventUpdate, span: ExternalSpan) throws(ExternalCalendarError) -> String {
        let ek = try find(identifier, occurrenceStart)
        guard ek.calendar.allowsContentModifications else { throw .readOnly }
        Self.apply(update, to: ek)
        do {
            try store.save(ek, span: span.ekSpan, commit: true)
        } catch {
            store.reset() // drop the half-applied edit
            throw .saveFailed(error.localizedDescription)
        }
        return ek.calendarItemIdentifier
    }

    public func create(_ event: ExternalEventUpdate, calendarID: String) throws(ExternalCalendarError) -> String {
        guard access.canRead else { throw .noAccess }
        guard let calendar = store.calendar(withIdentifier: calendarID) else { throw .notFound }
        guard calendar.allowsContentModifications else { throw .readOnly }
        let ek = EKEvent(eventStore: store)
        ek.calendar = calendar
        Self.apply(event, to: ek)
        do {
            try store.save(ek, span: .thisEvent, commit: true)
        } catch {
            store.reset()
            throw .saveFailed(error.localizedDescription)
        }
        return ek.calendarItemIdentifier
    }

    /// Writes the fields of `update` onto `ek` (alarms and rules only when given).
    static func apply(_ update: ExternalEventUpdate, to ek: EKEvent) {
        ek.title = update.title
        ek.isAllDay = update.isAllDay
        ek.startDate = update.start
        // EventKit's all-day end is inside the last day.
        ek.endDate = update.isAllDay ? update.end.addingTimeInterval(-1) : update.end
        if let alarms = update.alarms {
            for alarm in ek.alarms ?? [] { ek.removeAlarm(alarm) }
            for alarm in alarms { ek.addAlarm(Self.ekAlarm(alarm)) }
        } else if let offsets = update.alertOffsets {
            // Only the "before start" alarms: absolute and location-based ones stay (DS-17).
            let current = (ek.alarms ?? []).filter(Self.isRelative).map { -$0.relativeOffset }
            if Set(current) != Set(offsets) {
                for alarm in ek.alarms ?? [] where Self.isRelative(alarm) { ek.removeAlarm(alarm) }
                for offset in offsets.sorted() { ek.addAlarm(EKAlarm(relativeOffset: -offset)) }
            }
        }
        if let rules = update.rules {
            for rule in ek.recurrenceRules ?? [] { ek.removeRecurrenceRule(rule) }
            for rule in rules { ek.addRecurrenceRule(Self.ekRule(rule)) }
        } else if let recurrence = update.recurrence {
            for rule in ek.recurrenceRules ?? [] { ek.removeRecurrenceRule(rule) }
            if let recurrence { ek.addRecurrenceRule(Self.rule(recurrence, calendar: Calendar.current)) }
        }
        if let zone = update.timeZoneID {
            ek.timeZone = zone.flatMap(TimeZone.init(identifier:))
        }
        // The map location first: setting it can overwrite the text location.
        if let place = update.place {
            ek.structuredLocation = place.map(Self.structuredLocation)
        }
        if let location = update.location { ek.location = location }
        if let notes = update.notes { ek.notes = notes }
        if let url = update.url { ek.url = url }
        if let availability = update.availability {
            let value = availability.map(Self.ekAvailability) ?? .notSupported
            if value == .notSupported || Self.supports(ek.calendar, value) { ek.availability = value }
        }
    }

    static func isRelative(_ alarm: EKAlarm) -> Bool { alarm.absoluteDate == nil && alarm.proximity == .none }

    /// The "before start" offsets Cal shows and edits (not absolute or location-based alarms).
    static func alertOffsets(_ alarms: [EKAlarm]?) -> [TimeInterval] {
        (alarms ?? []).filter(isRelative).map { -$0.relativeOffset }.sorted()
    }

    static func alarm(_ a: EKAlarm) -> ExternalAlarm {
        let proximity: ExternalAlarm.Proximity = switch a.proximity {
        case .enter: .enter
        case .leave: .leave
        default: .none
        }
        return ExternalAlarm(offset: -a.relativeOffset, absoluteDate: a.absoluteDate, proximity: proximity,
                             place: Self.place(a.structuredLocation))
    }

    static func ekAlarm(_ a: ExternalAlarm) -> EKAlarm {
        let alarm = a.absoluteDate.map { EKAlarm(absoluteDate: $0) } ?? EKAlarm(relativeOffset: -a.offset)
        switch a.proximity {
        case .none: break
        case .enter: alarm.proximity = .enter
        case .leave: alarm.proximity = .leave
        }
        if let place = a.place { alarm.structuredLocation = Self.structuredLocation(place) }
        return alarm
    }

    static func externalRule(_ r: EKRecurrenceRule) -> ExternalRule {
        let frequency: ExternalRule.Frequency = switch r.frequency {
        case .daily: .daily
        case .weekly: .weekly
        case .monthly: .monthly
        case .yearly: .yearly
        @unknown default: .daily
        }
        return ExternalRule(
            frequency: frequency, interval: r.interval, firstDayOfTheWeek: r.firstDayOfTheWeek,
            daysOfTheWeek: r.daysOfTheWeek?.map { ExternalRule.Weekday(weekday: $0.dayOfTheWeek.rawValue, weekNumber: $0.weekNumber) },
            daysOfTheMonth: r.daysOfTheMonth?.map(\.intValue), monthsOfTheYear: r.monthsOfTheYear?.map(\.intValue),
            weeksOfTheYear: r.weeksOfTheYear?.map(\.intValue), daysOfTheYear: r.daysOfTheYear?.map(\.intValue),
            setPositions: r.setPositions?.map(\.intValue),
            endDate: r.recurrenceEnd?.endDate, occurrenceCount: r.recurrenceEnd?.occurrenceCount ?? 0
        )
    }

    static func ekRule(_ r: ExternalRule) -> EKRecurrenceRule {
        let frequency: EKRecurrenceFrequency = switch r.frequency {
        case .daily: .daily
        case .weekly: .weekly
        case .monthly: .monthly
        case .yearly: .yearly
        }
        let end: EKRecurrenceEnd? = r.endDate.map { EKRecurrenceEnd(end: $0) }
            ?? (r.occurrenceCount > 0 ? EKRecurrenceEnd(occurrenceCount: r.occurrenceCount) : nil)
        func numbers(_ v: [Int]?) -> [NSNumber]? { v?.map { NSNumber(value: $0) } }
        // (`firstDayOfTheWeek` is read-only in EventKit; it only matters for weekly rules with an
        // interval > 1 and several days, and the calendar's own default is used then.)
        return EKRecurrenceRule(
            recurrenceWith: frequency, interval: max(1, r.interval),
            daysOfTheWeek: r.daysOfTheWeek?.compactMap { d in
                EKWeekday(rawValue: d.weekday).map { d.weekNumber == 0 ? EKRecurrenceDayOfWeek($0) : EKRecurrenceDayOfWeek($0, weekNumber: d.weekNumber) }
            },
            daysOfTheMonth: numbers(r.daysOfTheMonth), monthsOfTheYear: numbers(r.monthsOfTheYear),
            weeksOfTheYear: numbers(r.weeksOfTheYear), daysOfTheYear: numbers(r.daysOfTheYear),
            setPositions: numbers(r.setPositions), end: end
        )
    }

    static func structuredLocation(_ p: EventPlace) -> EKStructuredLocation {
        let l = EKStructuredLocation(title: p.title)
        if let lat = p.latitude, let lon = p.longitude { l.geoLocation = CLLocation(latitude: lat, longitude: lon) }
        if let radius = p.radius { l.radius = radius }
        return l
    }

    static func place(_ l: EKStructuredLocation?) -> EventPlace? {
        guard let l, let title = l.title else { return nil }
        let c = l.geoLocation?.coordinate
        return EventPlace(title: title, latitude: c?.latitude, longitude: c?.longitude, radius: l.radius > 0 ? l.radius : nil)
    }

    static func ekAvailability(_ a: EventAvailability) -> EKEventAvailability {
        switch a {
        case .busy: .busy
        case .free: .free
        case .tentative: .tentative
        case .unavailable: .unavailable
        }
    }

    static func availability(_ a: EKEventAvailability) -> EventAvailability? {
        switch a {
        case .busy: .busy
        case .free: .free
        case .tentative: .tentative
        case .unavailable: .unavailable
        case .notSupported: nil
        @unknown default: nil
        }
    }

    static func supports(_ calendar: EKCalendar?, _ a: EKEventAvailability) -> Bool {
        guard let mask = calendar?.supportedEventAvailabilities else { return false }
        switch a {
        case .busy: return mask.contains(.busy)
        case .free: return mask.contains(.free)
        case .tentative: return mask.contains(.tentative)
        case .unavailable: return mask.contains(.unavailable)
        default: return false
        }
    }

    static func participant(_ p: EKParticipant) -> EventParticipant {
        let address = p.url.absoluteString
        let email = address.lowercased().hasPrefix("mailto:") ? String(address.dropFirst("mailto:".count)).removingPercentEncoding : nil
        let status: EventParticipant.Status = switch p.participantStatus {
        case .pending: .pending
        case .accepted: .accepted
        case .declined: .declined
        case .tentative: .tentative
        case .delegated: .delegated
        case .completed: .completed
        case .inProcess: .inProcess
        default: .unknown
        }
        let role: EventParticipant.Role = switch p.participantRole {
        case .required: .required
        case .optional: .optional
        case .chair: .chair
        case .nonParticipant: .nonParticipant
        default: .unknown
        }
        return EventParticipant(name: p.name, email: email, status: status, role: role, isCurrentUser: p.isCurrentUser)
    }

    public func delete(identifier: String, occurrenceStart: Date?, span: ExternalSpan) throws(ExternalCalendarError) {
        let ek = try find(identifier, occurrenceStart)
        guard ek.calendar.allowsContentModifications else { throw .readOnly }
        do {
            try store.remove(ek, span: span.ekSpan, commit: true)
        } catch {
            store.reset()
            throw .saveFailed(error.localizedDescription)
        }
    }

    private func find(_ identifier: String, _ occurrenceStart: Date?) throws(ExternalCalendarError) -> EKEvent {
        guard access.canRead else { throw .noAccess }
        guard let occurrenceStart else {
            guard let ek = store.calendarItem(withIdentifier: identifier) as? EKEvent else { throw .notFound }
            return ek
        }
        // Occurrences share the identifier; find the one starting at `occurrenceStart`.
        let window = DateInterval(start: occurrenceStart.addingTimeInterval(-86_400 * 2), end: occurrenceStart.addingTimeInterval(86_400 * 2))
        let candidates = store.events(matching: store.predicateForEvents(withStart: window.start, end: window.end, calendars: nil))
            .filter { $0.calendarItemIdentifier == identifier }
        if let exact = candidates.first(where: { $0.startDate == occurrenceStart || $0.occurrenceDate == occurrenceStart }) {
            return exact
        }
        if let sameDay = candidates.first(where: { Calendar.current.isDate($0.startDate, inSameDayAs: occurrenceStart) }) {
            return sameDay
        }
        throw .notFound
    }

    // MARK: Mapping

    static func snapshot(_ ek: EKEvent) -> ExternalEvent {
        let calendar = Calendar.current
        var end: Date = ek.endDate
        if ek.isAllDay {
            // EventKit ends all-day events at 23:59:59 of the last day; CalCore uses next midnight.
            end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: ek.endDate))!
        }
        let rules = ek.recurrenceRules ?? []
        let mapped = rules.count == 1 ? Self.recurrence(from: rules[0], start: ek.startDate, calendar: calendar) : nil
        return ExternalEvent(
            identifier: ek.calendarItemIdentifier,
            calendarID: ek.calendar.calendarIdentifier,
            title: ek.title ?? "",
            start: ek.startDate,
            end: end,
            isAllDay: ek.isAllDay,
            // Location-based and absolute alarms aren't "before start" alerts (DS-17); `alarms` keeps them.
            alertOffsets: Self.alertOffsets(ek.alarms),
            recurrence: mapped,
            hasUnsupportedRecurrence: !rules.isEmpty && mapped == nil,
            isReadOnly: !ek.calendar.allowsContentModifications,
            sharedIdentifier: ek.calendarItemExternalIdentifier.flatMap { $0.isEmpty ? nil : $0 },
            location: ek.location.flatMap { $0.isEmpty ? nil : $0 },
            place: Self.place(ek.structuredLocation),
            notes: ek.notes.flatMap { $0.isEmpty ? nil : $0 },
            url: ek.url,
            timeZoneID: ek.timeZone?.identifier,
            availability: Self.availability(ek.availability),
            attendees: (ek.attendees ?? []).map(Self.participant),
            organizer: ek.organizer.map(Self.participant),
            isDetached: ek.isDetached,
            rules: rules.map(Self.externalRule),
            alarms: (ek.alarms ?? []).map(Self.alarm)
        )
    }

    static let weekdaysSet: Set<EKWeekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]

    /// Nil when CalCore can't express the rule exactly (custom days, "2nd Tuesday", every 3 weeks,
    /// yearly, …); such series keep their rules untouched.
    static func recurrence(from rule: EKRecurrenceRule, start: Date? = nil, calendar: Calendar) -> Recurrence? {
        let frequency: RecurrenceFrequency
        let days = Set((rule.daysOfTheWeek ?? []).map(\.dayOfTheWeek))
        // A weekday in a weekly rule must be the start's own ("weekly on Tuesday" from a Monday isn't weekly).
        if days.count == 1, let start, let only = days.first, only.rawValue != calendar.component(.weekday, from: start) { return nil }
        guard (rule.daysOfTheWeek ?? []).allSatisfy({ $0.weekNumber == 0 }) else { return nil }
        let hasPositional = rule.daysOfTheMonth != nil || rule.monthsOfTheYear != nil || rule.weeksOfTheYear != nil
            || rule.daysOfTheYear != nil || rule.setPositions != nil
        guard !hasPositional else { return nil }
        switch (rule.frequency, rule.interval) {
        case (.daily, 1) where days.isEmpty: frequency = .daily
        case (.weekly, 1) where days == weekdaysSet: frequency = .weekdays
        case (.weekly, 1) where days.count <= 1: frequency = .weekly
        case (.weekly, 2) where days.count <= 1: frequency = .biweekly
        case (.monthly, 1) where days.isEmpty: frequency = .monthly
        default: return nil
        }
        var end = RecurrenceEnd.never
        if let e = rule.recurrenceEnd {
            if let date = e.endDate { end = .on(calendar.startOfDay(for: date)) }
            else if e.occurrenceCount > 0 { end = .afterOccurrences(e.occurrenceCount) }
        }
        return Recurrence(frequency, end: end)
    }

    static func rule(_ r: Recurrence, calendar: Calendar) -> EKRecurrenceRule {
        let end: EKRecurrenceEnd? = switch r.end {
        case .never: nil
        case .on(let day):
            EKRecurrenceEnd(end: calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day))!.addingTimeInterval(-1))
        case .afterOccurrences(let n): EKRecurrenceEnd(occurrenceCount: max(1, n))
        }
        switch r.frequency {
        case .daily:
            return EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: end)
        case .weekdays:
            return EKRecurrenceRule(
                recurrenceWith: .weekly, interval: 1,
                daysOfTheWeek: [.monday, .tuesday, .wednesday, .thursday, .friday].map { EKRecurrenceDayOfWeek($0) },
                daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil, end: end
            )
        case .weekly:
            return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: end)
        case .biweekly:
            return EKRecurrenceRule(recurrenceWith: .weekly, interval: 2, end: end)
        case .monthly:
            return EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: end)
        }
    }

    static func hex(_ color: CGColor?) -> String {
        guard let color,
              let srgb = color.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil),
              let c = srgb.components, c.count >= 3 else { return "#80ABF7" }
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c[0]), byte(c[1]), byte(c[2]))
    }
}

// MARK: - Category guess for external calendars

enum CalendarColorMatcher {
    /// CalDesign's category colours (CalData can't import CalDesign).
    static let tokenHex: [CategoryColor: String] = [
        .blue: "#80ABF7", .coral: "#F3937F", .lilac: "#B79DF3", .green: "#7FD19E",
        .teal: "#6FCFD0", .pink: "#F29BC4", .amber: "#F2BC6B", .slate: "#A3A9B8",
    ]

    /// The category whose colour is closest in hue to the calendar's colour.
    static func category(forHex hex: String, in categories: [CalCategory]) -> CalCategory.ID? {
        guard let target = hue(hex), !categories.isEmpty else { return categories.first?.id }
        return categories.min { a, b in
            distance(target, hue(tokenHex[a.colorToken] ?? "") ?? 0) < distance(target, hue(tokenHex[b.colorToken] ?? "") ?? 0)
        }?.id
    }

    static func distance(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return min(d, 360 - d)
    }

    /// Hue in degrees; nil for unparsable or grey colours.
    static func hue(_ hex: String) -> Double? {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard s.count == 6, let v = Int(s, radix: 16) else { return nil }
        let r = Double((v >> 16) & 0xFF) / 255, g = Double((v >> 8) & 0xFF) / 255, b = Double(v & 0xFF) / 255
        let maxV = max(r, g, b), minV = min(r, g, b), d = maxV - minV
        guard d > 0.04 else { return nil }
        var h: Double
        if maxV == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
        else if maxV == g { h = (b - r) / d + 2 }
        else { h = (r - g) / d + 4 }
        h *= 60
        return h < 0 ? h + 360 : h
    }
}
