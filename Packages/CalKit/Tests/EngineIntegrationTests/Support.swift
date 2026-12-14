import Foundation
import CalCore
@testable import CalData
@testable import CalEngine

/// Seoul, Fri 23 Jan 2026 09:28, Monday week start, English. Not UTC, so a floating/zone mix-up
/// shows up as hours.
let seoul = TimeZone(identifier: "Asia/Seoul")!
let clock: Clock = {
    var c = DateComponents(year: 2026, month: 1, day: 23, hour: 9, minute: 28)
    c.timeZone = seoul
    let now = Calendar(identifier: .gregorian).date(from: c)!
    return Clock.fixed(at: now, prefs: .preview, locale: Locale(identifier: "en_US"), timeZone: seoul)
}()
let cal = clock.calendar

func day(_ d: Int, month: Int = 1, year: Int = 2026) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: d))!
}

func at(_ d: Int, _ h: Int, _ m: Int = 0, month: Int = 1, year: Int = 2026) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: d, hour: h, minute: m))!
}

@MainActor
func makeStore(external: ExternalCalendarSource? = nil) -> LiveStore {
    let defaults = UserDefaults(suiteName: "EngineIntegrationTests-\(UUID().uuidString)")!
    return LiveStore(container: CalDataContainer.inMemory(), clock: clock, external: external, defaults: defaults)
}

/// The editor as the sheet drives it, on one occurrence.
@MainActor
func editor(_ event: CalEvent, store: any CalendarStore) -> EditorModel {
    EditorModel(request: .edit(event.itemID, occurrenceStart: event.start), store: store, clock: clock, prefs: .preview)
}

/// In-memory EventKit with EventKit's span rules: `.thisEvent` touches one occurrence,
/// `.futureEvents` that occurrence and every later one (from the first = the whole series).
/// A series is its concrete occurrences sharing one identifier (the fake doesn't expand rules).
@MainActor
final class SpanFakeCalendarSource: ExternalCalendarSource {
    var access: CalendarAccess = .fullAccess
    var onChange: (@MainActor () -> Void)?
    var cals: [ExternalCalendar] = [
        ExternalCalendar(id: "icloud", title: "Home", sourceTitle: "iCloud", colorHex: "#3478F6", isReadOnly: false),
        ExternalCalendar(id: "holidays", title: "Holidays", sourceTitle: "Subscribed", colorHex: "#34C759", isReadOnly: true),
    ]
    var items: [ExternalEvent] = []
    var updates: [(identifier: String, occurrenceStart: Date?, update: ExternalEventUpdate, span: ExternalSpan)] = []
    var deletes: [(identifier: String, occurrenceStart: Date?, span: ExternalSpan)] = []
    var creates: [ExternalEventUpdate] = []
    /// Every write, in order (`updates` + `deletes` + `creates`).
    var writes: Int { updates.count + deletes.count + creates.count }

    func requestFullAccess() async -> CalendarAccess { access }
    func calendars() -> [ExternalCalendar] { access.canRead ? cals : [] }

    func events(in interval: DateInterval) -> [ExternalEvent] {
        items.filter { $0.start < interval.end && $0.end > interval.start }
    }

    func event(identifier: String) -> ExternalEvent? {
        items.filter { $0.identifier == identifier }.min { $0.start < $1.start }
    }

    func event(sharedIdentifier: String) -> ExternalEvent? {
        items.filter { $0.sharedIdentifier == sharedIdentifier }.min { $0.start < $1.start }
    }

    /// The occurrences a write with `span` from `occurrenceStart` reaches.
    private func reached(_ identifier: String, _ occurrenceStart: Date?, _ span: ExternalSpan) -> [Int] {
        let series = items.indices.filter { items[$0].identifier == identifier }
        guard let first = series.map({ items[$0].start }).min() else { return [] }
        let target = occurrenceStart ?? first
        switch span {
        case .thisEvent: return series.filter { items[$0].start == target }
        case .futureEvents: return series.filter { items[$0].start >= target }
        }
    }

    @discardableResult
    func update(identifier: String, occurrenceStart: Date?, with update: ExternalEventUpdate, span: ExternalSpan) throws(ExternalCalendarError) -> String {
        let hit = reached(identifier, occurrenceStart, span)
        guard let anchor = hit.map({ items[$0] }).min(by: { $0.start < $1.start }) else { throw .notFound }
        if cals.first(where: { $0.id == anchor.calendarID })?.isReadOnly == true { throw .readOnly }
        updates.append((identifier, occurrenceStart, update, span))
        let shift = update.start.timeIntervalSince(anchor.start)
        let length = update.end.timeIntervalSince(update.start)
        let first = event(identifier: identifier)?.start
        // "This and following" from a later occurrence splits the series: the tail gets a new id.
        let newID = span == .futureEvents && occurrenceStart != nil && occurrenceStart != first ? identifier + "-tail" : identifier
        for i in hit {
            items[i].title = update.title
            items[i].start = items[i].start.addingTimeInterval(shift)
            items[i].end = items[i].start.addingTimeInterval(length)
            items[i].isAllDay = update.isAllDay
            if let v = update.alertOffsets { items[i].alertOffsets = v }
            if let v = update.location { items[i].location = v }
            if let v = update.place { items[i].place = v }
            if let v = update.notes { items[i].notes = v }
            if let v = update.url { items[i].url = v }
            if let v = update.timeZoneID { items[i].timeZoneID = v }
            if let v = update.availability { items[i].availability = v }
            if let v = update.recurrence, !items[i].hasUnsupportedRecurrence { items[i].recurrence = v }
            if span == .thisEvent { items[i].isDetached = true }
            items[i].identifier = newID
        }
        return newID
    }

    func create(_ event: ExternalEventUpdate, calendarID: String) throws(ExternalCalendarError) -> String {
        guard let calendar = cals.first(where: { $0.id == calendarID }) else { throw .notFound }
        if calendar.isReadOnly { throw .readOnly }
        creates.append(event)
        let id = "ek-new-\(creates.count)"
        items.append(ExternalEvent(
            identifier: id, calendarID: calendarID, title: event.title, start: event.start, end: event.end,
            isAllDay: event.isAllDay, alertOffsets: event.alertOffsets ?? [], recurrence: event.recurrence ?? nil,
            location: event.location ?? nil, place: event.place ?? nil, notes: event.notes ?? nil, url: event.url ?? nil,
            timeZoneID: event.timeZoneID ?? nil, availability: event.availability ?? nil,
            rules: event.rules, alarms: event.alarms
        ))
        return id
    }

    func delete(identifier: String, occurrenceStart: Date?, span: ExternalSpan) throws(ExternalCalendarError) {
        let hit = reached(identifier, occurrenceStart, span)
        guard let anchor = hit.first.map({ items[$0] }) else { throw .notFound }
        if cals.first(where: { $0.id == anchor.calendarID })?.isReadOnly == true { throw .readOnly }
        deletes.append((identifier, occurrenceStart, span))
        let gone = Set(hit)
        items = items.indices.filter { !gone.contains($0) }.map { items[$0] }
    }

    /// Weekly occurrences of one series, `count` of them from `start`.
    func addSeries(_ id: String, title: String, start: Date, minutes: Int = 60, weeks count: Int = 6,
                   recurrence: Recurrence? = Recurrence(.weekly), unsupported: Bool = false,
                   calendarID: String = "icloud", details: Bool = true) {
        for i in 0..<count {
            let s = cal.date(byAdding: .day, value: 7 * i, to: start)!
            items.append(ExternalEvent(
                identifier: id, calendarID: calendarID, title: title, start: s, end: s.addingTimeInterval(TimeInterval(minutes * 60)),
                recurrence: unsupported ? nil : recurrence, hasUnsupportedRecurrence: unsupported,
                isReadOnly: cals.first { $0.id == calendarID }?.isReadOnly ?? false, sharedIdentifier: "shared-\(id)",
                location: details ? "Room 4" : nil, notes: details ? "Bring the deck" : nil,
                url: details ? URL(string: "https://example.com/meet") : nil,
                timeZoneID: details ? "America/New_York" : nil, availability: details ? .busy : nil))
        }
    }

    /// An invitation from someone else: an organizer who isn't the user, and the user as attendee.
    func addInvitation(_ id: String, title: String, start: Date, weeks count: Int = 1) {
        addSeries(id, title: title, start: start, weeks: count, recurrence: count > 1 ? Recurrence(.weekly) : nil)
        let organizer = EventParticipant(name: "Mina", email: "mina@example.com", role: .chair)
        let me = EventParticipant(name: "Me", email: "me@example.com", status: .accepted, isCurrentUser: true)
        for i in items.indices where items[i].identifier == id {
            items[i].organizer = organizer
            items[i].attendees = [organizer, me]
        }
    }

    func occurrences(_ id: String) -> [ExternalEvent] {
        items.filter { $0.identifier == id }.sorted { $0.start < $1.start }
    }
}

extension EditorModel.SaveDecision: Equatable {
    public static func == (a: Self, b: Self) -> Bool {
        switch (a, b) {
        case (.askScope, .askScope), (.nothing, .nothing): true
        case let (.saved(x), .saved(y)): x?.id == y?.id
        default: false
        }
    }
}
