import Foundation
import Observation
import SwiftData
import CoreData
import CryptoKit
import CalCore

/// The production `CalendarStore`: app-owned events, tasks and categories in SwiftData (synced
/// through CloudKit when the container is), merged with EventKit events.
///
/// - Reads are synchronous and served from memory (EventKit months are fetched on first use and
///   cached until the calendar database changes).
/// - Writes go to SwiftData / EventKit first; memory changes only after they succeed. A failed
///   write rolls back, sets `lastError` and calls `onError`.
/// - Recurring app-owned series are expanded in `events(in:)`; occurrences carry the series id.
@MainActor
@Observable
public final class LiveStore: CalendarStore {
    // MARK: Observable state

    public private(set) var categories: [CalCategory] = [] {
        didSet { invalidateReads() }
    }
    public private(set) var tasks: [CalTask] = [] {
        didSet { tasksByDay = nil }
    }
    /// App-owned events (series masters, not expanded).
    public private(set) var appEvents: [CalEvent] = []
    public private(set) var calendarAccess: CalendarAccess = .notDetermined {
        didSet { invalidateReads() }
    }
    /// Their colours pick the category of events without one.
    public private(set) var externalCalendars: [ExternalCalendar] = [] {
        didSet { invalidateReads() }
    }
    /// Calendars the user switched off in Settings. Device-local (EventKit ids differ per device).
    public var hiddenCalendarIDs: Set<String> {
        didSet {
            defaults.set(Array(hiddenCalendarIDs), forKey: Keys.hiddenCalendars)
            externalRevision += 1
            scheduleSnapshot()
        }
    }
    /// EventKit calendar that new events go to; nil = Cal's own store. Device-local.
    /// Used only while it exists, is writable and access is full; otherwise new events stay in Cal.
    public var defaultCalendarID: String? {
        didSet { defaults.set(defaultCalendarID, forKey: Keys.defaultCalendar) }
    }
    /// The last write failure; cleared by `clearError()`.
    public private(set) var lastError: DataError?
    /// Undo for the last scoped series edit/delete (restores excluded days and split-off events too).
    public private(set) var lastSeriesUndo: SeriesUndo?

    /// Day boundaries and "now". The app replaces it when prefs change.
    /// The app assigns a fresh clock on every foreground; only a different calendar, locale or
    /// 12/24 h choice drops the read caches (DS-19).
    public var clock: Clock {
        didSet {
            let changed = Self.clockSignature(oldValue) != Self.clockSignature(clock)
            if changed {
                tasksByDay = nil
                eventIndex = nil // month boundaries and series expansion depend on the calendar
                invalidateReads()
            }
            // Date-only values are floating days, held as local midnights: a new time zone needs
            // them moved to the new zone's midnights, so a task due Tuesday stays on Tuesday.
            if clock.calendar.timeZone.identifier != localizedZoneID { relabelDays() }
            if changed { refreshNotifications(mayAsk: false) } else { scheduleSnapshot() } // a new day, maybe
        }
    }

    /// What reads and formatting depend on in a clock.
    static func clockSignature(_ c: Clock) -> String {
        let cal = c.calendar
        return "\(cal.identifier)|\(cal.timeZone.identifier)|\(cal.firstWeekday)|\(cal.minimumDaysInFirstWeek)|\(c.locale.identifier)|\(c.hour24)"
    }

    // MARK: Hooks

    /// Called after every failed write (already rolled back). Show a toast.
    @ObservationIgnored public var onError: (@MainActor (DataError) -> Void)?
    /// Notification scheduling; refreshed (debounced) after every change.
    @ObservationIgnored public var notifications: NotificationScheduler? {
        didSet { refreshNotifications(mayAsk: false) }
    }
    /// Where to keep the read-only snapshot for extensions (`CalSharedContainer.directory()`);
    /// nil = none. Rewritten about a second after changes settle.
    @ObservationIgnored public var snapshotDirectory: URL? {
        didSet { scheduleSnapshot() }
    }
    /// How many days the shared snapshot covers.
    @ObservationIgnored public var snapshotDays = 14
    @ObservationIgnored var snapshotTask: Task<Void, Never>?
    @ObservationIgnored var lastSnapshot: UpcomingSnapshot?
    /// Current prefs for notifications (morning summary). The app points it at its `PrefsStore`.
    @ObservationIgnored public var prefs: @MainActor () -> Prefs = { Prefs() }

    // MARK: Private

    @ObservationIgnored public let container: ModelContainer
    @ObservationIgnored let context: ModelContext
    @ObservationIgnored let external: ExternalCalendarSource?
    @ObservationIgnored private let defaults: UserDefaults
    /// App-owned events by id. Change it through `updateStored` (or `adopt`), which keep the read
    /// index and `appEvents` in step.
    @ObservationIgnored private(set) var stored: [UUID: StoredEvent] = [:]
    /// Lookup structures so day/month reads stay fast with thousands of items. Built lazily,
    /// then updated in place by writes.
    @ObservationIgnored private var eventIndex: EventIndex?
    @ObservationIgnored private var tasksByDay: [Date: [CalTask]]?
    /// Finished answers of `events(in:)` by interval; cleared by anything that could change one.
    @ObservationIgnored private var rangeCache: [DateInterval: [CalEvent]] = [:]
    /// `stableID(for:)` results (a SHA-256 each).
    @ObservationIgnored private var stableIDs: [String: UUID] = [:]
    private var metas: [String: ExternalMetaValue] = [:] {
        didSet { invalidateReads() }
    }
    private var externalRevision = 0 {
        didSet { invalidateReads() }
    }
    @ObservationIgnored private var externalMonths: [Date: [ExternalEvent]] = [:]
    @ObservationIgnored private var externalIDs: [UUID: String] = [:]
    /// Meta key → `calendarItemIdentifier`, for events seen so far.
    @ObservationIgnored private var metaLocalIDs: [String: String] = [:]
    @ObservationIgnored private var reloadTask: Task<Void, Never>?
    /// A background read was asked for since the last one started.
    @ObservationIgnored private var reloadRequested = false
    /// Bumped by every local write, so a background read that raced with one is thrown away.
    @ObservationIgnored var writeGeneration = 0
    @ObservationIgnored private var notifyTask: Task<Void, Never>?
    /// Reschedule requests so far; the worker runs again if one arrives while it works.
    @ObservationIgnored private var notifyRequests = 0
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// The time zone the in-memory date-only values were made for.
    @ObservationIgnored private var localizedZoneID = ""
    /// Account-wide flags (iCloud key-value storage): seeding, deleted built-ins, Delete account.
    @ObservationIgnored private let accountFlags: CloudKeyValueStore?
    /// Whether the store syncs with iCloud (then an already-seeded account waits for its import).
    @ObservationIgnored private let syncsWithICloud: Bool
    /// For each app-owned event, the state before its last edit or delete. Saving that value
    /// back is an undo and restores it exactly (day, excluded days, split-off events, and Cal's
    /// own store rather than the default EventKit calendar).
    @ObservationIgnored private var undoable: [UUID: [SeriesUndo]] = [:]
    /// The same for EventKit events, by Cal's id of the event.
    @ObservationIgnored private var externalUndo: [UUID: [ExternalUndo]] = [:]
    /// EventKit identifier → Cal id, for events re-created by an undo (or created by Cal): they
    /// keep the id the rest of the app already holds.
    @ObservationIgnored private var aliases: [String: UUID] = [:]

    enum Keys {
        static let hiddenCalendars = "cal.hiddenCalendarIDs"
        static let defaultCalendar = "cal.defaultCalendarID"
        static let notificationsPaused = "cal.notificationsPausedAfterDelete"
    }

    /// - Parameters:
    ///   - container: from `CalDataContainer.makeBest()` (or `.inMemory()` in tests).
    ///   - external: `EventKitSource()` in the app; nil or a fake in tests.
    public init(
        container: ModelContainer,
        clock: Clock = .live(),
        external: ExternalCalendarSource? = nil,
        defaults: UserDefaults = .standard,
        accountFlags: CloudKeyValueStore? = nil,
        syncsWithICloud: Bool = false,
        initialSnapshot: StoreSnapshot? = nil
    ) {
        self.accountFlags = accountFlags
        self.syncsWithICloud = syncsWithICloud
        self.notificationsPaused = defaults.bool(forKey: Keys.notificationsPaused)
        self.container = container
        self.context = container.mainContext
        self.context.autosaveEnabled = false
        self.clock = clock
        self.external = external
        self.defaults = defaults
        self.hiddenCalendarIDs = Set(defaults.stringArray(forKey: Keys.hiddenCalendars) ?? [])
        self.defaultCalendarID = defaults.string(forKey: Keys.defaultCalendar)
        self.calendarAccess = external?.access ?? .notDetermined
        if let initialSnapshot, initialSnapshot.zoneID == clock.calendar.timeZone.identifier {
            // Read off the main actor by `CalDataStack.make`.
            adopt(initialSnapshot)
            refreshNotifications(mayAsk: false)
        } else {
            reload()
        }
        refreshExternal()
        external?.onChange = { [weak self] in self?.refreshExternal() }
        // CloudKit imports land in the store from a background context.
        observers.append(NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleReload() }
        })
    }

    isolated deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        reloadTask?.cancel()
        notifyTask?.cancel()
        snapshotTask?.cancel()
    }

    // MARK: - Loading

    /// Re-reads everything from SwiftData (dedupes CloudKit duplicates, seeds default categories).
    public func reload() {
        writeGeneration += 1 // a background read already under way is older than this one
        let signpost = CalLog.syncSignposts.beginInterval("reload")
        let started = ContinuousClock.now
        let snapshot = Self.snapshot(from: context, options: readOptions)
        let changed = adopt(snapshot)
        CalLog.syncSignposts.endInterval("reload", signpost)
        CalLog.sync.debug("reload (main): \(snapshot.stored.count, privacy: .public) events, \(snapshot.tasks.count, privacy: .public) tasks, changed \(changed, privacy: .public), \(CalLog.ms(since: started), privacy: .public) ms")
        refreshNotifications(mayAsk: false)
    }

    /// Re-reads the store in the background (another device's change, an account flag).
    public func refreshFromStore() { scheduleReload() }

    /// What a read needs besides the database, as of now.
    var readOptions: ReadOptions {
        ReadOptions(
            calendar: clock.calendar,
            seedCategories: !(syncsWithICloud && (accountFlags?.object(forKey: AccountFlagKey.categoriesSeeded) as? Bool ?? false)),
            skippedBuiltIns: Set(accountFlags?.object(forKey: AccountFlagKey.deletedBuiltIns) as? [String] ?? []),
            purgeBefore: accountFlags?.object(forKey: AccountFlagKey.accountDeletedAt) as? Date
        )
    }

    /// Takes a fresh read of the store, changing only what differs, so views that show unchanged
    /// data aren't invalidated. Returns whether anything changed.
    @discardableResult
    private func adopt(_ snapshot: StoreSnapshot) -> Bool {
        localizedZoneID = snapshot.zoneID
        if snapshot.didSeed { accountFlags?.set(true, forKey: AccountFlagKey.categoriesSeeded) }
        var changed = false
        if categories != snapshot.categories {
            categories = snapshot.categories
            changed = true
        }
        if stored != snapshot.stored {
            stored = snapshot.stored
            eventIndex = nil
            appEvents = snapshot.stored.values.map(\.event).sorted(by: CalSort.events)
            invalidateReads()
            changed = true
        }
        if tasks.count != snapshot.tasks.count || Self.byID(tasks) != Self.byID(snapshot.tasks) {
            tasks = snapshot.tasks
            changed = true
        }
        if metas != snapshot.metas {
            metas = snapshot.metas
            changed = true
        }
        return changed
    }

    private static func byID(_ tasks: [CalTask]) -> [UUID: CalTask] {
        Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// Everything app-owned, read from `context` (saved if the read changed anything):
    /// - drops what a Delete account on any device left behind (`purgeBefore`);
    /// - drops this device's untouched seed of a built-in category deleted on another device;
    /// - seeds the built-ins once per account (`seedCategories`), skipping deleted ones;
    /// - removes CloudKit duplicates.
    /// With no categories at all (an iCloud account seeded elsewhere, before its first import),
    /// the built-ins are shown without being saved.
    nonisolated static func snapshot(from context: ModelContext, options: ReadOptions) -> StoreSnapshot {
        var categoryRecords = (try? context.fetch(FetchDescriptor<CategoryRecord>())) ?? []
        var eventRecords = (try? context.fetch(FetchDescriptor<EventRecord>())) ?? []
        var taskRecords = (try? context.fetch(FetchDescriptor<TaskRecord>())) ?? []
        var metaRecords = (try? context.fetch(FetchDescriptor<ExternalMetaRecord>())) ?? []

        if let cutoff = options.purgeBefore {
            // Records last changed before the account was deleted belong to the deleted account,
            // wherever they come from (an import that raced the erase, a device that was offline).
            func purge<R: PersistentModel>(_ records: inout [R], _ old: (R) -> Bool) {
                records.removeAll { r in
                    guard old(r) else { return false }
                    context.delete(r)
                    return true
                }
            }
            purge(&eventRecords) { $0.modifiedAt < cutoff }
            purge(&taskRecords) { $0.modifiedAt < cutoff }
            purge(&metaRecords) { $0.modifiedAt < cutoff }
            // Untouched seeds (`.distantPast`) are the same for every account: keep them.
            purge(&categoryRecords) { $0.modifiedAt > .distantPast && $0.modifiedAt < cutoff }
        }
        if !options.skippedBuiltIns.isEmpty {
            categoryRecords.removeAll { r in
                guard options.skippedBuiltIns.contains(r.id), r.modifiedAt == .distantPast else { return false }
                context.delete(r)
                return true
            }
        }
        var didSeed = false
        if categoryRecords.isEmpty, options.seedCategories {
            for c in CalCategory.defaults where !options.skippedBuiltIns.contains(c.id) {
                let r = CategoryRecord(id: c.id)
                r.apply(c, now: .distantPast)
                context.insert(r)
                categoryRecords.append(r)
                didSeed = true
            }
        }
        // Timed series written before series kept their own zone (or by an older app version on
        // another device): their days were the device's, so that zone becomes theirs (DS-2).
        // `modifiedAt` stays, so the stamp never wins over a real edit made elsewhere.
        for r in eventRecords where !r.isAllDay && r.recurrenceFrequency != nil && r.timeZoneID == nil {
            r.timeZoneID = options.calendar.timeZone.identifier
        }
        categoryRecords = dedupe(categoryRecords, key: \.id, modified: \.modifiedAt, fingerprint: Fingerprint.category, in: context)
        eventRecords = dedupe(eventRecords, key: \.id, modified: \.modifiedAt, fingerprint: Fingerprint.event, in: context)
        taskRecords = dedupe(taskRecords, key: \.id, modified: \.modifiedAt, fingerprint: Fingerprint.task, in: context)
        metaRecords = dedupe(metaRecords, key: \.externalIdentifier, modified: \.modifiedAt, fingerprint: Fingerprint.meta, in: context)
        if context.hasChanges { try? context.save() }

        var categories: [CalCategory] = categoryRecords.map(\.value)
        categories.sort { (a: CalCategory, b: CalCategory) -> Bool in a.order == b.order ? a.id < b.id : a.order < b.order }
        if categories.isEmpty {
            let kept = CalCategory.defaults.filter { !options.skippedBuiltIns.contains($0.id) }
            categories = kept.isEmpty ? CalCategory.defaults : kept
        }
        let cal = options.calendar
        return StoreSnapshot(
            categories: categories,
            stored: Dictionary(eventRecords.map { ($0.id, $0.stored(calendar: cal)) }, uniquingKeysWith: { a, _ in a }),
            tasks: taskRecords.map { $0.value(calendar: cal) },
            metas: Dictionary(metaRecords.map { ($0.externalIdentifier, ExternalMetaValue($0)) }, uniquingKeysWith: { a, _ in a }),
            zoneID: cal.timeZone.identifier,
            didSeed: didSeed
        )
    }

    /// CloudKit imports (and Cal's own saves, which post the same notification): read on a
    /// background thread with its own context, then adopt only the differences. Requests are
    /// coalesced (a steady stream of import batches still gets read every ~300 ms rather than
    /// postponed), and a read that overlapped a local write or a time-zone change is redone.
    private func scheduleReload() {
        reloadRequested = true
        guard reloadTask == nil else { return }
        reloadTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled, let self else { return }
                guard self.reloadRequested else { break }
                self.reloadRequested = false
                let generation = self.writeGeneration
                let container = self.container
                let options = self.readOptions
                let started = ContinuousClock.now
                // Not a `@ModelActor`: one made on the main actor runs its work on the main thread.
                let snapshot = await Task.detached(priority: .utility) {
                    let signpost = CalLog.syncSignposts.beginInterval("reload")
                    defer { CalLog.syncSignposts.endInterval("reload", signpost) }
                    return Self.snapshot(from: ModelContext(container), options: options)
                }.value
                CalLog.sync.debug("reload (background): \(snapshot.stored.count, privacy: .public) events, \(snapshot.tasks.count, privacy: .public) tasks, \(CalLog.ms(since: started), privacy: .public) ms")
                guard !Task.isCancelled else { return }
                guard generation == self.writeGeneration, snapshot.zoneID == self.clock.calendar.timeZone.identifier else {
                    self.reloadRequested = true
                    continue
                }
                if self.adopt(snapshot) { self.refreshNotifications(mayAsk: false) }
            }
            self?.reloadTask = nil
        }
    }

    /// Keeps the newest record per key, deleting the rest (CloudKit can't enforce uniqueness).
    /// Deterministic, so every device keeps the same record whatever order it fetched them in:
    /// - the newest `modifiedAt` wins (last writer wins, per record: the schema has no per-field
    ///   clocks, so merging fields could resurrect an edit the user overwrote);
    /// - on a tie, the larger `fingerprint` (of the content) wins;
    /// - records that tie on both are identical: all are kept. Two devices that each deleted "the
    ///   other one" of an identical pair (seeded built-ins share `.distantPast`) would otherwise
    ///   delete both. The next change makes one newer, and the rest go then.
    nonisolated static func dedupe<R: PersistentModel, K: Hashable>(
        _ records: [R], key: KeyPath<R, K>, modified: KeyPath<R, Date>, fingerprint: (R) -> String, in context: ModelContext
    ) -> [R] {
        var groups: [K: [R]] = [:]
        for r in records { groups[r[keyPath: key], default: []].append(r) }
        var keep: [R] = []
        keep.reserveCapacity(groups.count)
        for (_, group) in groups {
            guard group.count > 1 else { keep.append(group[0]); continue }
            let newest = group.map { $0[keyPath: modified] }.max()!
            let best = group.filter { $0[keyPath: modified] == newest }.map(fingerprint).max()!
            var winner: R?
            for r in group {
                if r[keyPath: modified] == newest, fingerprint(r) == best {
                    // All copies of the winning content stay (see above); one is shown.
                    if winner == nil { winner = r }
                } else {
                    context.delete(r)
                }
            }
            keep.append(winner!)
        }
        return keep
    }

    /// After a time-zone change: moves every in-memory date-only value (task due days, all-day
    /// events, excluded and "until" days) to the same date's midnight in the new zone, without
    /// a store read on the main thread (DS-19). A background read follows to confirm.
    private func relabelDays() {
        let new = clock.calendar
        var old = new
        guard let zone = TimeZone(identifier: localizedZoneID) else { reload(); return }
        old.timeZone = zone
        localizedZoneID = new.timeZone.identifier
        func move(_ d: Date) -> Date { DayKey(d, in: old).midnight(in: new) }
        tasks = tasks.map { t in var t = t; t.dueDay = t.dueDay.map(move); return t }
        var moved: [UUID: StoredEvent] = [:]
        moved.reserveCapacity(stored.count)
        for (id, var s) in stored {
            if s.event.isAllDay {
                s.event.start = move(s.event.start)
                s.event.end = move(s.event.end)
            }
            if case .on(let d)? = s.event.recurrence?.end { s.event.recurrence?.end = .on(move(d)) }
            s.excludedDays = s.excludedDays.map(move)
            moved[id] = s
        }
        stored = moved
        eventIndex = nil
        appEvents = moved.values.map(\.event).sorted(by: CalSort.events)
        // Undo values hold the old zone's midnights.
        forgetUndo()
        invalidateReads()
        scheduleReload()
    }

    // MARK: - External calendars

    /// Asks for full Calendars access (system prompt only the first time), then loads calendars.
    @discardableResult
    public func requestCalendarAccess() async -> CalendarAccess {
        guard let external else { return .notDetermined }
        calendarAccess = await external.requestFullAccess()
        refreshExternal()
        return calendarAccess
    }

    /// Drops the EventKit cache and re-reads calendars (on database change, app foreground).
    public func refreshExternal() {
        guard let external else { return }
        let signpost = CalLog.eventKitSignposts.beginInterval("ekRefresh")
        defer { CalLog.eventKitSignposts.endInterval("ekRefresh", signpost) }
        let access = external.access
        if access != calendarAccess {
            CalLog.eventKit.info("calendar access: \(self.calendarAccess.rawValue, privacy: .public) → \(access.rawValue, privacy: .public)")
        }
        calendarAccess = access
        externalCalendars = external.calendars().sorted { ($0.sourceTitle, $0.title) < ($1.sourceTitle, $1.title) }
        let cached = externalMonths.values.reduce(0) { $0 + $1.count }
        CalLog.eventKit.debug("ekRefresh: \(self.externalCalendars.count, privacy: .public) calendars, \(cached, privacy: .public) cached events dropped")
        externalMonths = [:]
        externalRevision += 1
        refreshNotifications(mayAsk: false)
    }

    private func externalEvents(in interval: DateInterval) -> [CalEvent] {
        _ = externalRevision // observe cache resets
        guard let external, calendarAccess.canRead, interval.duration > 0 else { return [] }
        let cal = clock.calendar
        var month = clock.startOfMonth(interval.start)
        var seen = Set<String>()
        var result: [CalEvent] = []
        var calendarCategory: [String: CalCategory.ID] = [:]
        let hidden = hiddenCalendarIDs
        while month < interval.end {
            let next = cal.date(byAdding: .month, value: 1, to: month)!
            let batch: [ExternalEvent]
            if let cached = externalMonths[month] {
                batch = cached
            } else {
                batch = external.events(in: DateInterval(start: month, end: next))
                externalMonths[month] = batch
                CalLog.eventKit.debug("ekFetch month: \(batch.count, privacy: .public) events")
            }
            for e in batch where !hidden.contains(e.calendarID) && e.start < interval.end && e.end > interval.start {
                let key = e.identifier + "|" + String(e.start.timeIntervalSinceReferenceDate)
                if seen.insert(key).inserted {
                    let fallback = calendarCategory[e.calendarID] ?? defaultCategory(forCalendar: e.calendarID)
                    calendarCategory[e.calendarID] = fallback
                    result.append(map(e, fallbackCategory: fallback))
                }
            }
            month = next
        }
        return result
    }

    private func map(_ e: ExternalEvent, fallbackCategory: CalCategory.ID? = nil) -> CalEvent {
        let id: UUID
        if let known = stableIDs[e.identifier] ?? aliases[e.identifier] {
            id = known
        } else {
            id = Self.stableID(for: e.identifier)
            stableIDs[e.identifier] = id
        }
        externalIDs[id] = e.identifier
        let key = Self.metaKey(e)
        metaLocalIDs[key] = e.identifier
        let meta = metas[key] ?? metas[e.identifier]
        return CalEvent(
            id: id, title: e.title, start: e.start, end: e.end, isAllDay: e.isAllDay,
            categoryID: meta?.categoryID.flatMap { category(id: $0)?.id } ?? fallbackCategory ?? defaultCategory(forCalendar: e.calendarID),
            iconName: meta?.iconName, iconIsAuto: meta?.iconIsAuto ?? true,
            alertOffsets: e.alertOffsets, recurrence: e.recurrence,
            externalIdentifier: e.identifier, isReadOnly: e.isReadOnly, doNotDisturb: meta?.doNotDisturb ?? false,
            location: e.location, place: e.place, notes: e.notes, url: e.url, timeZoneID: e.timeZoneID,
            availability: e.availability, attendees: e.attendees, organizer: e.organizer,
            recurrenceIsReadOnly: e.hasUnsupportedRecurrence, isDetached: e.isDetached
        )
    }

    /// Cal's extras for an EventKit event are keyed by its cross-device identifier, so choices
    /// follow the user to a new or restored phone. Older records (and events whose calendar has
    /// no shared id yet) use the device-local one; they're re-keyed on the next save.
    static func metaKey(_ e: ExternalEvent) -> String { e.sharedIdentifier ?? e.identifier }

    private func defaultCategory(forCalendar id: String) -> CalCategory.ID {
        let hex = externalCalendars.first { $0.id == id }?.colorHex ?? ""
        return CalendarColorMatcher.category(forHex: hex, in: categories) ?? categories.first?.id ?? CalCategory.personalID
    }

    /// Same UUID for the same EventKit identifier on every launch.
    static func stableID(for identifier: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(("ek:" + identifier).utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50 // version 5-style
        bytes[8] = (bytes[8] & 0x3F) | 0x80 // RFC 4122 variant
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // MARK: - Reads

    public func events(in interval: DateInterval) -> [CalEvent] {
        // Observe everything the answer depends on, also when it comes from the cache.
        _ = appEvents
        _ = externalRevision
        _ = calendarAccess
        _ = externalCalendars
        _ = hiddenCalendarIDs
        _ = metas
        _ = categories
        if let cached = rangeCache[interval] { return cached }
        if eventIndex == nil { eventIndex = EventIndex(stored.values) }
        var result = eventIndex!.oneOffs(overlapping: interval)
        result += eventIndex!.seriesOccurrences(overlapping: interval, calendar: clock.calendar)
        result += externalEvents(in: interval)
        result.sort(by: CalSort.events)
        if rangeCache.count >= 512 { rangeCache.removeAll(keepingCapacity: true) }
        rangeCache[interval] = result
        return result
    }

    /// Tests: how many range answers are cached.
    var cachedRangeCount: Int { rangeCache.count }

    private func invalidateReads() {
        if !rangeCache.isEmpty { rangeCache.removeAll(keepingCapacity: true) }
    }

    /// Applies changes to app-owned events in memory: `stored`, the read index and the sorted
    /// `appEvents`, each updated in place rather than rebuilt.
    private func updateStored(_ changes: [(id: UUID, value: StoredEvent?)]) {
        guard !changes.isEmpty else { return }
        if changes.count > 32 {
            // Many at once (a category delete, an import): rebuild once instead of k in-place
            // moves of an n-long array (DS-19).
            for (id, value) in changes { stored[id] = value }
            eventIndex = nil
            appEvents = stored.values.map(\.event).sorted(by: CalSort.events)
            invalidateReads()
            return
        }
        var list = appEvents
        for (id, value) in changes {
            let old = stored[id]
            stored[id] = value
            eventIndex?.replace(old, with: value)
            if let old { list.removeSorted(old.event) }
            if let value { list.insertSorted(value.event) }
        }
        appEvents = list
        invalidateReads()
    }

    public func events(on day: Date) -> [CalEvent] {
        events(in: clock.dayInterval(day))
    }

    public func tasks(on day: Date) -> [CalTask] {
        let all = tasks // observe
        let byDay = tasksByDay ?? {
            var map: [Date: [CalTask]] = [:]
            for t in all { if let d = t.dueDay { map[clock.startOfDay(d), default: []].append(t) } }
            for k in map.keys { map[k]!.sort(by: CalSort.tasksInDay) }
            return map
        }()
        tasksByDay = byDay
        return byDay[clock.startOfDay(day)] ?? []
    }

    public func overdueTasks(today: Date) -> [CalTask] {
        TaskRules.overdue(tasks, today: today, calendar: clock.calendar)
    }

    public var somedayTasks: [CalTask] {
        tasks.filter { $0.dueDay == nil }.sorted(by: CalSort.tasksInDay)
    }

    /// App-owned: the series master. External: the series' first occurrence (or the event).
    public func event(id: UUID) -> CalEvent? {
        if let s = stored[id] { _ = appEvents; return s.event }
        guard let identifier = externalIDs[id], let e = external?.event(identifier: identifier) else { return nil }
        return map(e)
    }

    /// One occurrence of a series (or the event itself), as `events(in:)` would return it.
    public func occurrence(id: UUID, start: Date) -> CalEvent? {
        events(in: clock.dayInterval(start)).first { $0.id == id && $0.start == start }
            ?? events(in: DateInterval(start: start.addingTimeInterval(-86_400 * 7), end: start.addingTimeInterval(86_400 * 7)))
                .first { $0.id == id && clock.isSameDay($0.start, start) }
    }

    public func task(id: UUID) -> CalTask? { tasks.first { $0.id == id } }

    // MARK: - Event writes

    @discardableResult
    public func save(_ event: CalEvent) -> CalEvent? {
        let occurrenceStart = defaultOccurrenceStart(for: event)
        return save(event, scope: .allEvents, occurrenceStart: occurrenceStart)
    }

    /// Saves an edit of one occurrence of a (possibly recurring) event.
    ///
    /// Saving back the value a write returned is its exact undo, for Cal's events and EventKit's
    /// alike: the series' days, excluded days and split-off events come back; a deleted EventKit
    /// event or series is re-created in its calendar with its details, rules, alarms and Cal's
    /// extras. Prefer it to `undoLastSeriesEdit()`, which only knows the last scoped write.
    /// - Parameters:
    ///   - occurrenceStart: the tapped occurrence's original start.
    /// - Returns: the previous value of the event (series master); nil if it was new or failed.
    @discardableResult
    public func save(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent? {
        lastSeriesUndo = nil
        if let undo = takeExternalUndo(matching: event) { return restoreExternal(undo) }
        if isExternal(event) { return saveExternal(event, scope: scope, occurrenceStart: occurrenceStart) }

        if let i = undoable[event.id]?.lastIndex(where: { $0.previous.event == event }) {
            // The value as it was before an earlier edit or delete: put that state back exactly,
            // dropping what that write and the ones after it split off.
            let later = undoable[event.id]![i...]
            var undo = later.first!
            undo.createdIDs = later.flatMap(\.createdIDs)
            guard restore(undo) else { return nil }
            return stored[event.id]?.event
        }
        guard let master = stored[event.id] else {
            if let calendarID = calendarForNewEvents {
                switch createExternal(event, calendarID: calendarID) {
                case .created: return nil
                case .failed: return nil
                case .calendarUnavailable: break // fall through to Cal's own store
                }
            }
            // New app-owned event.
            let new = StoredEvent(event: normalized(event))
            let ok = commit {
                let r = EventRecord(id: new.event.id)
                r.apply(new, now: clock.now(), calendar: clock.calendar)
                context.insert(r)
            }
            if ok {
                updateStored([(new.event.id, new)])
                refreshNotifications(mayAsk: !new.event.alertOffsets.isEmpty)
            }
            return nil
        }

        let result = SeriesEditor.save(normalized(event, master: master.event), master: master, scope: scope,
                                       occurrenceStart: occurrenceStart, calendar: clock.calendar)
        guard apply(result, replacing: master) else { return nil }
        let undo = SeriesUndo(previous: master, createdIDs: result.created.map(\.event.id))
        remember(undo)
        // Every edit of a series can be undone, including an "All events" move to another day.
        lastSeriesUndo = master.event.recurrence != nil ? undo : nil
        refreshNotifications(mayAsk: !event.alertOffsets.isEmpty)
        return master.event
    }

    @discardableResult
    public func delete(_ event: CalEvent) -> CalEvent? {
        if isExternal(event) {
            return delete(event, scope: .allEvents, occurrenceStart: externalIDs[event.id].flatMap { external?.event(identifier: $0)?.start } ?? event.start)
        }
        return delete(event, scope: .allEvents, occurrenceStart: stored[event.id]?.event.start ?? event.start)
    }

    /// Deletes one occurrence, this and later ones, or the whole series.
    /// - Returns: the event as it was before (its tapped occurrence for EventKit events). Saving
    ///   it back undoes the delete exactly (see `save(_:scope:occurrenceStart:)`).
    @discardableResult
    public func delete(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent? {
        lastSeriesUndo = nil
        if isExternal(event) { return deleteExternal(event, scope: scope, occurrenceStart: occurrenceStart) }
        guard let master = stored[event.id] else { return nil }
        let result = SeriesEditor.delete(master: master, scope: scope, occurrenceStart: occurrenceStart, calendar: clock.calendar)
        guard apply(result, replacing: master) else { return nil }
        let undo = SeriesUndo(previous: master, createdIDs: [])
        remember(undo)
        lastSeriesUndo = master.event.recurrence != nil ? undo : nil
        refreshNotifications(mayAsk: false)
        return master.event
    }

    /// Restores the series touched by the last scoped edit or delete, if no other event was
    /// written since. False if nothing to undo. Superseded by saving back the value the write
    /// returned, which is exact for any write, not just the last one.
    @discardableResult
    public func undoLastSeriesEdit() -> Bool {
        guard let undo = lastSeriesUndo else { return false }
        return restore(undo)
    }

    /// Writes back the state `undo` recorded: the master as it was (re-created if deleted) and
    /// none of the events split off from it.
    private func restore(_ undo: SeriesUndo) -> Bool {
        var undo = undo
        // The category may have been deleted since (its items moved on): follow them.
        undo.previous.event.categoryID = liveCategoryID(undo.previous.event.categoryID)
        let ok = commit {
            for id in undo.createdIDs { if let r = try record(id) { context.delete(r) } }
            let r = try record(undo.previous.event.id) ?? {
                let r = EventRecord(id: undo.previous.event.id)
                context.insert(r)
                return r
            }()
            r.apply(undo.previous, now: clock.now(), calendar: clock.calendar)
        }
        guard ok else { return false }
        updateStored(undo.createdIDs.map { ($0, nil) } + [(undo.previous.event.id, undo.previous)])
        lastSeriesUndo = nil
        let id = undo.previous.event.id
        // This undo and every later one of the same series are spent.
        if let i = undoable[id]?.lastIndex(where: { $0.previous.event == undo.previous.event && $0.createdIDs.allSatisfy(undo.createdIDs.contains) }) {
            undoable[id]!.removeSubrange(i...)
        }
        if undoable[id]?.isEmpty == true { undoable[id] = nil }
        refreshNotifications(mayAsk: false)
        return true
    }

    private func remember(_ undo: SeriesUndo) {
        if undoable.count >= 64, undoable[undo.previous.event.id] == nil { undoable.removeAll(keepingCapacity: true) }
        var list = undoable[undo.previous.event.id] ?? []
        if list.count >= 16 { list.removeFirst() }
        list.append(undo)
        undoable[undo.previous.event.id] = list
    }

    /// Writes a series edit result; false (and rolled back) on failure.
    private func apply(_ result: SeriesEditResult, replacing master: StoredEvent) -> Bool {
        let now = clock.now()
        let ok = commit {
            let r = try record(master.event.id)
            if let updated = result.master { r?.apply(updated, now: now, calendar: clock.calendar) } else if let r { context.delete(r) }
            for c in result.created {
                let n = EventRecord(id: c.event.id)
                n.apply(c, now: now, calendar: clock.calendar)
                context.insert(n)
            }
        }
        guard ok else { return false }
        updateStored([(master.event.id, result.master)] + result.created.map { ($0.event.id, $0) })
        return true
    }

    /// Plain `save` of a series: keep the series' days, take the event's time and fields.
    private func defaultOccurrenceStart(for event: CalEvent) -> Date {
        let masterEvent: CalEvent? = stored[event.id]?.event
        let masterStart: Date? = masterEvent?.start ?? (isExternal(event) ? externalIDs[event.id].flatMap { external?.event(identifier: $0)?.start } : nil)
        guard let masterStart else { return event.start }
        // The series' time of day on the event's day, both in the series' own zone.
        let cal = masterEvent.map { RecurrenceExpander.seriesCalendar(for: $0, calendar: clock.calendar) } ?? clock.calendar
        let t = cal.dateComponents([.hour, .minute, .second], from: masterStart)
        return cal.wallClock(hour: t.hour ?? 0, minute: t.minute ?? 0, second: t.second ?? 0, on: cal.startOfDay(for: event.start))
    }

    /// The event as Cal stores it: a live category, whole days for all-day events, and a time
    /// zone for every timed series (the one it had, else the device's now), so its occurrences
    /// keep their wall-clock time in that zone wherever the phone is (DS-2, DS-6).
    private func normalized(_ event: CalEvent, master: CalEvent? = nil) -> CalEvent {
        var e = event
        e.categoryID = liveCategoryID(e.categoryID)
        e.externalIdentifier = nil
        e.isReadOnly = false
        if e.isAllDay {
            let cal = clock.calendar
            let days = max(1, cal.dateComponents([.day], from: cal.startOfDay(for: e.start), to: cal.startOfDay(for: e.end.addingTimeInterval(-1))).day.map { $0 + 1 } ?? 1)
            e.start = cal.startOfDay(for: e.start)
            e.end = cal.date(byAdding: .day, value: days, to: e.start)!
        } else if e.recurrence != nil, e.timeZone == nil {
            e.timeZoneID = master?.timeZone.map(\.identifier) ?? clock.calendar.timeZone.identifier
        }
        if e.end < e.start { e.end = e.start }
        return e
    }

    private func record(_ id: UUID) throws -> EventRecord? {
        try context.fetch(FetchDescriptor<EventRecord>(predicate: #Predicate { $0.id == id })).first
    }

    // MARK: External event writes

    private func isExternal(_ event: CalEvent) -> Bool {
        event.externalIdentifier != nil || externalIDs[event.id] != nil
    }

    /// What a write to an EventKit event changed, so saving back the value it returned undoes it
    /// exactly (DS-1).
    struct ExternalUndo {
        enum Kind {
            /// The event or the whole series is gone: re-create `series`, rules included.
            case deletedAll
            /// One occurrence was removed. EventKit can't take back an exception date, so it
            /// comes back as an event of its own (same calendar, fields and alarms).
            case deletedOccurrence(ExternalEvent)
            /// The series was cut before an occurrence: put its rules back.
            case deletedFollowing
            /// An edit. `identifier` is the edited event's afterwards (a split gives the tail a
            /// new one); `editedStart` is where the edited occurrence starts now.
            case edited(scope: RecurrenceScope, identifier: String, editedStart: Date, coreChanged: Bool)
        }
        var kind: Kind
        /// What the write returned (the tapped occurrence as it was).
        var previous: CalEvent
        var identifier: String
        /// The series' first occurrence (or the event) as it was, with its rules and alarms.
        var series: ExternalEvent
        /// Cal's extras as they were, and the key they were kept under.
        var meta: ExternalMetaValue?
        var metaKey: String
    }

    private func rememberExternal(_ undo: ExternalUndo) {
        if externalUndo.count >= 64, externalUndo[undo.previous.id] == nil { externalUndo.removeAll(keepingCapacity: true) }
        var list = externalUndo[undo.previous.id] ?? []
        if list.count >= 16 { list.removeFirst() }
        list.append(undo)
        externalUndo[undo.previous.id] = list
    }

    /// The recorded undo whose returned value is `event`, taken out with every later one of
    /// the same event (they're spent once it is undone).
    private func takeExternalUndo(matching event: CalEvent) -> ExternalUndo? {
        guard let list = externalUndo[event.id], let i = list.lastIndex(where: { $0.previous == event }) else { return nil }
        let undo = list[i]
        externalUndo[event.id] = i == 0 ? nil : Array(list[..<i])
        return undo
    }

    /// Puts an EventKit event back as `undo` recorded it. Returns nil (re-created) or the value
    /// before the undo (edits); nil and `lastError` on failure.
    private func restoreExternal(_ undo: ExternalUndo) -> CalEvent? {
        guard let external, calendarAccess.canRead else { fail(.calendarAccessDenied); return nil }
        var meta = undo.meta
        if let id = meta?.categoryID { meta?.categoryID = liveCategoryID(id) }
        switch undo.kind {
        case .deletedAll:
            guard let identifier = recreate(ExternalEventUpdate(restoring: undo.series, withRules: true), in: undo.series.calendarID) else { return nil }
            // The same id as before, so a sheet, a toast or a reveal that holds it keeps working.
            aliases[identifier] = undo.previous.id
            stableIDs[identifier] = undo.previous.id
            externalIDs[undo.previous.id] = identifier
            if let meta { writeMeta(meta, key: external.event(identifier: identifier).map(Self.metaKey) ?? identifier, localID: identifier) }
            refreshExternal()
            return nil

        case .deletedOccurrence(let occurrence):
            guard let identifier = recreate(ExternalEventUpdate(restoring: occurrence, withRules: false), in: occurrence.calendarID) else { return nil }
            if let meta { writeMeta(meta, key: external.event(identifier: identifier).map(Self.metaKey) ?? identifier, localID: identifier) }
            refreshExternal()
            return nil

        case .deletedFollowing:
            let s = undo.series
            do {
                try external.update(identifier: undo.identifier, occurrenceStart: nil,
                                    with: ExternalEventUpdate(title: s.title, start: s.start, end: s.end, isAllDay: s.isAllDay, rules: s.rules),
                                    span: .futureEvents)
            } catch {
                refreshExternal()
                fail(Self.dataError(error))
                return nil
            }
            refreshExternal()
            return nil

        case .edited(let scope, let identifier, let editedStart, let coreChanged):
            let current = occurrence(id: undo.previous.id, start: editedStart)
            if coreChanged {
                do {
                    switch scope {
                    case .thisEvent:
                        var back = ExternalEventUpdate(restoring: Self.externalValue(undo.previous, like: undo.series), withRules: false)
                        back.rules = nil // one occurrence: the series' rules stay
                        back.alarms = nil
                        back.alertOffsets = undo.previous.alertOffsets
                        try external.update(identifier: identifier, occurrenceStart: editedStart, with: back, span: .thisEvent)
                    case .allEvents, .futureEvents:
                        if identifier != undo.identifier {
                            // "This and following" split the series: drop the new part, then give
                            // the original its rules back.
                            try external.delete(identifier: identifier, occurrenceStart: nil, span: .futureEvents)
                        }
                        try external.update(identifier: undo.identifier, occurrenceStart: nil,
                                            with: ExternalEventUpdate(restoring: undo.series, withRules: true), span: .futureEvents)
                    }
                } catch {
                    refreshExternal()
                    fail(Self.dataError(error))
                    return nil
                }
            }
            if let meta, meta != metas[undo.metaKey] { writeMeta(meta, key: undo.metaKey, localID: undo.identifier) }
            refreshExternal()
            return current
        }
    }

    /// Creates an event in `calendarID` for a restore; nil (and `lastError`) when it can't.
    private func recreate(_ event: ExternalEventUpdate, in calendarID: String) -> String? {
        guard let external else { return nil }
        do {
            return try external.create(event, calendarID: calendarID)
        } catch .notFound {
            // Its calendar was deleted since.
            fail(.externalEventMissing)
        } catch {
            fail(Self.dataError(error))
        }
        refreshExternal()
        return nil
    }

    /// `e`'s fields on top of an EventKit snapshot (for writing an occurrence back).
    static func externalValue(_ e: CalEvent, like base: ExternalEvent) -> ExternalEvent {
        var x = base
        x.title = e.title
        x.start = e.start
        x.end = e.end
        x.isAllDay = e.isAllDay
        x.location = e.location
        x.place = e.place
        x.notes = e.notes
        x.url = e.url
        x.timeZoneID = e.timeZoneID
        x.availability = e.availability
        return x
    }

    private func saveExternal(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent? {
        guard let external, let identifier = event.externalIdentifier ?? externalIDs[event.id] else { return nil }
        guard calendarAccess.canRead, let series = external.event(identifier: identifier) else {
            fail(calendarAccess.canRead ? .externalEventMissing : .calendarAccessDenied)
            return nil
        }
        let previous = occurrence(id: event.id, start: occurrenceStart) ?? map(series)
        let metaKey = Self.metaKey(series)
        let oldMeta = metas[metaKey] ?? metas[identifier]

        // App-side fields (category, icon, do-not-disturb) live in our store, even for read-only calendars.
        let metaChanged = previous.categoryID != event.categoryID || previous.iconName != event.iconName
            || previous.iconIsAuto != event.iconIsAuto || previous.doNotDisturb != event.doNotDisturb
        // Rules Cal can't express are never rewritten (the editor shows them read-only).
        let recurrenceChanged = previous.recurrence != event.recurrence && !series.hasUnsupportedRecurrence
        let details = Self.detailChanges(from: previous, to: event)
        let timeChanged = previous.start != event.start || previous.end != event.end || previous.isAllDay != event.isAllDay
        let organizerFieldsChanged = previous.title != event.title || timeChanged || recurrenceChanged || details.changesAnything
        let coreChanged = organizerFieldsChanged || previous.alertOffsets != event.alertOffsets

        let plan = EventKitSpanPlan(scope)
        let isRecurring = series.recurrence != nil || series.hasUnsupportedRecurrence
        var editedIdentifier = identifier
        var editedStart = event.start
        if coreChanged {
            if series.isReadOnly { fail(.readOnlyCalendar); return nil }
            // The organizer's fields of an invitation are theirs (alerts are the user's own).
            if organizerFieldsChanged, map(series).isInvitation { fail(.invitationReadOnly); return nil }
            var start = event.start, end = event.end
            // nil = through the series' first occurrence (or the single event).
            var target: Date? = isRecurring && !plan.targetsFirstOccurrence ? occurrenceStart : nil
            if isRecurring && plan.targetsFirstOccurrence {
                (start, end) = Self.allEventsTimes(series: series, previous: previous, edited: event,
                                                   occurrenceStart: occurrenceStart, calendar: clock.calendar)
                editedStart = timeChanged ? event.start : occurrenceStart
                target = nil
            }
            var update = details
            update.title = event.title
            update.start = start
            update.end = end
            update.isAllDay = event.isAllDay
            update.alertOffsets = previous.alertOffsets != event.alertOffsets ? event.alertOffsets : nil
            update.recurrence = recurrenceChanged ? .some(event.recurrence) : nil
            do {
                editedIdentifier = try external.update(identifier: identifier, occurrenceStart: target, with: update, span: isRecurring ? plan.span : .thisEvent)
            } catch {
                refreshExternal()
                fail(Self.dataError(error))
                return nil
            }
        }
        if metaChanged {
            let value = ExternalMetaValue(categoryID: event.categoryID, iconName: event.iconName, iconIsAuto: event.iconIsAuto, doNotDisturb: event.doNotDisturb)
            writeMeta(value, key: metaKey, localID: identifier)
        }
        if coreChanged || metaChanged {
            let effective: RecurrenceScope = isRecurring ? scope : .allEvents
            rememberExternal(ExternalUndo(
                kind: .edited(scope: effective, identifier: editedIdentifier, editedStart: editedStart, coreChanged: coreChanged),
                previous: previous, identifier: identifier, series: series,
                meta: oldMeta ?? ExternalMetaValue(categoryID: previous.categoryID, iconName: previous.iconName,
                                                   iconIsAuto: previous.iconIsAuto, doNotDisturb: previous.doNotDisturb),
                metaKey: metaKey
            ))
        }
        if coreChanged { refreshExternal() }
        return previous
    }

    /// Start and end of a series' first occurrence after an "All events" edit of one occurrence.
    /// - Times untouched (a rename, new alerts…): the series keeps its own times, also when the
    ///   tapped occurrence was moved on its own (DS-12).
    /// - Otherwise the first occurrence moves by as many days as the tapped one did, to its new
    ///   wall-clock time, both read in the event's own zone (DS-5), and an all-day event keeps
    ///   whole calendar days (DS-8).
    static func allEventsTimes(series: ExternalEvent, previous: CalEvent, edited: CalEvent,
                               occurrenceStart: Date, calendar device: Calendar) -> (start: Date, end: Date) {
        let timeChanged = previous.start != edited.start || previous.end != edited.end || previous.isAllDay != edited.isAllDay
        guard timeChanged else { return (series.start, series.end) }
        let zone: TimeZone? = edited.isAllDay ? nil : (edited.timeZone ?? series.timeZoneID.flatMap(TimeZone.init(identifier:)))
        let cal = device.inZone(zone)
        let shiftDays = cal.dateComponents([.day], from: cal.startOfDay(for: occurrenceStart), to: cal.startOfDay(for: edited.start)).day ?? 0
        let firstDay = cal.date(byAdding: .day, value: shiftDays, to: cal.startOfDay(for: series.start))!
        if edited.isAllDay {
            let days = max(1, device.dateComponents([.day], from: device.startOfDay(for: edited.start), to: device.startOfDay(for: edited.end)).day ?? 1)
            let start = device.startOfDay(for: firstDay)
            return (start, device.date(byAdding: .day, value: days, to: start)!)
        }
        let t = cal.dateComponents([.hour, .minute, .second], from: edited.start)
        let start = cal.wallClock(hour: t.hour ?? 0, minute: t.minute ?? 0, second: t.second ?? 0, on: firstDay)
        return (start, start.addingTimeInterval(edited.duration))
    }

    /// An update carrying only the detail fields that differ (title/time filled in by the caller).
    static func detailChanges(from old: CalEvent, to new: CalEvent) -> ExternalEventUpdate {
        ExternalEventUpdate(
            title: new.title, start: new.start, end: new.end, isAllDay: new.isAllDay,
            location: old.location != new.location ? .some(new.location) : nil,
            place: old.place != new.place ? .some(new.place) : nil,
            notes: old.notes != new.notes ? .some(new.notes) : nil,
            url: old.url != new.url ? .some(new.url) : nil,
            timeZoneID: old.timeZoneID != new.timeZoneID ? .some(new.timeZoneID) : nil,
            availability: old.availability != new.availability ? .some(new.availability) : nil
        )
    }

    private func deleteExternal(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent? {
        guard let external, let identifier = event.externalIdentifier ?? externalIDs[event.id] else { return nil }
        guard calendarAccess.canRead, let series = external.event(identifier: identifier) else {
            fail(calendarAccess.canRead ? .externalEventMissing : .calendarAccessDenied)
            return nil
        }
        if series.isReadOnly { fail(.readOnlyCalendar); return nil }
        let previous = occurrence(id: event.id, start: occurrenceStart) ?? map(series)
        let plan = EventKitSpanPlan(scope)
        let isRecurring = series.recurrence != nil || series.hasUnsupportedRecurrence
        // What EventKit will remove: everything, one occurrence, or the occurrences from this one on.
        let kind: ExternalUndo.Kind
        if !isRecurring || plan.targetsFirstOccurrence || (plan.span == .futureEvents && occurrenceStart <= series.start) {
            kind = .deletedAll
        } else if plan.span == .thisEvent {
            let tapped = external.events(in: clock.dayInterval(occurrenceStart))
                .first { $0.identifier == identifier && $0.start == occurrenceStart }
                ?? Self.externalValue(previous, like: series)
            var single = tapped
            single.rules = []
            kind = .deletedOccurrence(single)
        } else {
            kind = .deletedFollowing
        }
        let metaKey = Self.metaKey(series)
        let meta = metas[metaKey] ?? metas[identifier]
        do {
            try external.delete(identifier: identifier, occurrenceStart: plan.targetsFirstOccurrence || !isRecurring ? nil : occurrenceStart, span: isRecurring ? plan.span : .thisEvent)
        } catch {
            refreshExternal()
            fail(Self.dataError(error))
            return nil
        }
        rememberExternal(ExternalUndo(
            kind: kind, previous: previous, identifier: identifier, series: series,
            meta: meta ?? ExternalMetaValue(categoryID: previous.categoryID, iconName: previous.iconName,
                                            iconIsAuto: previous.iconIsAuto, doNotDisturb: previous.doNotDisturb),
            metaKey: metaKey
        ))
        // The event is gone: so is Cal's record of its extras (the undo keeps them) (DS-20).
        if case .deletedAll = kind { deleteMeta(key: metaKey, localID: identifier) }
        refreshExternal()
        return previous
    }

    /// The EventKit calendar new events should go to right now, if any.
    public var calendarForNewEvents: String? {
        guard let id = defaultCalendarID, calendarAccess == .fullAccess,
              let calendar = externalCalendars.first(where: { $0.id == id }), !calendar.isReadOnly else { return nil }
        return calendar.id
    }

    enum CreateOutcome { case created, failed, calendarUnavailable }

    private func createExternal(_ event: CalEvent, calendarID: String) -> CreateOutcome {
        guard let external else { return .calendarUnavailable }
        let e = normalized(event)
        let new = ExternalEventUpdate(
            title: e.title, start: e.start, end: e.end, isAllDay: e.isAllDay,
            alertOffsets: e.alertOffsets, recurrence: .some(e.recurrence),
            location: e.location.map { .some($0) }, place: e.place.map { .some($0) }, notes: e.notes.map { .some($0) },
            url: e.url.map { .some($0) }, timeZoneID: e.timeZoneID.map { .some($0) }, availability: e.availability.map { .some($0) }
        )
        let identifier: String
        do {
            identifier = try external.create(new, calendarID: calendarID)
        } catch .notFound, .readOnly {
            refreshExternal()
            return .calendarUnavailable
        } catch {
            fail(Self.dataError(error))
            return .failed
        }
        // The caller's id keeps working (undo = delete(event), reopen by id).
        externalIDs[event.id] = identifier
        aliases[identifier] = event.id
        stableIDs[identifier] = event.id
        let meta = ExternalMetaValue(categoryID: e.categoryID, iconName: e.iconName, iconIsAuto: e.iconIsAuto, doNotDisturb: e.doNotDisturb)
        let key = external.event(identifier: identifier).map(Self.metaKey) ?? identifier
        writeMeta(meta, key: key, localID: identifier)
        refreshExternal()
        return .created
    }

    /// Saves Cal's extras for an EventKit event under `key`, moving a record kept under the
    /// device-local id (`localID`) to it.
    private func writeMeta(_ value: ExternalMetaValue, key: String, localID: String) {
        let ok = commit {
            var r = try context.fetch(FetchDescriptor<ExternalMetaRecord>(predicate: #Predicate { $0.externalIdentifier == key })).first
            if key != localID {
                for old in try context.fetch(FetchDescriptor<ExternalMetaRecord>(predicate: #Predicate { $0.externalIdentifier == localID })) {
                    if r == nil { old.externalIdentifier = key; r = old } else { context.delete(old) }
                }
            }
            let record = r ?? { let r = ExternalMetaRecord(externalIdentifier: key); context.insert(r); return r }()
            value.apply(to: record, now: clock.now())
        }
        guard ok else { return }
        if key != localID { metas[localID] = nil }
        metas[key] = value
        metaLocalIDs[key] = localID
        scheduleSnapshot()
    }

    /// Removes Cal's extras for an EventKit event that no longer exists.
    private func deleteMeta(key: String, localID: String) {
        guard metas[key] != nil || metas[localID] != nil else { return }
        let ok = commit {
            for k in Set([key, localID]) {
                for r in try context.fetch(FetchDescriptor<ExternalMetaRecord>(predicate: #Predicate { $0.externalIdentifier == k })) { context.delete(r) }
            }
        }
        guard ok else { return }
        metas[key] = nil
        metas[localID] = nil
        metaLocalIDs[key] = nil
    }

    static func dataError(_ error: ExternalCalendarError) -> DataError {
        switch error {
        case .noAccess: .calendarAccessDenied
        case .notFound: .externalEventMissing
        case .readOnly: .readOnlyCalendar
        case .saveFailed(let m): .externalSaveFailed(m)
        }
    }

    // MARK: - Task writes

    @discardableResult
    public func save(_ task: CalTask) -> CalTask? {
        var task = task
        task.categoryID = liveCategoryID(task.categoryID)
        if let day = task.dueDay { task.dueDay = clock.startOfDay(day) }
        if task.dueTime == nil { task.alertOffset = nil }
        let index = tasks.firstIndex { $0.id == task.id }
        if index == nil, task.order == 0 { task.order = (tasks.map(\.order).max() ?? 0) + 1 }
        let ok = commit { try upsert(task) }
        guard ok else { return nil }
        let previous = index.map { tasks[$0] }
        if let index { tasks[index] = task } else { tasks.append(task) }
        refreshNotifications(mayAsk: task.alertOffset != nil && !task.isDone)
        return previous
    }

    @discardableResult
    public func delete(_ task: CalTask) -> CalTask? {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return nil }
        let id = task.id
        let ok = commit {
            for r in try context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { $0.id == id })) { context.delete(r) }
        }
        guard ok else { return nil }
        refreshNotifications(mayAsk: false)
        return tasks.remove(at: index)
    }

    @discardableResult
    public func toggleDone(_ task: CalTask) -> CalTask {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return task }
        let old = tasks[index]
        var new = old
        new.isDone.toggle()
        new.doneAt = new.isDone ? clock.now() : nil
        guard commit({ try upsert(new) }) else { return old }
        tasks[index] = new
        refreshNotifications(mayAsk: false)
        return old
    }

    /// Moves every unfinished task due before `today` to `today` (the "Move to today" action).
    /// Returns the tasks as they were; undo with `restore(_:)`.
    @discardableResult
    public func moveOverdue(to today: Date) -> [CalTask] {
        let moved = TaskRules.rollOver(tasks, today: today, calendar: clock.calendar)
        guard !moved.isEmpty else { return [] }
        let previous = moved.compactMap { m in tasks.first { $0.id == m.id } }
        guard commit({ for t in moved { try upsert(t) } }) else { return [] }
        replace(moved)
        refreshNotifications(mayAsk: false)
        return previous
    }

    /// Puts tasks back exactly as given (undo for batch changes). Deleted ones are re-created.
    public func restore(_ snapshot: [CalTask]) {
        let snapshot = snapshot.map { t in var t = t; t.categoryID = liveCategoryID(t.categoryID); return t }
        guard !snapshot.isEmpty, commit({ for t in snapshot { try upsert(t) } }) else { return }
        replace(snapshot)
        refreshNotifications(mayAsk: false)
    }

    private func replace(_ updated: [CalTask]) {
        for t in updated {
            if let i = tasks.firstIndex(where: { $0.id == t.id }) { tasks[i] = t } else { tasks.append(t) }
        }
    }

    private func upsert(_ task: CalTask) throws {
        let id = task.id
        let r = try context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { $0.id == id })).first
            ?? { let r = TaskRecord(id: id); context.insert(r); return r }()
        r.apply(task, now: clock.now(), calendar: clock.calendar)
    }

    // MARK: - Category writes

    @discardableResult
    public func save(_ category: CalCategory) -> CalCategory? {
        let id = category.id
        let ok = commit {
            let r = try context.fetch(FetchDescriptor<CategoryRecord>(predicate: #Predicate { $0.id == id })).first
                ?? { let r = CategoryRecord(id: id); context.insert(r); return r }()
            r.apply(category, now: clock.now())
        }
        guard ok else { return nil }
        // Undo of a deleted built-in: it's back for the account.
        restoreBuiltIns([id])
        let previous = categories.first { $0.id == id }
        if let i = categories.firstIndex(where: { $0.id == id }) { categories[i] = category } else { categories.append(category) }
        categories.sort { $0.order == $1.order ? $0.id < $1.id : $0.order < $1.order }
        scheduleSnapshot() // names and colours are in it
        return previous
    }

    /// Built-in categories that are back for the account (an undo, a backup import): no device
    /// drops them as deleted seeds any more.
    func restoreBuiltIns(_ ids: Set<CalCategory.ID>) {
        for id in ids { categoryMoves[id] = nil }
        guard let accountFlags, var deleted = accountFlags.object(forKey: AccountFlagKey.deletedBuiltIns) as? [String],
              deleted.contains(where: ids.contains) else { return }
        deleted.removeAll(where: ids.contains)
        accountFlags.set(deleted, forKey: AccountFlagKey.deletedBuiltIns)
    }

    /// Items that would move if the category were deleted: tasks, app events (a series counts
    /// once) and external events the user put in it.
    public func itemCount(inCategory id: CalCategory.ID) -> Int {
        tasks.count { $0.categoryID == id }
            + stored.values.count { $0.event.categoryID == id }
            + metas.values.count { $0.categoryID == id }
    }

    /// Deletes a category, moving its items to the first remaining category.
    @discardableResult
    public func delete(_ category: CalCategory) -> CalCategory? {
        guard let target = categories.first(where: { $0.id != category.id }) else { return nil }
        return deleteCategory(category, moveItemsTo: target.id)?.category
    }

    /// Moves the category's tasks, app events (series masters) and external events the user filed
    /// there to `target`, then deletes it. Nil for target == category, an unknown target or
    /// category, or the last category. Undo: save the category, then each task and event.
    @discardableResult
    public func deleteCategory(_ category: CalCategory, moveItemsTo target: CalCategory.ID) -> CategoryDeletion? {
        guard target != category.id, categories.count > 1, categories.contains(where: { $0.id == target }),
              let removed = categories.first(where: { $0.id == category.id }) else { return nil }
        let removedID = removed.id
        let movedTasks = tasks.filter { $0.categoryID == removedID }
        let movedApp = stored.values.map(\.event).filter { $0.categoryID == removedID }.sorted(by: CalSort.events)
        // External events as they are now (first occurrence), so saving them restores the old category.
        let movedExternal: [CalEvent] = metas.filter { $0.value.categoryID == removedID }.keys.sorted()
            .compactMap { key in
                // Keys are cross-device ids; events not read yet this session are found by them (DS-16).
                (metaLocalIDs[key].flatMap { external?.event(identifier: $0) }
                    ?? external?.event(identifier: key) ?? external?.event(sharedIdentifier: key)).map { map($0) }
            }
        let now = clock.now()
        let ok = commit {
            for r in try context.fetch(FetchDescriptor<CategoryRecord>(predicate: #Predicate { $0.id == removedID })) { context.delete(r) }
            for r in try context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { $0.categoryID == removedID })) { r.categoryID = target; r.modifiedAt = now }
            for r in try context.fetch(FetchDescriptor<EventRecord>(predicate: #Predicate { $0.categoryID == removedID })) { r.categoryID = target; r.modifiedAt = now }
            for r in try context.fetch(FetchDescriptor<ExternalMetaRecord>()) where r.categoryID == removedID { r.categoryID = target; r.modifiedAt = now }
        }
        guard ok else { return nil }
        categoryMoves[removedID] = target
        if CalCategory.defaults.contains(where: { $0.id == removedID }), let accountFlags {
            // So no device seeds it again (reinstall, new phone).
            var deleted = Set(accountFlags.object(forKey: AccountFlagKey.deletedBuiltIns) as? [String] ?? [])
            deleted.insert(removedID)
            accountFlags.set(deleted.sorted(), forKey: AccountFlagKey.deletedBuiltIns)
        }
        categories.removeAll { $0.id == removedID }
        for i in tasks.indices where tasks[i].categoryID == removedID { tasks[i].categoryID = target }
        updateStored(stored.compactMap { id, s -> (id: UUID, value: StoredEvent?)? in
            guard s.event.categoryID == removedID else { return nil }
            var s = s
            s.event.categoryID = target
            return (id, s)
        })
        var newMetas = metas
        for (k, var m) in newMetas where m.categoryID == removedID {
            m.categoryID = target
            newMetas[k] = m
        }
        metas = newMetas
        refreshNotifications(mayAsk: false)
        return CategoryDeletion(category: removed, tasks: movedTasks, events: movedApp + movedExternal)
    }

    // MARK: - Account

    /// Deletes every app-owned record (and, through CloudKit, from the user's other devices).
    /// External calendars are untouched. Used by Settings → Delete account.
    public func deleteAllData() throws {
        try deleteRecords(modifiedBefore: .distantFuture, keepingSeeds: false)
        forgetUndo()
        pauseNotifications()
    }

    /// Deletes every app-owned record last changed before `date`, then reloads.
    /// - Parameter keepingSeeds: keep untouched built-in categories (`.distantPast`, the same
    ///   for every account), as the launch purge does: finishing a Delete account at the next
    ///   launch must not leave the new account with no categories on disk (DS-15). False empties
    ///   everything (Delete account itself; the reload then seeds the built-ins again).
    ///
    /// Objects are deleted one by one, not with a batch delete, so CloudKit mirroring sees each
    /// deletion and removes the records from the user's other devices too.
    public func deleteRecords(modifiedBefore date: Date, keepingSeeds: Bool = true) throws {
        writeGeneration += 1
        let seedTime = Date.distantPast
        do {
            for r in try context.fetch(FetchDescriptor<EventRecord>(predicate: #Predicate { $0.modifiedAt < date })) { context.delete(r) }
            for r in try context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { $0.modifiedAt < date })) { context.delete(r) }
            for r in try context.fetch(FetchDescriptor<CategoryRecord>(predicate: #Predicate { $0.modifiedAt < date }))
            where !(keepingSeeds && r.modifiedAt == seedTime) { context.delete(r) }
            for r in try context.fetch(FetchDescriptor<ExternalMetaRecord>(predicate: #Predicate { $0.modifiedAt < date })) { context.delete(r) }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        reload()
    }

    /// Where each deleted category's items went, so a late write (undo, an editor opened before
    /// the delete) lands in a category that exists.
    @ObservationIgnored private var categoryMoves: [CalCategory.ID: CalCategory.ID] = [:]

    /// `id` if that category exists; else where its items were moved; else the first category.
    func liveCategoryID(_ id: CalCategory.ID) -> CalCategory.ID {
        var current = id
        for _ in 0..<8 where category(id: current) == nil {
            guard let next = categoryMoves[current] else { break }
            current = next
        }
        return category(id: current) != nil ? current : (categories.first?.id ?? id)
    }

    /// Drops every recorded undo (after an import replaced what they refer to).
    func forgetUndo() {
        lastSeriesUndo = nil
        undoable = [:]
        externalUndo = [:]
    }

    /// Forgets this device's calendar choices (hidden calendars, where new events go).
    public func forgetDeviceChoices() {
        hiddenCalendarIDs = []
        defaultCalendarID = nil
    }

    // MARK: - Errors

    public func clearError() { lastError = nil }

    private func fail(_ error: DataError) {
        lastError = error
        onError?(error)
    }

    /// Runs `work` and saves; on any error rolls the context back and reports.
    private func commit(_ work: () throws -> Void) -> Bool {
        writeGeneration += 1
        do {
            try work()
            try context.save()
            // The user is using the app again after Delete account.
            if notificationsPaused { resumeNotifications() }
            return true
        } catch {
            context.rollback()
            fail(.saveFailed(String(describing: error)))
            return false
        }
    }

    // MARK: - Notifications

    /// Re-plans local notifications shortly (debounced). `mayAsk`: the user just set an alert,
    /// so this is the moment to show the permission prompt if it was never shown.
    public func refreshNotifications(mayAsk: Bool) {
        scheduleSnapshot() // every change comes through here
        guard notifications != nil || rescheduleOverride != nil, !notificationsPaused else { return }
        pendingAsk = pendingAsk || mayAsk
        notifyRequests += 1
        guard notifyTask == nil else { return }
        notifyTask = Task { [weak self] in await self?.runReschedules() }
    }

    /// One reschedule at a time, so two can't interleave and leave a stale alert behind. Waits
    /// until requests settle (250 ms), and runs again if one arrived while it worked.
    private func runReschedules() async {
        var handled = -1
        while notifications != nil || rescheduleOverride != nil, handled != notifyRequests, !Task.isCancelled, !notificationsPaused {
            repeat {
                handled = notifyRequests
                try? await Task.sleep(for: .milliseconds(250))
            } while handled != notifyRequests && !Task.isCancelled
            guard !Task.isCancelled, !notificationsPaused else { break }
            let ask = pendingAsk
            pendingAsk = false
            if let rescheduleOverride { await rescheduleOverride(ask) } else {
                await notifications?.reschedule(from: self, prefs: prefs(), clock: clock, mayAsk: ask)
            }
        }
        if !Task.isCancelled { notifyTask = nil }
    }

    /// True after Delete account: nothing is scheduled (not even the morning summary) until the
    /// user writes something again or changes a setting. Survives relaunch.
    @ObservationIgnored public private(set) var notificationsPaused: Bool
    /// Prefs as the pause found them; a different value means the user changed a setting.
    @ObservationIgnored private var pausedPrefs: Prefs?

    /// Removes every pending alert and schedules none until `resumeNotifications()`, a local
    /// write, or a settings change.
    public func pauseNotifications() {
        notifyTask?.cancel()
        notifyTask = nil
        pendingAsk = false
        notificationsPaused = true
        pausedPrefs = nil
        defaults.set(true, forKey: Keys.notificationsPaused)
        notifications?.removeAll()
    }

    public func resumeNotifications() {
        guard notificationsPaused else { return }
        notificationsPaused = false
        pausedPrefs = nil
        defaults.removeObject(forKey: Keys.notificationsPaused)
        refreshNotifications(mayAsk: false)
    }

    /// Call on every prefs change. While paused, the first value seen is the baseline (Delete
    /// account resets prefs itself); a later, different one resumes notifications.
    public func prefsDidChange(_ new: Prefs) {
        if notificationsPaused {
            guard let pausedPrefs else { pausedPrefs = new; return }
            if new != pausedPrefs { resumeNotifications() }
            return
        }
        refreshNotifications(mayAsk: false)
    }

    @ObservationIgnored private var pendingAsk = false
    /// Tests: runs instead of `notifications.reschedule`.
    @ObservationIgnored var rescheduleOverride: (@MainActor (_ mayAsk: Bool) async -> Void)?
}

/// Undo record for scoped series edits.
public struct SeriesUndo: Hashable, Sendable {
    var previous: StoredEvent
    var createdIDs: [UUID]
    /// The series as it was.
    public var previousEvent: CalEvent { previous.event }
}

struct ExternalMetaValue: Hashable, Sendable {
    var categoryID: String?
    var iconName: String?
    var iconIsAuto: Bool
    var doNotDisturb: Bool

    init(categoryID: String?, iconName: String?, iconIsAuto: Bool, doNotDisturb: Bool) {
        self.categoryID = categoryID
        self.iconName = iconName
        self.iconIsAuto = iconIsAuto
        self.doNotDisturb = doNotDisturb
    }

    init(_ r: ExternalMetaRecord) {
        self.init(categoryID: r.categoryID, iconName: r.iconName, iconIsAuto: r.iconIsAuto, doNotDisturb: r.doNotDisturb)
    }

    func apply(to r: ExternalMetaRecord, now: Date) {
        r.categoryID = categoryID
        r.iconName = iconName
        r.iconIsAuto = iconIsAuto
        r.doNotDisturb = doNotDisturb
        r.modifiedAt = now
    }
}

/// Everything app-owned in the store, as values (read on any context; opaque outside CalData).
public struct StoreSnapshot: Sendable {
    var categories: [CalCategory]
    var stored: [UUID: StoredEvent]
    var tasks: [CalTask]
    var metas: [String: ExternalMetaValue]
    /// The time zone its date-only values are local midnights of.
    var zoneID: String
    /// Whether this read seeded the built-in categories.
    var didSeed = false
}

/// App-owned events organised for fast range reads:
/// - one-offs sorted by start (binary-searched; inserted and removed in place);
/// - recurring series expanded a month at a time, kept until a series changes.
struct EventIndex {
    private(set) var starts: [Date] = []
    private(set) var events: [CalEvent] = []
    /// Longest one-off, so a range read knows how far back an overlapping event can start.
    /// Only grows (removals keep it: a larger bound is still correct).
    private(set) var maxDuration: TimeInterval = 0
    private(set) var series: [UUID: StoredEvent] = [:]

    /// One expanded occurrence (its end is the bound `RecurrenceExpander` tests overlap with).
    struct Occurrence {
        var event: CalEvent
        var isZeroLength: Bool
    }
    /// Occurrences that start in each month (key: start of month), sorted by start.
    private var seriesMonths: [Date: [Occurrence]] = [:]
    /// Longest series occurrence in seconds; nil until computed.
    private var seriesSpan: TimeInterval?

    init<S: Sequence>(_ stored: S) where S.Element == StoredEvent {
        var oneOffs: [CalEvent] = []
        for s in stored {
            if s.event.recurrence == nil {
                oneOffs.append(s.event)
                maxDuration = max(maxDuration, s.event.end.timeIntervalSince(s.event.start))
            } else {
                series[s.event.id] = s
            }
        }
        oneOffs.sort { $0.start < $1.start }
        events = oneOffs
        starts = oneOffs.map(\.start)
    }

    /// Swaps one stored event for its new value (nil old = added, nil new = removed).
    mutating func replace(_ old: StoredEvent?, with new: StoredEvent?) {
        if let old {
            if old.event.recurrence != nil {
                series[old.event.id] = nil
                resetSeries()
            } else {
                removeOneOff(old.event)
            }
        }
        if let new {
            if new.event.recurrence != nil {
                series[new.event.id] = new
                resetSeries()
            } else {
                insertOneOff(new.event)
            }
        }
    }

    private mutating func resetSeries() {
        seriesMonths = [:]
        seriesSpan = nil
    }

    /// First index whose start is not before `date`.
    private func lowerBound(_ date: Date) -> Int {
        var lo = 0, hi = starts.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if starts[mid] < date { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    private mutating func insertOneOff(_ e: CalEvent) {
        var i = lowerBound(e.start)
        while i < starts.count, starts[i] == e.start { i += 1 }
        starts.insert(e.start, at: i)
        events.insert(e, at: i)
        maxDuration = max(maxDuration, e.end.timeIntervalSince(e.start))
    }

    private mutating func removeOneOff(_ e: CalEvent) {
        var i = lowerBound(e.start)
        while i < starts.count, starts[i] == e.start {
            if events[i].id == e.id {
                starts.remove(at: i)
                events.remove(at: i)
                return
            }
            i += 1
        }
        // Not where its start says (shouldn't happen): fall back to a scan.
        if let j = events.firstIndex(where: { $0.id == e.id }) {
            starts.remove(at: j)
            events.remove(at: j)
        }
    }

    func oneOffs(overlapping interval: DateInterval) -> [CalEvent] {
        var result: [CalEvent] = []
        var i = lowerBound(interval.start.addingTimeInterval(-maxDuration))
        while i < events.count, starts[i] < interval.end {
            let e = events[i]
            if e.end > interval.start || (e.start == e.end && e.start >= interval.start) { result.append(e) }
            i += 1
        }
        return result
    }

    /// Occurrences of every series overlapping `interval`, the same set (and overlap rule) as
    /// calling `RecurrenceExpander.occurrences` on each series, but expanded once per month.
    mutating func seriesOccurrences(overlapping interval: DateInterval, calendar: Calendar) -> [CalEvent] {
        guard !series.isEmpty else { return [] }
        // All-day occurrences last calendar days, up to 25 h each (DS-7).
        let span = seriesSpan ?? series.values.reduce(0) {
            let d = RecurrenceExpander.occurrenceDuration(of: $1.event, calendar: calendar)
            return max($0, d.seconds + (d.days == nil ? 0 : 7_200))
        }
        seriesSpan = span
        let earliest = interval.start.addingTimeInterval(-max(span, 0))
        var month = calendar.dateInterval(of: .month, for: earliest)?.start ?? earliest
        var result: [CalEvent] = []
        while month < interval.end {
            guard let next = calendar.date(byAdding: .month, value: 1, to: month), next > month else { break }
            let chunk = seriesMonths[month] ?? expandMonth(DateInterval(start: month, end: next), calendar: calendar)
            seriesMonths[month] = chunk
            var lo = 0, hi = chunk.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if chunk[mid].event.start < earliest { lo = mid + 1 } else { hi = mid }
            }
            while lo < chunk.count, chunk[lo].event.start < interval.end {
                let o = chunk[lo]
                if o.event.end > interval.start || (o.isZeroLength && o.event.start >= interval.start) { result.append(o.event) }
                lo += 1
            }
            month = next
        }
        return result
    }

    private func expandMonth(_ month: DateInterval, calendar: Calendar) -> [Occurrence] {
        var out: [Occurrence] = []
        for s in series.values {
            for e in RecurrenceExpander.occurrences(of: s.event, excludedDays: s.excludedDays, in: month, calendar: calendar)
            where e.start >= month.start {
                // `e.end` is in calendar days for all-day series (23 or 25 h across DST, DS-7).
                out.append(Occurrence(event: e, isZeroLength: e.end == e.start))
            }
        }
        out.sort { $0.event.start < $1.event.start }
        return out
    }
}

extension Array where Element == CalEvent {
    /// Inserts keeping `CalSort.events` order.
    mutating func insertSorted(_ e: CalEvent) {
        var lo = 0, hi = count
        while lo < hi {
            let mid = (lo + hi) / 2
            if CalSort.events(e, self[mid]) { hi = mid } else { lo = mid + 1 }
        }
        insert(e, at: lo)
    }

    /// Removes the event with `e`'s id, found by its sort position (or a scan if it moved).
    mutating func removeSorted(_ e: CalEvent) {
        var lo = 0, hi = count
        while lo < hi {
            let mid = (lo + hi) / 2
            if CalSort.events(self[mid], e) { lo = mid + 1 } else { hi = mid }
        }
        var i = lo
        while i < count, !CalSort.events(e, self[i]) {
            if self[i].id == e.id { remove(at: i); return }
            i += 1
        }
        if let j = firstIndex(where: { $0.id == e.id }) { remove(at: j) }
    }
}
