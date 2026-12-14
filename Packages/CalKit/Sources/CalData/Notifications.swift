import Foundation
import UserNotifications
import CalCore

/// One local notification to schedule.
public struct PlannedAlert: Hashable, Sendable, Identifiable {
    public enum Kind: String, Hashable, Sendable { case event, task, summary }

    /// Stable identifier, so re-planning only adds/removes what changed.
    public var id: String
    public var kind: Kind
    public var fireDate: Date
    public var title: String
    public var body: String
    /// ItemID of the event/task, for deep links (`userInfo["item"]`): "event:<uuid>@<epoch>" (the
    /// occurrence's start in seconds since 1970, so a tap opens that occurrence, RL-1) / "task:<uuid>".
    public var itemLink: String?
    /// The start of the occurrence an event alert is for (`userInfo["occurrenceStart"]`, seconds
    /// since 1970), so a tap can open that occurrence of a series, not its first one.
    public var occurrenceStart: Date?
    /// The event is all-day (a floating day, like EventKit's).
    public var isAllDay = false

    public init(id: String, kind: Kind, fireDate: Date, title: String, body: String, itemLink: String? = nil,
                occurrenceStart: Date? = nil, isAllDay: Bool = false) {
        self.id = id
        self.kind = kind
        self.fireDate = fireDate
        self.title = title
        self.body = body
        self.itemLink = itemLink
        self.occurrenceStart = occurrenceStart
        self.isAllDay = isAllDay
    }

    /// Fires at the same wall-clock time in whatever zone the phone is in (a task due at 9:00,
    /// the 7:30 summary, the alert of an all-day event, which is a floating day: "the day before
    /// at 9:00" is 9:00 wherever the phone is, DS-18). Timed event alerts are absolute: a 10:00
    /// Seoul meeting's alert fires at 9:45 Seoul time even after a flight.
    public var isFloating: Bool { kind != .event || isAllDay }
}

/// Pure planning: which alerts should exist now. iOS keeps at most 64 pending requests, so the
/// planner returns the soonest `limit` in a horizon and the scheduler re-plans on every change.
public enum NotificationPlanner {
    public static let summaryMinutes = 7 * 60 + 30

    /// - Parameters:
    ///   - events: occurrences in the horizon. External (EventKit) events are skipped:
    ///     the system Calendar already fires their alarms.
    ///   - tasksOn / eventsOn: day lookups for the morning summary.
    public static func plan(
        events: [CalEvent],
        tasks: [CalTask],
        now: Date,
        horizonDays: Int = 14,
        clock: Clock,
        prefs: Prefs,
        eventsOn: (Date) -> [CalEvent],
        tasksOn: (Date) -> [CalTask],
        overdueCount: (Date) -> Int = { _ in 0 },
        limit: Int = 60
    ) -> [PlannedAlert] {
        // Settings › Notifications off: nothing (the scheduler then clears what's pending).
        guard prefs.notifications else { return [] }
        let cal = clock.calendar
        let fmt = clock.format
        let l = Localizer(locale: clock.locale, bundle: .module, table: "Data")
        let horizonEnd = cal.date(byAdding: .day, value: horizonDays, to: cal.startOfDay(for: now))!
        var out: [PlannedAlert] = []

        for e in events where e.externalIdentifier == nil {
            let when = e.isAllDay ? l("All day") : fmt.timeRange(e.start, e.end)
            for offset in Set(e.alertOffsets) {
                let fire = e.start.addingTimeInterval(-offset)
                guard fire > now, fire < horizonEnd else { continue }
                let lead = offset == 0 ? "" : (fmt.alertLabel(offset, isTask: false, isAllDay: e.isAllDay) + " · ")
                out.append(PlannedAlert(
                    id: "event.\(e.id.uuidString).\(Int(e.start.timeIntervalSince1970)).\(Int(offset))",
                    kind: .event, fireDate: fire, title: e.title, body: lead + when,
                    itemLink: "event:\(e.id.uuidString)@\(Int(e.start.timeIntervalSince1970))", occurrenceStart: e.start, isAllDay: e.isAllDay
                ))
            }
        }

        for t in tasks where !t.isDone {
            guard let offset = t.alertOffset, let due = t.dueDate(in: cal) else { continue }
            let fire = due.addingTimeInterval(-offset)
            guard fire > now, fire < horizonEnd else { continue }
            let time = fmt.time(due)
            out.append(PlannedAlert(
                id: "task.\(t.id.uuidString).\(Int(due.timeIntervalSince1970)).\(Int(offset))",
                kind: .task, fireDate: fire, title: t.title, body: l("Due at %@", time),
                itemLink: "task:\(t.id.uuidString)"
            ))
        }

        // The morning summary comes with notifications (Settings › Notifications), no switch of its own.
        for i in 0..<min(horizonDays, 7) {
            let day = cal.date(byAdding: .day, value: i, to: cal.startOfDay(for: now))!
            let fire = clock.date(on: day, minutes: summaryMinutes)
            guard fire > now else { continue }
            let dayEvents = eventsOn(day)
            let openTasks = tasksOn(day).filter { !$0.isDone }
            out.append(PlannedAlert(
                id: "summary.\(Int(day.timeIntervalSince1970))", kind: .summary, fireDate: fire,
                // No name, like the Today headline.
                title: fmt.greeting(.morning, name: nil),
                body: summaryBody(events: dayEvents, tasks: openTasks, overdue: overdueCount(day), clock: clock),
                itemLink: nil
            ))
        }

        return Array(out.sorted { $0.fireDate == $1.fireDate ? $0.id < $1.id : $0.fireDate < $1.fireDate }.prefix(limit))
    }

    /// "3 events and 2 tasks today. First up: Standup at 9:00." / "오늘 일정 3개, 할 일 2개. 첫 일정: 9:00 Standup"
    /// Sentences from the `Data` table (`summary.*`), joined with a space.
    public static func summaryBody(events: [CalEvent], tasks: [CalTask], overdue: Int, clock: Clock) -> String {
        let fmt = clock.format
        let l = Localizer(locale: clock.locale, bundle: .module, table: "Data")
        guard !events.isEmpty || !tasks.isEmpty || overdue > 0 else { return l("summary.empty") }
        let ev = fmt.count(events.count, .event), tk = fmt.count(tasks.count, .task)
        var text = switch (events.isEmpty, tasks.isEmpty) {
        case (false, false): l("summary.both", ev, tk)
        case (false, true): l("summary.one", ev)
        case (true, false): l("summary.one", tk)
        case (true, true): ""
        }
        if let first = events.first(where: { !$0.isAllDay }) {
            text += l("summary.firstUp", first.title, fmt.time(first.start))
        }
        if overdue > 0 {
            text += l("summary.overdue", overdue)
        }
        return text.trimmingCharacters(in: .whitespaces)
    }
}

/// Keeps `UNUserNotificationCenter` in step with the plan. Asks for permission only when an
/// alert is first needed (`mayAsk` from a save with an alert) or from Settings › Notifications. The
/// morning summary never asks by itself: it's scheduled whenever permission is granted and the
/// Settings switch is on.
@MainActor
public final class NotificationScheduler {
    public let center: UNUserNotificationCenter
    public var horizonDays = 14
    private static let prefix = ["event.", "task.", "summary."]

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    /// Current permission state, for Settings.
    public func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Shows the system prompt if it was never shown. Returns whether alerts may be delivered.
    @discardableResult
    public func requestAuthorization() async -> Bool {
        switch await authorizationStatus() {
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    func reschedule(from store: LiveStore, prefs: Prefs, clock: Clock, mayAsk: Bool) async {
        let signpost = CalLog.notificationSignposts.beginInterval("reschedule")
        let started = ContinuousClock.now
        defer { CalLog.notificationSignposts.endInterval("reschedule", signpost) }
        let now = clock.now()
        let horizon = DateInterval(start: clock.startOfDay(now), end: clock.day(now, plus: horizonDays))
        let plan = NotificationPlanner.plan(
            events: store.events(in: horizon), tasks: store.tasks, now: now, horizonDays: horizonDays,
            clock: clock, prefs: prefs,
            eventsOn: { store.events(on: $0) }, tasksOn: { store.tasks(on: $0) },
            overdueCount: { store.overdueTasks(today: $0).count }
        )
        let wantsUserAlerts = plan.contains { $0.kind != .summary }
        var status = await authorizationStatus()
        if status == .notDetermined, mayAsk, wantsUserAlerts, prefs.notifications {
            _ = await requestAuthorization()
            status = await authorizationStatus()
        }
        guard status == .authorized || status == .provisional || status == .ephemeral, !Task.isCancelled else {
            CalLog.notifications.debug("reschedule skipped: authorization \(status.rawValue, privacy: .public), cancelled \(Task.isCancelled, privacy: .public)")
            return
        }
        let result = await apply(plan, calendar: clock.calendar)
        CalLog.notifications.info("reschedule: \(plan.count, privacy: .public) planned, \(result.added, privacy: .public) added, \(result.removed, privacy: .public) removed, \(result.pending, privacy: .public) pending, \(result.failed, privacy: .public) failed, \(CalLog.ms(since: started), privacy: .public) ms")
        for code in result.errors { CalLog.notifications.error("reschedule add failed: \(code, privacy: .public)") }
    }

    struct ApplyResult {
        var added = 0, removed = 0, pending = 0, failed = 0
        var errors: [String] = []
    }

    private static let gmt: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "GMT")!
        return c
    }()

    /// What makes two requests the same: text and whether the trigger is absolute.
    private static func signature(title: String, body: String, absolute: Bool) -> String {
        title + "|" + body + (absolute ? "|abs" : "|float")
    }

    /// The trigger for `alert`: floating date parts in `calendar`, or absolute (GMT parts with
    /// their time zone set, so a time-zone change doesn't move it).
    static func trigger(for alert: PlannedAlert, calendar: Calendar) -> UNCalendarNotificationTrigger {
        let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        var parts: DateComponents
        if alert.isFloating {
            parts = calendar.dateComponents(fields, from: alert.fireDate)
        } else {
            parts = gmt.dateComponents(fields, from: alert.fireDate)
            parts.timeZone = gmt.timeZone
        }
        return UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
    }

    /// Adds missing requests and removes stale ones (only ours, by id prefix). Stops early if
    /// its task is cancelled (Delete account), taking back what it added.
    @discardableResult
    func apply(_ plan: [PlannedAlert], calendar: Calendar) async -> ApplyResult {
        var result = ApplyResult()
        // id -> signature of what's pending now (ours only, by id prefix).
        let pending: [String: String] = Dictionary(
            await center.pendingNotificationRequests()
                .filter { r in Self.prefix.contains { r.identifier.hasPrefix($0) } }
                .map { r in
                    let absolute = (r.trigger as? UNCalendarNotificationTrigger)?.dateComponents.timeZone != nil
                    return (r.identifier, Self.signature(title: r.content.title, body: r.content.body, absolute: absolute))
                },
            uniquingKeysWith: { a, _ in a }
        )
        guard !Task.isCancelled else { return result }
        let wanted = Dictionary(plan.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let stale = pending.keys.filter { wanted[$0] == nil }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: Array(stale)) }
        result.removed = stale.count
        // New ones, and ones whose text or trigger kind changed (same id replaces).
        var added: [String] = []
        for alert in plan where pending[alert.id] != Self.signature(title: alert.title, body: alert.body, absolute: !alert.isFloating) {
            if Task.isCancelled {
                center.removePendingNotificationRequests(withIdentifiers: added)
                return result
            }
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default
            content.threadIdentifier = alert.kind.rawValue
            var info: [String: Any] = [:]
            if let link = alert.itemLink { info["item"] = link }
            if let start = alert.occurrenceStart { info["occurrenceStart"] = start.timeIntervalSince1970 }
            if !info.isEmpty { content.userInfo = info }
            if alert.kind == .summary { content.interruptionLevel = .passive }
            let trigger = Self.trigger(for: alert, calendar: calendar)
            do {
                try await center.add(UNNotificationRequest(identifier: alert.id, content: content, trigger: trigger))
                added.append(alert.id)
            } catch {
                result.failed += 1
                if result.errors.count < 3 { result.errors.append(CalLog.code(error)) }
            }
        }
        if Task.isCancelled { center.removePendingNotificationRequests(withIdentifiers: added); return result }
        result.added = added.count
        result.pending = pending.count - stale.count + plan.count { pending[$0.id] == nil }
        return result
    }

    /// Removes every pending notification this app scheduled.
    public func removeAll() {
        center.removeAllPendingNotificationRequests()
    }

    /// Clears Cal's notifications from Notification Center (Delete account).
    public func removeAllDelivered() {
        center.removeAllDeliveredNotifications()
    }
}
