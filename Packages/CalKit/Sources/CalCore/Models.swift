import Foundation

// MARK: - Category

/// Colour slot of a category. CalDesign maps each slot to its token colour.
/// `allCases` order is the picker order; a category limit of `allCases.count` keeps colours unique.
public enum CategoryColor: String, Codable, Hashable, Sendable, CaseIterable {
    case blue, coral, lilac, green
    case teal, pink, amber, slate

    /// Unknown raw values (a newer app version's colour, synced to an older one) decode as `.blue`.
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = CategoryColor(rawValue: raw) ?? .blue
    }

    /// `CategoryColor(rawValue:)` with the same fallback, for stores that keep the raw string.
    public static func decoding(_ raw: String?) -> CategoryColor {
        raw.flatMap(CategoryColor.init(rawValue:)) ?? .blue
    }
}

public struct CalCategory: Identifiable, Hashable, Sendable, Codable {
    public typealias ID = String

    public var id: ID
    public var name: String
    public var colorToken: CategoryColor
    public var order: Int

    public init(id: ID = UUID().uuidString, name: String, colorToken: CategoryColor, order: Int) {
        self.id = id
        self.name = name
        self.colorToken = colorToken
        self.order = order
    }

    // Built-in ids (stable across devices and sync).
    public static let workID: ID = "work"
    public static let personalID: ID = "personal"
    public static let homeID: ID = "home"
    public static let healthID: ID = "health"

    public static let work = CalCategory(id: workID, name: "Work", colorToken: .blue, order: 0)
    public static let personal = CalCategory(id: personalID, name: "Personal", colorToken: .coral, order: 1)
    public static let home = CalCategory(id: homeID, name: "Home", colorToken: .lilac, order: 2)
    public static let health = CalCategory(id: healthID, name: "Health", colorToken: .green, order: 3)

    /// The four categories every new account starts with.
    public static let defaults: [CalCategory] = [work, personal, home, health]

    /// The name to show. A built-in category whose name the user never changed is translated.
    /// No default locale: pass `clock.locale`, so names follow the app language, not the system one.
    public func localizedName(locale: Locale) -> String {
        guard let builtIn = Self.defaults.first(where: { $0.id == id }), builtIn.name == name else { return name }
        return Localizer(locale: locale, bundle: .module, table: "Categories")("category.\(id)")
    }
}

/// What `deleteCategory(_:moveItemsTo:)` changed, as the values before the move (Undo: save the
/// category back, then save each task and event).
public struct CategoryDeletion: Sendable {
    public var category: CalCategory
    public var tasks: [CalTask]
    public var events: [CalEvent]

    public init(category: CalCategory, tasks: [CalTask], events: [CalEvent]) {
        self.category = category
        self.tasks = tasks
        self.events = events
    }
}

// MARK: - Recurrence

public enum RecurrenceFrequency: String, Codable, Hashable, Sendable, CaseIterable {
    case daily, weekdays, weekly, biweekly, monthly
}

public enum RecurrenceEnd: Codable, Hashable, Sendable {
    case never
    /// Last day an occurrence may start on (start of day).
    case on(Date)
    case afterOccurrences(Int)
}

public struct Recurrence: Codable, Hashable, Sendable {
    public var frequency: RecurrenceFrequency
    public var end: RecurrenceEnd

    public init(_ frequency: RecurrenceFrequency, end: RecurrenceEnd = .never) {
        self.frequency = frequency
        self.end = end
    }
}

/// Which occurrences an edit or delete of a recurring event applies to.
public enum RecurrenceScope: String, Codable, Hashable, Sendable, CaseIterable {
    case thisEvent, futureEvents, allEvents
}

// MARK: - Event details

/// EventKit's availability values (minus "not supported").
public enum EventAvailability: String, Codable, Hashable, Sendable, CaseIterable {
    case busy, free, tentative, unavailable
}

/// A map location: a title and, when known, coordinates.
public struct EventPlace: Codable, Hashable, Sendable {
    public var title: String
    public var latitude: Double?
    public var longitude: Double?
    /// Metres; nil = the system default.
    public var radius: Double?

    public init(title: String, latitude: Double? = nil, longitude: Double? = nil, radius: Double? = nil) {
        self.title = title
        self.latitude = latitude
        self.longitude = longitude
        self.radius = radius
    }
}

/// An invitee or organizer (read-only, from EventKit).
public struct EventParticipant: Codable, Hashable, Sendable {
    public enum Status: String, Codable, Hashable, Sendable {
        case unknown, pending, accepted, declined, tentative, delegated, completed, inProcess
    }
    public enum Role: String, Codable, Hashable, Sendable {
        case unknown, required, optional, chair, nonParticipant
    }

    public var name: String?
    /// From a `mailto:` address; nil for other kinds of address.
    public var email: String?
    public var status: Status
    public var role: Role
    public var isCurrentUser: Bool

    public init(name: String?, email: String?, status: Status = .unknown, role: Role = .unknown, isCurrentUser: Bool = false) {
        self.name = name
        self.email = email
        self.status = status
        self.role = role
        self.isCurrentUser = isCurrentUser
    }
}

// MARK: - Items

public enum ItemKind: String, Codable, Hashable, Sendable, CaseIterable {
    case event, task
}

/// Identifies an event or a task across the app (editor requests, toasts, reveal).
public enum ItemID: Hashable, Sendable, Codable {
    case event(UUID)
    case task(UUID)

    public var kind: ItemKind {
        switch self {
        case .event: .event
        case .task: .task
        }
    }

    public var uuid: UUID {
        switch self {
        case .event(let id), .task(let id): id
        }
    }
}

public struct CalEvent: Identifiable, Hashable, Sendable, Codable {
    public var id: UUID
    public var title: String
    public var start: Date
    /// Exclusive end. All-day events run from start of day to start of the next day.
    public var end: Date
    public var isAllDay: Bool
    public var categoryID: CalCategory.ID
    /// Icon name from the CalDesign icon set. Nil means "guess from the title".
    public var iconName: String?
    /// True while the icon follows the title (IconGuesser); false once the user picked one.
    public var iconIsAuto: Bool
    /// Seconds before `start` (0 = at start, 86_400 = one day before). Empty = no alert.
    public var alertOffsets: [TimeInterval]
    public var recurrence: Recurrence?
    /// EventKit `calendarItemIdentifier` when the event lives in an external calendar.
    public var externalIdentifier: String?
    /// External events from read-only calendars (subscriptions, holidays).
    public var isReadOnly: Bool
    public var doNotDisturb: Bool

    // Details (EventKit fields; Cal-owned events keep them too). Nil = none.

    /// Free-text location, as typed or synced.
    public var location: String?
    /// A map location (EventKit structured location). Its title is usually `location`.
    public var place: EventPlace?
    public var notes: String?
    public var url: URL?
    /// The zone the event was made in (IANA id). Nil = floating (follows the device), as
    /// EventKit all-day events are.
    public var timeZoneID: String?
    /// Busy, free, …; nil = the calendar doesn't support it or it was never set.
    public var availability: EventAvailability?
    /// Invitees (read-only: only the organizer's server can change them).
    public var attendees: [EventParticipant]
    public var organizer: EventParticipant?
    /// The series repeats by rules Cal can't show or edit (several rules, "2nd Tuesday", every
    /// 3 weeks, …). They're kept exactly as they are: edits leave the repeat alone, and
    /// `recurrence` is only an approximation (or nil).
    public var recurrenceIsReadOnly: Bool
    /// An occurrence of an EventKit series that was edited on its own (moved or changed).
    public var isDetached: Bool

    public init(
        id: UUID = UUID(),
        title: String,
        start: Date,
        end: Date,
        isAllDay: Bool = false,
        categoryID: CalCategory.ID,
        iconName: String? = nil,
        iconIsAuto: Bool = true,
        alertOffsets: [TimeInterval] = [],
        recurrence: Recurrence? = nil,
        externalIdentifier: String? = nil,
        isReadOnly: Bool = false,
        doNotDisturb: Bool = false,
        location: String? = nil,
        place: EventPlace? = nil,
        notes: String? = nil,
        url: URL? = nil,
        timeZoneID: String? = nil,
        availability: EventAvailability? = nil,
        attendees: [EventParticipant] = [],
        organizer: EventParticipant? = nil,
        recurrenceIsReadOnly: Bool = false,
        isDetached: Bool = false
    ) {
        self.location = location
        self.place = place
        self.notes = notes
        self.url = url
        self.timeZoneID = timeZoneID
        self.availability = availability
        self.attendees = attendees
        self.organizer = organizer
        self.recurrenceIsReadOnly = recurrenceIsReadOnly
        self.isDetached = isDetached
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.categoryID = categoryID
        self.iconName = iconName
        self.iconIsAuto = iconIsAuto
        self.alertOffsets = alertOffsets
        self.recurrence = recurrence
        self.externalIdentifier = externalIdentifier
        self.isReadOnly = isReadOnly
        self.doNotDisturb = doNotDisturb
    }

    /// Values encoded before the detail fields existed still decode.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decode(Date.self, forKey: .end)
        isAllDay = try c.decodeIfPresent(Bool.self, forKey: .isAllDay) ?? false
        categoryID = try c.decode(String.self, forKey: .categoryID)
        iconName = try c.decodeIfPresent(String.self, forKey: .iconName)
        iconIsAuto = try c.decodeIfPresent(Bool.self, forKey: .iconIsAuto) ?? true
        alertOffsets = try c.decodeIfPresent([TimeInterval].self, forKey: .alertOffsets) ?? []
        recurrence = try c.decodeIfPresent(Recurrence.self, forKey: .recurrence)
        externalIdentifier = try c.decodeIfPresent(String.self, forKey: .externalIdentifier)
        isReadOnly = try c.decodeIfPresent(Bool.self, forKey: .isReadOnly) ?? false
        doNotDisturb = try c.decodeIfPresent(Bool.self, forKey: .doNotDisturb) ?? false
        location = try c.decodeIfPresent(String.self, forKey: .location)
        place = try c.decodeIfPresent(EventPlace.self, forKey: .place)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        url = try c.decodeIfPresent(URL.self, forKey: .url)
        timeZoneID = try c.decodeIfPresent(String.self, forKey: .timeZoneID)
        availability = try? c.decodeIfPresent(EventAvailability.self, forKey: .availability)
        attendees = try c.decodeIfPresent([EventParticipant].self, forKey: .attendees) ?? []
        organizer = try c.decodeIfPresent(EventParticipant.self, forKey: .organizer)
        recurrenceIsReadOnly = try c.decodeIfPresent(Bool.self, forKey: .recurrenceIsReadOnly) ?? false
        isDetached = try c.decodeIfPresent(Bool.self, forKey: .isDetached) ?? false
    }

    public var itemID: ItemID { .event(id) }
    public var duration: TimeInterval { end.timeIntervalSince(start) }
    /// The event's own zone, when it has one.
    public var timeZone: TimeZone? { timeZoneID.flatMap(TimeZone.init(identifier:)) }

    /// An EventKit invitation from someone else (the user is an invitee, not the organizer).
    /// As in Apple Calendar, its title, time, details and repeat belong to the organizer: Cal's
    /// store refuses to change them (`DataError.invitationReadOnly`), while alerts and Cal's own
    /// fields (category, icon, do-not-disturb) stay editable. Deleting it removes it from the
    /// user's calendar, which servers may report to the organizer as a decline: warn first.
    public var isInvitation: Bool {
        guard externalIdentifier != nil, let organizer, !organizer.isCurrentUser else { return false }
        return !attendees.isEmpty
    }

    /// The icon to draw: the picked one, or a guess from the title and category.
    public var resolvedIconName: String {
        if !iconIsAuto, let iconName { return iconName }
        return IconGuesser.guess(title: title, category: categoryID)
    }
}

public struct CalTask: Identifiable, Hashable, Sendable, Codable {
    public var id: UUID
    public var title: String
    /// Start of the due day in the user's calendar; nil = Someday.
    public var dueDay: Date?
    /// Hour and minute only; nil = any time that day.
    public var dueTime: DateComponents?
    public var categoryID: CalCategory.ID
    public var isDone: Bool
    public var doneAt: Date?
    /// Seconds before the due time (0 = at time). Nil = no alert. Needs a due time.
    public var alertOffset: TimeInterval?
    /// Manual order within a day (ascending).
    public var order: Double

    public init(
        id: UUID = UUID(),
        title: String,
        dueDay: Date? = nil,
        dueTime: DateComponents? = nil,
        categoryID: CalCategory.ID,
        isDone: Bool = false,
        doneAt: Date? = nil,
        alertOffset: TimeInterval? = nil,
        order: Double = 0
    ) {
        self.id = id
        self.title = title
        self.dueDay = dueDay
        self.dueTime = dueTime
        self.categoryID = categoryID
        self.isDone = isDone
        self.doneAt = doneAt
        self.alertOffset = alertOffset
        self.order = order
    }

    public var itemID: ItemID { .task(id) }
    public var isSomeday: Bool { dueDay == nil }

    /// Due day + due time as an absolute date, if both are set.
    public func dueDate(in calendar: Calendar) -> Date? {
        guard let dueDay else { return nil }
        guard let dueTime else { return nil }
        return calendar.wallClock(hour: dueTime.hour ?? 0, minute: dueTime.minute ?? 0, on: dueDay)
    }

    /// Minutes after midnight of the due time, for sorting. Nil when there is no time.
    public var dueMinutes: Int? {
        guard let dueTime else { return nil }
        return (dueTime.hour ?? 0) * 60 + (dueTime.minute ?? 0)
    }
}
