import Foundation
@testable import CalData
import CalCore

/// Fri 23 Jan 2026 09:28 UTC, Monday week start, English.
let clock = Clock.preview
let cal = clock.calendar

func day(_ d: Int, month: Int = 1, year: Int = 2026) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: d))!
}

func at(_ d: Int, _ h: Int, _ m: Int = 0, month: Int = 1, year: Int = 2026) -> Date {
    cal.date(from: DateComponents(year: year, month: month, day: d, hour: h, minute: m))!
}

@MainActor
func makeStore(external: ExternalCalendarSource? = nil) -> LiveStore {
    let defaults = UserDefaults(suiteName: "CalDataTests-\(UUID().uuidString)")!
    return LiveStore(container: CalDataContainer.inMemory(), clock: clock, external: external, defaults: defaults)
}

/// In-memory EventKit stand-in that records what the store asked for. It models what EventKit
/// does with spans, so a whole-series outcome is visible:
/// - `items` are concrete occurrences (the fake doesn't expand rules); occurrences of one series
///   share an identifier;
/// - delete: `.thisEvent` removes one occurrence; `.futureEvents` removes it and every later one
///   (from the first: the whole series), keeping what it cut so restoring the rules brings it back;
/// - update: `.thisEvent` changes one occurrence (detached); `.futureEvents` from the first
///   occurrence (or nil) changes every occurrence, from a later one splits the series: the
///   changed part gets a new identifier, as EventKit does.
@MainActor
final class FakeCalendarSource: ExternalCalendarSource {
    var access: CalendarAccess = .fullAccess
    var onChange: (@MainActor () -> Void)?
    var cals: [ExternalCalendar] = [
        ExternalCalendar(id: "work-cal", title: "Work", sourceTitle: "iCloud", colorHex: "#3478F6", isReadOnly: false),
        ExternalCalendar(id: "holidays", title: "Holidays", sourceTitle: "Subscribed", colorHex: "#34C759", isReadOnly: true),
    ]
    /// Concrete occurrences (the fake doesn't expand rules).
    var items: [ExternalEvent] = []
    var failNextWrite = false
    var updates: [(identifier: String, occurrenceStart: Date?, update: ExternalEventUpdate, span: ExternalSpan)] = []
    var deletes: [(identifier: String, occurrenceStart: Date?, span: ExternalSpan)] = []
    var creates: [(update: ExternalEventUpdate, calendarID: String, identifier: String)] = []
    /// Occurrences a "this and following" delete cut, by series, with the rules before the cut.
    private var cut: [String: (items: [ExternalEvent], rules: [ExternalRule])] = [:]
    private var made = 0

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

    /// Occurrences of a series, first first.
    func series(_ identifier: String) -> [ExternalEvent] {
        items.filter { $0.identifier == identifier }.sorted { $0.start < $1.start }
    }

    private func write(_ update: ExternalEventUpdate, to e: inout ExternalEvent, moveTimes: Bool) {
        e.title = update.title
        if moveTimes {
            e.start = update.start
            e.end = update.end
            e.isAllDay = update.isAllDay
        }
        if let v = update.location { e.location = v }
        if let v = update.place { e.place = v }
        if let v = update.notes { e.notes = v }
        if let v = update.url { e.url = v }
        if let v = update.timeZoneID { e.timeZoneID = v }
        if let v = update.availability { e.availability = v }
        if let v = update.alarms {
            e.alarms = v
            e.alertOffsets = v.filter(\.isRelative).map(\.offset).sorted()
        } else if let v = update.alertOffsets {
            e.alarms = e.alarms.filter { !$0.isRelative } + v.map { ExternalAlarm(offset: $0) }
            e.alertOffsets = v.sorted()
        }
        if let v = update.rules {
            e.rules = v
        } else if let v = update.recurrence, !e.hasUnsupportedRecurrence {
            e.recurrence = v
            e.rules = v.map { [ExternalRule($0)] } ?? []
        }
    }

    @discardableResult
    func update(identifier: String, occurrenceStart: Date?, with update: ExternalEventUpdate, span: ExternalSpan) throws(ExternalCalendarError) -> String {
        if failNextWrite { failNextWrite = false; throw .saveFailed("boom") }
        updates.append((identifier, occurrenceStart, update, span))
        let all = series(identifier)
        guard let first = all.first else { throw .notFound }
        let target = occurrenceStart.flatMap { s in all.first { $0.start == s } } ?? (occurrenceStart == nil ? first : nil)
        guard let target else { throw .notFound }
        if span == .thisEvent {
            let i = items.firstIndex(of: target)!
            write(update, to: &items[i], moveTimes: true)
            items[i].isDetached = all.count > 1
            return identifier
        }
        // Every occurrence from `target` on moves by the target's change.
        let delta = update.start.timeIntervalSince(target.start)
        let length = update.end.timeIntervalSince(update.start)
        let splits = target.start > first.start
        made += 1
        let newID = splits ? "\(identifier)-split-\(made)" : identifier
        if splits {
            // EventKit ends the original series before `target` (an UNTIL on its rule): restoring
            // the original rules (after deleting the split-off part) brings those occurrences back.
            cut[identifier] = (items.filter { $0.identifier == identifier && $0.start >= target.start }, first.rules)
        }
        for i in items.indices where items[i].identifier == identifier && items[i].start >= target.start {
            let start = items[i].isDetached ? items[i].start : items[i].start.addingTimeInterval(delta)
            var u = update
            u.start = start
            u.end = items[i].isDetached ? items[i].end : start.addingTimeInterval(length)
            write(u, to: &items[i], moveTimes: true)
            items[i].identifier = newID
        }
        if let rules = update.rules, let removed = cut[identifier], rules == removed.rules {
            // The rules as they were before a cut: the cut occurrences come back.
            items += removed.items
            cut[identifier] = nil
        }
        return newID
    }

    func create(_ event: ExternalEventUpdate, calendarID: String) throws(ExternalCalendarError) -> String {
        guard let calendar = cals.first(where: { $0.id == calendarID }) else { throw .notFound }
        if calendar.isReadOnly { throw .readOnly }
        if failNextWrite { failNextWrite = false; throw .saveFailed("boom") }
        made += 1
        let id = "ek-new-\(made)"
        let alarms = event.alarms ?? (event.alertOffsets ?? []).map { ExternalAlarm(offset: $0) }
        items.append(ExternalEvent(
            identifier: id, calendarID: calendarID, title: event.title, start: event.start, end: event.end,
            isAllDay: event.isAllDay, alertOffsets: alarms.filter(\.isRelative).map(\.offset).sorted(),
            recurrence: event.recurrence ?? nil, sharedIdentifier: "shared-\(id)",
            location: event.location ?? nil, place: event.place ?? nil, notes: event.notes ?? nil, url: event.url ?? nil,
            timeZoneID: event.timeZoneID ?? nil, availability: event.availability ?? nil,
            rules: event.rules, alarms: alarms
        ))
        creates.append((event, calendarID, id))
        return id
    }

    func delete(identifier: String, occurrenceStart: Date?, span: ExternalSpan) throws(ExternalCalendarError) {
        if failNextWrite { failNextWrite = false; throw .saveFailed("boom") }
        deletes.append((identifier, occurrenceStart, span))
        let all = series(identifier)
        guard let first = all.first else { throw .notFound }
        let from = occurrenceStart ?? first.start
        guard all.contains(where: { $0.start == from }) else { throw .notFound }
        if span == .thisEvent {
            items.removeAll { $0.identifier == identifier && $0.start == from }
        } else {
            let removed = items.filter { $0.identifier == identifier && $0.start >= from }
            items.removeAll { $0.identifier == identifier && $0.start >= from }
            if from > first.start { cut[identifier] = (removed, first.rules) }
        }
    }
}

/// Dictionary-backed iCloud key-value store.
@MainActor
final class FakeKVS: CloudKeyValueStore {
    var values: [String: Any] = [:]
    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
    func removeObject(forKey key: String) { values[key] = nil }
    func synchronize() -> Bool { true }
}
