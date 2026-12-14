import Foundation
import Observation
import CalCore

/// Lets toast actions (which must be `@Sendable`) reach the main-actor store.
struct StoreRef: @unchecked Sendable {
    let store: any CalendarStore
}

/// State of one open sheet: the draft, the open panel, pending confirmations, and the writes.
@MainActor
@Observable
public final class EditorModel {
    public enum Panel: String, Hashable, CaseIterable, Sendable { case date, time, category, alert, recurrence }
    public enum TimeField: Hashable, Sendable { case start, end }
    /// `repeatConvert`: one occurrence of a repeating event is becoming a task.
    /// `invitationDelete`: deleting a (non-repeating) invitation, which may tell the organizer "declined".
    public enum Prompt: Hashable, Sendable { case discard, repeatSave, repeatDelete, repeatConvert, invitationDelete }

    /// The draft. Its title and the rest are observed apart: typing invalidates only the views
    /// that show the title (or read the whole `draft`); views that never show it read `form`.
    public var draft: EditorDraft {
        get { _ = titleRevision; _ = formRevision; return storage }
        set {
            let old = storage
            storage = newValue
            if old.title != newValue.title { titleRevision &+= 1 }
            if old.kind != newValue.kind {
                kind = newValue.kind
                // Tasks don't repeat: their sheet has no repeat panel.
                if newValue.isTask, panel == .recurrence { panel = nil }
            }
            var sameForm = old
            sameForm.title = newValue.title
            if sameForm != newValue { formRevision &+= 1 }
            refreshFlags()
        }
    }
    /// The draft for views that don't show the title: reading it doesn't track the title, so
    /// keystrokes leave them alone. Never read `.title` / `.resolvedIcon` through it.
    public var form: EditorDraft { _ = formRevision; return storage }
    /// Just the title (the text field reads this, so time and date edits don't touch it).
    public var title: String { _ = titleRevision; return storage.title }
    /// Event or task, tracked on its own (the title's placeholder depends on it).
    public private(set) var kind: ItemKind
    @ObservationIgnored private var storage: EditorDraft
    private var titleRevision = 0
    private var formRevision = 0
    public private(set) var base: EditorDraft
    /// Closing would lose something the person typed or changed. Stored (refreshed on each edit,
    /// set only when it flips) so the sheet's own body doesn't re-run per keystroke.
    public private(set) var isDirty = false
    /// The ✓ is enabled. Stored for the same reason as `isDirty`.
    public private(set) var canSave = false
    public var panel: Panel?
    public var timeField: TimeField = .start
    /// First day of the month the date panel shows.
    public var shownMonth: Date
    public var prompt: Prompt?
    /// The icon sheet is up, over this sheet (which keeps its draft and open panel underneath).
    public var isIconSheetOpen = false
    /// The edited item no longer exists (deleted elsewhere): the sheet closes itself.
    public private(set) var isMissing = false
    /// Notification permission as last read (the sheet refreshes it on appear and on return).
    public var notificationStatus: EditorNotifications.Status = .unknown
    /// Saved or deleted: the sheet is on its way out and writes nothing more.
    @ObservationIgnored public private(set) var isFinished = false
    /// The notification prompt is up for this save: further taps on ✓ wait for it.
    @ObservationIgnored public internal(set) var isAskingPermission = false

    @ObservationIgnored public let store: any CalendarStore
    @ObservationIgnored public var clock: Clock
    @ObservationIgnored public var prefs: Prefs
    @ObservationIgnored public let request: EditorRequest
    /// Start of the tapped occurrence of a repeating event (nil = the stored start).
    @ObservationIgnored public private(set) var occurrenceStart: Date?

    public init(request: EditorRequest, store: any CalendarStore, clock: Clock, prefs: Prefs) {
        self.request = request
        L.use(clock.locale)
        self.store = store
        self.clock = clock
        self.prefs = prefs
        var draft: EditorDraft
        var missing = false
        switch request {
        case let .new(kind, day, time):
            draft = .new(kind: kind, day: day, time: time, clock: clock, prefs: prefs, categories: store.categories)
        case let .edit(id, occurrenceStart):
            self.occurrenceStart = occurrenceStart
            switch id {
            case .event(let uuid):
                // A repeating or external event opens on the tapped occurrence, not the series' first date.
                if let e = occurrenceStart.flatMap({ store.occurrence(id: uuid, start: $0) }) ?? store.event(id: uuid) {
                    draft = EditorDraft(event: e, clock: clock, prefs: prefs)
                }
                else { missing = true; draft = .new(kind: .event, day: nil, time: nil, clock: clock, prefs: prefs, categories: store.categories) }
            case .task(let uuid):
                if let t = store.task(id: uuid) { draft = EditorDraft(task: t, clock: clock, prefs: prefs) }
                else { missing = true; draft = .new(kind: .task, day: nil, time: nil, clock: clock, prefs: prefs, categories: store.categories) }
            }
        }
        self.storage = draft
        self.kind = draft.kind
        self.base = draft
        self.isMissing = missing
        self.shownMonth = clock.startOfMonth(draft.day ?? clock.today)
        refreshFlags()
    }

    private func refreshFlags() {
        // A read-only calendar's event can change only Cal's own extras (category, icon); an
        // invitation those and its alerts.
        let d = storage.keepingEditableFields()
        let changed = d.snapshot != base.snapshot
        let empty = d.trimmedTitle.isEmpty
        let dirty = changed && (!d.isNew || !empty)
        let save = !empty && (d.isNew || changed)
        if dirty != isDirty { isDirty = dirty }
        if save != canSave { canSave = save }
    }

    // MARK: State

    // Both are fixed for the sheet's life (carried through every edit), so they read `base`.
    public var isReadOnly: Bool { base.isReadOnly }
    /// An invitation from someone else: title, time, details and repeat are the organizer's.
    public var isInvitation: Bool { base.isInvitation }
    /// The title, time, kind and repeat can't change here (read-only calendar or invitation).
    public var isLocked: Bool { isReadOnly || isInvitation }
    public var isEditing: Bool { !base.isNew }
    public var hasChanges: Bool { draft.snapshot != base.snapshot }
    /// A stored series, including one whose rule Cal can't express (EL-2): edits and deletes ask
    /// the scope. A read-only calendar's series changes only Cal's extras, which are per series.
    public var isRecurring: Bool { isEditing && base.kind == .event && base.repeats }
    /// The repeat rule can be picked here (false for a rule Cal can't express, which is kept as is).
    public var canEditRepeat: Bool { !isLocked && !base.recurrenceIsReadOnly }
    /// The category (and icon) can be picked: also on a read-only calendar's event, since they
    /// live in Cal's store, never in EventKit.
    public var canEditCategory: Bool { true }

    public var category: CalCategory { store.category(for: form.categoryID) }
    public var categories: [CalCategory] { store.categories.sorted { $0.order < $1.order } }

    public var sheetLabel: String {
        switch (isEditing, form.kind) {
        case (false, .event): L.newEvent
        case (false, .task): L.newTask
        case (true, .event): L.editEvent
        case (true, .task): L.editTask
        }
    }

    public var saveLabel: String {
        isEditing ? L.save : form.isTask ? L.addTask : L.addEvent
    }

    // MARK: Panels

    /// Whether a chip opens its panel: a read-only calendar's event opens only the category
    /// panel; a repeat Cal can't express can't be picked over (EL-2).
    public func canOpen(_ p: Panel) -> Bool {
        (!isLocked || p == .category || (p == .alert && !isReadOnly)) && (p != .recurrence || canEditRepeat)
    }

    public func toggle(_ p: Panel) {
        guard canOpen(p) else { return }
        if panel == p { panel = nil; return }
        if p == .date { shownMonth = clock.startOfMonth(form.day ?? clock.today) }
        if p == .time { timeField = .start }
        panel = p
    }

    /// Category/alert/icon picks close the panel shortly after the tap so the choice is seen.
    public func closePanelSoon(_ p: Panel) {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            if self?.panel == p { self?.panel = nil }
        }
    }

    public func showMonth(_ delta: Int) {
        shownMonth = clock.month(shownMonth, plus: delta)
    }

    // MARK: Words

    private var format: CalFormatter { clock.format }

    public func minutesDate(_ minutes: Int) -> Date {
        clock.date(on: form.day ?? clock.today, minutes: minutes)
    }

    public var dateChip: String {
        form.day.map { format.shortDate($0, today: clock.today) } ?? L.noDate
    }

    public var timeChip: String {
        let d = form
        if d.isTask { return d.taskTime.map { format.time(minutes: $0) } ?? L.anyTime }
        if d.isAllDay { return L.allDay }
        let range = format.timeRange(minutesDate(d.start), minutesDate(d.end))
        // "9:00 PM – 1:00 AM" alone reads as if it ended before it began; a longer event names
        // how many days later it ends (EL-13).
        let days = d.end / 1440
        if days >= 2 { return L.rangePlusDays(range, days) }
        return d.endsNextDay ? L.rangeNextDay(range) : range
    }

    public var alertChip: String { alertLabel(form.alert) }

    /// The alert's words. All-day events: "Day before at 9:00 AM" for the 9 AM alert.
    public func alertLabel(_ offset: TimeInterval?) -> String {
        if !form.isTask, form.isAllDay, offset == EditorDraft.allDayAlert {
            return L.dayBeforeAt(format.time(minutes: 24 * 60 - Int(EditorDraft.allDayAlert / 60)))
        }
        // All-day alerts synced from other apps are times of day ("On the day at 9:00", D-20/EL-5).
        return format.alertLabel(offset, isTask: form.isTask, isAllDay: !form.isTask && form.isAllDay)
    }

    // MARK: Repeat

    /// Events only: tasks never repeat.
    public var showsRepeatChip: Bool { !form.isTask }

    public static let repeatOptions: [RecurrenceFrequency?] = [nil, .daily, .weekdays, .weekly, .biweekly, .monthly]

    public func repeatOptionLabel(_ frequency: RecurrenceFrequency?) -> String {
        switch frequency {
        case nil: L.repeatNever
        case .daily?: L.repeatDaily
        case .weekdays?: L.repeatWeekdays
        case .weekly?: L.repeatWeekly
        case .biweekly?: L.repeatBiweekly
        case .monthly?: L.repeatMonthly
        }
    }

    /// "Weekly", "Weekly · 10 times", "Weekly · until Mar 1"; "Doesn't repeat" without a rule.
    public var repeatChip: String {
        if form.recurrenceIsReadOnly && !form.isTask { return L.customRepeat }
        guard let r = form.recurrence else { return L.doesNotRepeat }
        let name = repeatOptionLabel(r.frequency)
        switch r.end {
        case .never: return name
        case .afterOccurrences(let n): return L.repeatWithEnd(name, L.repeatTimes(n))
        case .on(let day): return L.repeatWithEnd(name, L.repeatUntil(repeatEndDay(day)))
        }
    }

    /// The repeat's last day, short for the chip: "Jan 8" ("1월 8일"); the year only when it isn't this one.
    public func repeatEndDay(_ day: Date) -> String {
        let cal = clock.calendar
        var style = Date.FormatStyle(locale: clock.locale, calendar: cal, timeZone: cal.timeZone).month(.abbreviated).day()
        if cal.component(.year, from: day) != cal.component(.year, from: clock.today) { style = style.year() }
        return day.formatted(style)
    }

    /// The repeat rule of a stored series changed: "this event only" can't carry a new rule.
    public var repeatRuleChanged: Bool { isEditing && form.recurrence != base.recurrence }

    public var showsTimeChip: Bool { !(form.isTask && form.day == nil) }
    public var showsAlertChip: Bool { !(form.isTask && (form.day == nil || form.taskTime == nil) && form.alert == nil) }

    /// Alert choices for the current kind: tasks, all-day events, timed events.
    public var alertOptions: [TimeInterval?] {
        if form.isTask { return [nil, 0, 600, 1800, 3600] }
        if form.isAllDay {
            // An all-day event may carry another alert (the old midnight "1 day before", or a time
            // of day synced from Calendar): keep it shown and selected (EL-5).
            let own: [TimeInterval?] = form.alert.map { $0 == EditorDraft.allDayAlert ? [] : [$0] } ?? []
            return [nil, EditorDraft.allDayAlert] + own
        }
        let own: [TimeInterval?] = form.alert.map { EditorDraft.timedAlerts.contains($0) ? [] : [$0] } ?? []
        return [nil] + EditorDraft.timedAlerts.map { $0 } + own
    }

    public func alertOptionLabel(_ offset: TimeInterval?) -> String {
        guard let offset else { return L.none }
        let full = alertLabel(offset)
        if offset == 0 || (form.isAllDay && offset == EditorDraft.allDayAlert) { return full }
        return full.replacingOccurrences(of: " before", with: "").replacingOccurrences(of: " 전", with: "")
    }

    /// The draft as it stands would schedule an alert (tasks need a day and a time for one).
    public var schedulesAlert: Bool {
        let d = form
        guard d.alert != nil else { return false }
        return !d.isTask || (d.day != nil && d.taskTime != nil)
    }

    /// Ask for notification permission before this save, so the system prompt comes before the
    /// "added" toast rather than over it (the store would otherwise ask right after the write).
    public var asksPermissionBeforeSave: Bool {
        notificationStatus == .notDetermined && canSave && !isFinished && schedulesAlert
    }

    /// Alerts can't arrive: the alert panel says so and links to Settings.
    public var showsNotificationsOff: Bool {
        notificationStatus == .denied && !(form.isTask && form.taskTime == nil)
    }

    /// Tasks without a time: why the options are off. New events: where the default comes from.
    public var alertNote: String? {
        if form.isTask { return form.taskTime == nil ? L.alertsNeedTime : nil }
        return isEditing ? nil : L.defaultAlertNote(format.alertLabel(prefs.defaultAlert, isTask: false))
    }

    // MARK: Day track

    /// One event on the well's mini timeline, in minutes from the start of the draft's day.
    public struct TrackBar: Identifiable, Hashable {
        public var id: String
        public var start: Int
        public var end: Int
        public var categoryID: CalCategory.ID
        /// The event being edited (drawn glowing).
        public var isFresh: Bool

        public init(id: String, start: Int, end: Int, categoryID: CalCategory.ID, isFresh: Bool) {
            self.id = id
            self.start = start
            self.end = end
            self.categoryID = categoryID
            self.isFresh = isFresh
        }
    }

    /// The well's mini timeline (8:00–20:00, widened to fit): the day's other timed events and
    /// this one. Shown when no panel is open.
    public struct DayTrack: Hashable {
        public var bars: [TrackBar]
        public var range: ClosedRange<Int>

        public init(bars: [TrackBar], range: ClosedRange<Int>) {
            self.bars = bars
            self.range = range
        }

        /// The event being edited overlaps another bar: it moves to a second line under the
        /// others (canvas board 15). Other events overlapping each other stay on one line.
        public var freshOverlaps: Bool {
            guard let fresh = bars.first(where: \.isFresh) else { return false }
            return bars.contains { !$0.isFresh && $0.start < fresh.end && fresh.start < $0.end }
        }
    }

    /// The track for a timed event; nil for tasks and all-day events (nothing to place on a timeline).
    public var dayTrack: DayTrack? {
        let d = form
        guard !d.isTask, !d.isAllDay else { return nil }
        let day = d.day ?? clock.today
        let ownID = base.kind == .event ? base.original?.uuid : nil
        var bars: [TrackBar] = store.events(on: day)
            .filter { $0.id != ownID && !$0.isAllDay }
            .map { e in
                let s = max(0, clock.daysBetween(day, e.start) * 1440 + clock.minutesIntoDay(e.start))
                let en = min(1440 * 2, clock.daysBetween(day, e.end) * 1440 + clock.minutesIntoDay(e.end))
                return TrackBar(id: e.id.uuidString + "\(e.start.timeIntervalSince1970)", start: s, end: en,
                                categoryID: e.categoryID, isFresh: false)
            }
        bars.append(TrackBar(id: "fresh", start: d.start, end: d.end, categoryID: d.categoryID, isFresh: true))
        let lo = min(8 * 60, d.start / 60 * 60)
        let hi = max(20 * 60, min(1440, (d.end + 59) / 60 * 60))
        return DayTrack(bars: bars, range: lo...hi)
    }

    // MARK: Closing

    public enum CloseDecision { case close, ask }

    /// ✕, swipe down and scrim taps all come here.
    public func requestClose() -> CloseDecision {
        if prompt != nil { return .ask }
        if isDirty { prompt = .discard; panel = nil; return .ask }
        return .close
    }

    // MARK: Saving

    public enum SaveDecision { case saved(Toast?), askScope, nothing }

    public func requestSave() -> SaveDecision {
        guard canSave, !isFinished else { return .nothing }
        guard stillExists() else { isFinished = true; return .saved(Toast(L.itemGone)) }
        // Category and icon of a read-only event are kept per series in Cal: no scope to ask.
        if isRecurring && !isReadOnly { prompt = draft.kind == .event ? .repeatSave : .repeatConvert; panel = nil; return .askScope }
        return .saved(commit(scope: nil))
    }

    public func requestDelete() -> SaveDecision {
        guard isEditing, !isReadOnly, !isFinished else { return .nothing }
        guard stillExists() else { isFinished = true; return .saved(Toast(L.itemGone)) }
        if isRecurring { prompt = .repeatDelete; panel = nil; return .askScope }
        // Removing an invitation may decline it for the organizer: say so first.
        if isInvitation { prompt = .invitationDelete; panel = nil; return .askScope }
        return .saved(remove(scope: nil))
    }

    /// Writes the draft. Returns the toast to show after the sheet closes (nil = none).
    @discardableResult
    public func commit(scope: RecurrenceScope?) -> Toast? {
        // A second tap on ✓ (or a scope button) while the sheet is closing writes nothing.
        guard !isFinished, stillExists() else { return nil }
        isFinished = true
        let d = draft.keepingEditableFields()
        let scope = isReadOnly ? nil : scope
        let ref = StoreRef(store: store)
        let clock = clock
        let catID = d.categoryID
        prompt = nil

        // Kind changed: replace the stored item with one of the new kind.
        if let original = base.original, original.kind != d.kind {
            var oldEvent: CalEvent?, oldTask: CalTask?
            // A repeating event loses only the occurrences the person picked (this / following / all).
            let seriesScope = isRecurring ? (scope ?? .thisEvent) : nil
            let seriesScoped = isScoped(seriesScope)
            switch original {
            case .event(let id):
                if let e = store.event(id: id) { oldEvent = deleteEvent(e, scope: seriesScope) }
            case .task(let id):
                if let t = store.task(id: id) { oldTask = store.delete(t) }
            }
            let restoreEvent = oldEvent, restoreTask = oldTask
            let removed: @MainActor @Sendable () -> Void = {
                if seriesScoped {
                    Self.undoSeries(ref, restoring: restoreEvent)
                } else if let restoreEvent {
                    _ = ref.store.save(restoreEvent)
                }
                if let restoreTask { _ = ref.store.save(restoreTask) }
            }
            let newID = UUID()
            let undo: @MainActor @Sendable () -> Void
            // Undo removes the new item first, then puts the old one (or the series' days) back.
            if d.isTask {
                let t = d.makeTask(clock: clock, id: newID)
                store.save(t)
                undo = { _ = ref.store.delete(t); removed() }
            } else {
                let e = d.makeEvent(clock: clock, id: newID)
                store.save(e)
                undo = { _ = ref.store.delete(e); removed() }
            }
            return Toast(d.isTask ? L.changedToTask : L.changedToEvent, actionTitle: L.undo, categoryID: catID, action: undo)
        }

        let moved = !d.isNew && d.movedDay(from: base)
        if d.isTask {
            let t = d.makeTask(clock: clock, id: d.original?.uuid ?? UUID())
            guard let old = store.save(t) else {
                // An edit that returns nothing failed (the store reports why): no "Added" toast.
                guard d.isNew else { return nil }
                return Toast(addedText(d.day), actionTitle: L.undo, categoryID: catID, action: { _ = ref.store.delete(t) })
            }
            guard moved else { return nil }
            return Toast(movedText(d.day), actionTitle: L.undo, categoryID: catID, action: { _ = ref.store.save(old) })
        } else {
            let e = d.makeEvent(clock: clock, id: d.original?.uuid ?? UUID())
            if isScoped(scope) {
                // The store undoes a split or excluded occurrence exactly when handed back the value
                // this write returned. Nothing returned: the write failed, so no Undo to offer.
                guard let old = saveEvent(e, scope: scope), moved else { return nil }
                return Toast(movedText(d.day), actionTitle: L.undo, categoryID: catID,
                             action: { Self.undoSeries(ref, restoring: old) })
            }
            guard let old = saveEvent(e, scope: scope) else {
                guard d.isNew else { return nil }
                return Toast(addedText(d.day), actionTitle: L.undo, categoryID: catID, action: { _ = ref.store.delete(e) })
            }
            guard moved else { return nil }
            return Toast(movedText(d.day), actionTitle: L.undo, categoryID: catID, action: { _ = ref.store.save(old) })
        }
    }

    /// Deletes the stored item. Returns the undo toast.
    @discardableResult
    public func remove(scope: RecurrenceScope?) -> Toast? {
        guard !isFinished, stillExists() else { return nil }
        isFinished = true
        prompt = nil
        guard let original = base.original else { return nil }
        let ref = StoreRef(store: store)
        switch original {
        case .event(let id):
            let scoped = isScoped(scope)
            guard let e = store.event(id: id), let old = deleteEvent(e, scope: scope) else { return nil }
            return Toast(L.deletedTemplate, subject: old.title, actionTitle: L.undo, categoryID: old.categoryID, action: {
                if scoped { Self.undoSeries(ref, restoring: old) } else { _ = ref.store.save(old) }
            })
        case .task(let id):
            guard let t = store.task(id: id), let old = store.delete(t) else { return nil }
            return Toast(L.deletedTemplate, subject: old.title, actionTitle: L.undo, categoryID: old.categoryID, action: { _ = ref.store.save(old) })
        }
    }

    /// The edited item is still in the store. Deleted elsewhere while the sheet was open (another
    /// device, Calendar): `isMissing` turns on, the sheet closes, and nothing is written (EL-10).
    /// New items always "exist".
    @discardableResult
    public func stillExists() -> Bool {
        guard let original = base.original else { return true }
        let exists: Bool
        switch original {
        case .event(let id): exists = store.event(id: id) != nil
        case .task(let id): exists = store.task(id: id) != nil
        }
        if !exists, !isMissing { isMissing = true; prompt = nil; panel = nil }
        return exists
    }

    /// Whether this write goes through the store's scoped (series) API.
    private func isScoped(_ scope: RecurrenceScope?) -> Bool { scope != nil && isRecurring }

    /// Undo for a scoped series edit: saves back exactly the value this write returned. The store
    /// recognises it and restores that series exactly (excluded days back, split-off copies gone),
    /// by identity: never "the last series edited", which may be another series by the time the
    /// toast's Undo is tapped (EL-3).
    private static func undoSeries(_ ref: StoreRef, restoring old: CalEvent?) {
        if let old { _ = ref.store.save(old) }
    }

    /// The tapped occurrence's original start (the stored start when the request didn't say).
    private var scopeAnchor: Date {
        occurrenceStart ?? base.makeEvent(clock: clock, id: base.original?.uuid ?? UUID()).start
    }

    private func saveEvent(_ e: CalEvent, scope: RecurrenceScope?) -> CalEvent? {
        guard let scope, isRecurring else { return store.save(e) }
        return store.save(e, scope: scope, occurrenceStart: scopeAnchor)
    }

    private func deleteEvent(_ e: CalEvent, scope: RecurrenceScope?) -> CalEvent? {
        guard let scope, isRecurring else { return store.delete(e) }
        return store.delete(e, scope: scope, occurrenceStart: scopeAnchor)
    }

    private func addedText(_ day: Date?) -> String {
        day.map { L.addedTo(format.shortDate($0, today: clock.today)) } ?? L.addedToSomeday
    }

    private func movedText(_ day: Date?) -> String {
        day.map { L.movedTo(format.shortDate($0, today: clock.today)) } ?? L.movedToSomeday
    }
}
