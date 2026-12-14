import Foundation
import Observation
import CalCore

/// Screen state and the actions rows trigger (Tasks tab). Lives as `@State` in `TasksView`.
///
/// Inputs: the store, clock and prefs through `screen(store:clock:prefs:)` / `Context`.
/// Outputs: `TasksScreen` (sections, rows, headline, empty state). Intents: `toggleDone`,
/// `moveToTomorrow`, `move(_:to:)`, `duplicate`, `delete`, `setFilter`, `pickDate`, `edit`,
/// `setOpen`, `closeSwipe`. Every store write runs through `Context.effects` (`.reorder` motion).
@Observable
public final class TasksScreenModel {
    /// Which row has its swipe actions open, and on which side.
    public struct OpenSwipe: Equatable {
        public enum Edge: Equatable { case leading, trailing }
        public var id: UUID
        public var edge: Edge

        public init(id: UUID, edge: Edge) {
            self.id = id
            self.edge = edge
        }
    }

    /// Selected category; nil = All.
    public var filter: CalCategory.ID?
    /// Done-state used for placement while a ticked row is still in place (see `TaskList`).
    public private(set) var settling: [UUID: Bool] = [:]
    public var openSwipe: OpenSwipe?
    /// The task whose "Pick a date…" sheet is up.
    public var datePickTask: CalTask?

    /// How long a ticked row stays where it is before it sinks.
    @ObservationIgnored public var settleDelay: Duration = .milliseconds(800)
    @ObservationIgnored private var settleTasks: [UUID: Task<Void, Never>] = [:]
    /// The last screen's grouped list and row words, reused while their inputs are the same, so a
    /// swipe or a settle doesn't regroup and re-format every row of a long list (EL-6).
    @ObservationIgnored var memo: TasksScreenMemo?

    public init(filter: CalCategory.ID? = nil, openSwipe: OpenSwipe? = nil) {
        self.filter = filter
        self.openSwipe = openSwipe
    }

    public func list(store: any CalendarStore, clock: Clock) -> TaskList {
        TaskList.make(tasks: store.tasks, today: clock.today, calendar: clock.calendar,
                      filter: filter, settling: settling)
    }

    // MARK: Actions

    public struct Context: Sendable {
        public var store: any CalendarStore
        public var clock: Clock
        /// Animation (`.reorder`), haptics and toasts.
        public var effects: EngineEffects

        public init(store: any CalendarStore, clock: Clock, effects: EngineEffects) {
            self.store = store
            self.clock = clock
            self.effects = effects
        }

        var showToast: ShowToastAction { effects.showToast }
        func animate(_ body: () -> Void) { effects.animate(.reorder, body) }
    }

    /// Ticks or unticks a task. The row keeps its place for `settleDelay`, then sinks.
    public func toggleDone(_ task: CalTask, in ctx: Context) {
        guard let current = ctx.store.task(id: task.id) else { return }
        openSwipe = nil
        // Keep the row where it was placed before this tap.
        if settling[current.id] == nil { settling[current.id] = current.isDone }
        var old = current
        ctx.animate { old = ctx.store.toggleDone(current) }
        ctx.effects.haptic(.tap)
        scheduleSettle(current.id, effects: ctx.effects)

        guard !old.isDone else { return }
        let store = ctx.store
        ctx.showToast(Toast(
            TasksCopy.l("Done “%@”"),
            subject: old.title,
            actionTitle: TasksCopy.l("Undo"),
            categoryID: old.categoryID
        ) { [weak self] in
            ctx.animate {
                self?.clearSettle(old.id)
                store.save(old)
            }
        })
    }

    public func moveToTomorrow(_ task: CalTask, in ctx: Context) {
        move(task, to: ctx.clock.day(ctx.clock.today, plus: 1), in: ctx)
    }

    /// Moves a task to `day` (nil = Someday) with an Undo toast.
    public func move(_ task: CalTask, to day: Date?, in ctx: Context) {
        guard var updated = ctx.store.task(id: task.id) else { return }
        openSwipe = nil
        updated.dueDay = day.map { ctx.clock.startOfDay($0) }
        if updated.dueDay == nil { updated.dueTime = nil; updated.alertOffset = nil }
        var old: CalTask?
        ctx.animate { old = ctx.store.save(updated) }
        guard let old else { return }
        ctx.effects.haptic(.tap)
        let text: String
        if let day = updated.dueDay {
            switch ctx.clock.daysBetween(ctx.clock.today, day) {
            case 0: text = ToastCopy.fill(TasksCopy.l("Moved “%@” to today"), title: old.title)
            case 1: text = ToastCopy.fill(TasksCopy.l("Moved “%@” to tomorrow"), title: old.title)
            default:
                text = ToastCopy.fill(TasksCopy.l("toast.movedToDate"), title: old.title,
                                      date: ctx.clock.format.dayMonth(day))
            }
        } else {
            text = ToastCopy.fill(TasksCopy.l("Moved “%@” to Someday"), title: old.title)
        }
        let store = ctx.store
        ctx.showToast(Toast(text, subject: old.title, actionTitle: TasksCopy.l("Undo"),
                            categoryID: old.categoryID) {
            ctx.animate { store.save(old) }
        })
    }

    public func duplicate(_ task: CalTask, in ctx: Context) {
        guard let source = ctx.store.task(id: task.id) else { return }
        openSwipe = nil
        var copy = source
        copy.id = UUID()
        copy.isDone = false
        copy.doneAt = nil
        // Right after the original among tasks of the same day, before whatever came next there
        // (an earlier copy included), so copies keep a stable order (EL-17).
        let next = ctx.store.tasks
            .filter { $0.id != source.id && $0.dueDay == source.dueDay && $0.order > source.order }
            .map(\.order).min() ?? source.order + 1
        copy.order = (source.order + next) / 2
        ctx.animate { ctx.store.save(copy) }
        ctx.effects.haptic(.tap)
        let store = ctx.store
        ctx.showToast(Toast(
            TasksCopy.l("Duplicated “%@”"),
            subject: source.title,
            actionTitle: TasksCopy.l("Undo"),
            categoryID: source.categoryID
        ) {
            ctx.animate { store.delete(copy) }
        })
    }

    public func delete(_ task: CalTask, in ctx: Context) {
        guard let current = ctx.store.task(id: task.id) else { return }
        openSwipe = nil
        clearSettle(current.id)
        var deleted: CalTask?
        ctx.animate { deleted = ctx.store.delete(current) }
        guard let deleted else { return }
        ctx.effects.haptic(.success)
        let store = ctx.store
        ctx.showToast(Toast(
            TasksCopy.l("Deleted “%@”"),
            subject: deleted.title,
            actionTitle: TasksCopy.l("Undo"),
            categoryID: deleted.categoryID
        ) {
            ctx.animate { store.save(deleted) }
        })
    }

    // MARK: Settling

    private func scheduleSettle(_ id: UUID, effects: EngineEffects) {
        settleTasks[id]?.cancel()
        let delay = settleDelay
        settleTasks[id] = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            effects.animate(.reorder) { self?.clearSettle(id) }
        }
    }

    /// Lets a ticked row sink now (tests, Undo).
    public func clearSettle(_ id: UUID) {
        settleTasks[id]?.cancel()
        settleTasks[id] = nil
        settling[id] = nil
    }

    public func settleAll() {
        for id in settling.keys { clearSettle(id) }
    }
}

/// Fills a toast template around its subject (`Toast.subjectToken`, which the toast host fills
/// later, maybe truncated): `{date}` → the date, then Korean particles (`을(를)`, `(으)로`) follow
/// the full title and the date. Other languages have no markers.
public enum ToastCopy {
    public static func fill(_ template: String, title: String, date: String? = nil) -> String {
        let text = date.map { Localizer.fill(template, ["date": $0]) } ?? template
        return Hangul.resolveParticles(text, substitutions: [Toast.subjectToken: title])
    }
}
