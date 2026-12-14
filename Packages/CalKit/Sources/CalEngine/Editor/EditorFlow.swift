import Foundation
import CalCore

// MARK: - Confirmation content

/// What the confirmation panel (discard / repeating-event scope) says and offers.
public struct EditorPromptContent: Equatable {
    public var title: String
    public var message: String
    public var buttons: [Button]

    public struct Button: Equatable, Identifiable {
        public enum Action: Hashable {
            /// Back to the sheet with the draft kept.
            case keepEditing
            /// Close and lose the changes.
            case discard
            /// Write (or delete) this many occurrences of the series.
            case scope(RecurrenceScope)
            /// Back to the sheet, nothing written.
            case cancel
        }

        /// How prominent the button is: `first` (the safe choice, top), `raised`, `quiet` (Cancel).
        public enum Emphasis: Hashable { case first, raised, quiet }

        public var action: Action
        public var title: String
        public var emphasis: Emphasis
        /// Drawn in the danger colour (Discard, the delete scopes).
        public var isDestructive: Bool
        public var id: Action { action }
    }
}

extension EditorModel {
    /// The open prompt's words and buttons (nil when none is up).
    public var promptContent: EditorPromptContent? {
        guard let prompt else { return nil }
        switch prompt {
        case .discard:
            let title = draft.trimmedTitle
            return EditorPromptContent(
                title: L.discardTitle,
                message: title.isEmpty ? L.discardBodyNew : L.discardBody(title),
                buttons: [
                    .init(action: .keepEditing, title: L.keepEditing, emphasis: .first, isDestructive: false),
                    .init(action: .discard, title: L.discard, emphasis: .raised, isDestructive: true),
                ])
        case .repeatSave, .repeatDelete, .repeatConvert:
            let destructive = prompt == .repeatDelete
            // A new repeat rule can't apply to one event alone (it would stop repeating).
            let ruleChange = prompt == .repeatSave && repeatRuleChanged
            var buttons: [EditorPromptContent.Button] = []
            if !ruleChange {
                buttons.append(.init(action: .scope(.thisEvent), title: L.thisEventOnly, emphasis: .first, isDestructive: destructive))
            }
            buttons.append(.init(action: .scope(.futureEvents), title: L.allFutureEvents,
                                 emphasis: ruleChange ? .first : .raised, isDestructive: destructive))
            buttons.append(.init(action: .scope(.allEvents), title: L.allEvents, emphasis: .raised, isDestructive: destructive))
            buttons.append(.init(action: .cancel, title: L.cancel, emphasis: .quiet, isDestructive: false))
            let title: String, message: String
            switch prompt {
            case .repeatSave:
                title = L.repeatSaveTitle
                message = ruleChange ? L.repeatRuleBody : L.repeatBody
            case .repeatDelete:
                title = isInvitation ? L.invitationDeleteTitle : L.repeatDeleteTitle
                message = isInvitation ? L.invitationDeleteBody : L.repeatBody
            default:
                title = L.repeatConvertTitle
                message = L.repeatConvertBody
            }
            return EditorPromptContent(title: title, message: message, buttons: buttons)
        case .invitationDelete:
            return EditorPromptContent(
                title: L.invitationDeleteTitle,
                message: L.invitationDeleteBody,
                buttons: [
                    .init(action: .scope(.allEvents), title: L.deleteEvent, emphasis: .first, isDestructive: true),
                    .init(action: .cancel, title: L.cancel, emphasis: .quiet, isDestructive: false),
                ])
        }
    }

    // MARK: Intents

    /// ✓ tapped. A repeating event asks the scope first (permission is asked once that's picked);
    /// otherwise the draft is written — after the notification prompt when this is the first save
    /// that schedules an alert — and `finish` gets the toast to show as the sheet closes.
    public func save(notifications: EditorNotifications, finish: @escaping @MainActor (Toast?) -> Void) {
        guard !isAskingPermission else { return }
        if isRecurring, canSave { _ = requestSave(); return }
        withPermission(notifications) {
            if case let .saved(toast) = self.requestSave() { finish(toast) }
        }
    }

    /// Delete tapped: a repeating event asks the scope first.
    public func delete(finish: @MainActor (Toast?) -> Void) {
        if case let .saved(toast) = requestDelete() { finish(toast) }
    }

    /// A prompt button was tapped. Returns true when the sheet should close without writing
    /// (Discard); writes go through `finish`.
    @discardableResult
    public func choose(_ action: EditorPromptContent.Button.Action, notifications: EditorNotifications,
                       finish: @escaping @MainActor (Toast?) -> Void) -> Bool {
        switch action {
        case .keepEditing, .cancel:
            prompt = nil
            return false
        case .discard:
            prompt = nil
            return true
        case .scope(let scope):
            if prompt == .invitationDelete {
                finish(remove(scope: nil))
            } else if prompt == .repeatDelete {
                finish(remove(scope: scope))
            } else {
                guard !isAskingPermission else { return false }
                withPermission(notifications) { finish(self.commit(scope: scope)) }
            }
            return false
        }
    }

    /// Reads notification permission (on appear, and on return from Settings).
    public func refreshNotifications(_ notifications: EditorNotifications) async {
        notificationStatus = await notifications.status()
    }

    /// Runs `write` now, or after the notification prompt when this save is the first to schedule
    /// an alert (the prompt then comes before the toast instead of hiding it and its Undo).
    private func withPermission(_ notifications: EditorNotifications, _ write: @escaping @MainActor () -> Void) {
        // Status not read yet (a fresh install saving at once): read it before deciding (EL-16).
        let unread = notificationStatus == .unknown && notifications.readsStatus
            && canSave && !isFinished && schedulesAlert
        guard asksPermissionBeforeSave || unread else { write(); return }
        isAskingPermission = true
        Task {
            if notificationStatus == .unknown { notificationStatus = await notifications.status() }
            if notificationStatus == .notDetermined { notificationStatus = await notifications.request() }
            isAskingPermission = false
            write()
        }
    }

    // MARK: Date panel

    /// Up to three timed events per shown day (the date panel's beads), from one store query for
    /// the whole grid.
    public func monthEvents(_ days: [Date]) -> [Date: [CalEvent]] {
        guard let first = days.first, let last = days.last else { return [:] }
        let events = store.events(in: DateInterval(start: first, end: clock.day(last, plus: 1)))
            .filter { !$0.isAllDay }
        guard !events.isEmpty else { return [:] }
        var out: [Date: [CalEvent]] = [:]
        for day in days {
            let end = clock.day(day, plus: 1)
            var hits: [CalEvent] = []
            for e in events where e.start < end && e.end > day {
                hits.append(e)
                if hits.count == 3 { break }
            }
            if !hits.isEmpty { out[day] = hits }
        }
        return out
    }
}

// MARK: - Time wheel

/// The time panel's wheel values.
public enum EditorTimeWheel {
    private static let gridMinutes: [Int] = (0..<12).map { $0 * 5 }

    /// The 5-minute rows, plus the real minute when it is off the grid (an EventKit event at 9:58),
    /// so the wheel agrees with the field. The extra row goes once the wheel moves to a grid minute (E-8).
    public static func minuteValues(for minute: Int) -> [Int] {
        guard minute % 5 != 0 else { return gridMinutes }
        return (gridMinutes + [minute]).sorted()
    }
}
