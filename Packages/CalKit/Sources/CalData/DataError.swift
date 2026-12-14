import Foundation
import CalCore

/// A failed write. The store has already rolled back; show `message` (e.g. as a toast).
public enum DataError: Error, Hashable, Sendable {
    /// SwiftData couldn't save (disk full, store corrupted, …).
    case saveFailed(String)
    /// The event's calendar is read-only (subscriptions, holidays, shared view-only).
    case readOnlyCalendar
    /// No full access to Calendars.
    case calendarAccessDenied
    /// The external event no longer exists (deleted elsewhere).
    case externalEventMissing
    /// EventKit refused the change.
    case externalSaveFailed(String)
    /// An invitation's title, time, details or repeat belong to its organizer (`CalEvent.isInvitation`).
    case invitationReadOnly

    public func message(locale: Locale = .current) -> String {
        let l = Localizer(locale: locale, bundle: .module, table: "Data")
        switch self {
        case .saveFailed: return l("Couldn’t save your change.")
        case .readOnlyCalendar: return l("This calendar is read-only.")
        case .calendarAccessDenied: return l("Allow calendar access to change this.")
        case .externalEventMissing: return l("This event no longer exists.")
        case .externalSaveFailed: return l("Couldn’t save to your calendar.")
        case .invitationReadOnly: return l("Only the organizer can change this invitation.")
        }
    }
}
