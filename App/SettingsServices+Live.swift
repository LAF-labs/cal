import FeatureSettings
import CalData

// iCloud states (restricted, offline, storage full, sign-in needed, storage unavailable) and
// Delete account through `CalDataStack.deleteAccount()` (also erases Cal's iCloud zone; guideline 5.1.1(v)).

extension SettingsServices {
    /// Settings' data hooks, backed by CalData.
    static func live(_ data: CalDataStack) -> SettingsServices {
        SettingsServices(
            syncStatus: { SyncStatus(data.sync) },
            calendarAccess: { CalendarPermission(rawValue: data.store.calendarAccess.rawValue) ?? .denied },
            requestCalendarAccess: {
                CalendarPermission(rawValue: await data.store.requestCalendarAccess().rawValue) ?? .denied
            },
            calendars: {
                data.store.externalCalendars.map {
                    SettingsCalendar(id: $0.id, title: $0.title, sourceTitle: $0.sourceTitle,
                                     colorHex: $0.colorHex, isReadOnly: $0.isReadOnly)
                }
            },
            hiddenCalendarIDs: { data.store.hiddenCalendarIDs },
            setCalendarHidden: { id, hidden in
                if hidden { data.store.hiddenCalendarIDs.insert(id) } else { data.store.hiddenCalendarIDs.remove(id) }
            },
            defaultCalendarID: { data.store.defaultCalendarID },
            setDefaultCalendarID: { data.store.defaultCalendarID = $0 },
            notificationsAllowed: {
                switch await data.notifications.authorizationStatus() {
                case .notDetermined: nil
                case .denied: false
                default: true
                }
            },
            requestNotifications: { await data.notifications.requestAuthorization() },
            deleteAllData: { try data.deleteAccountData() },
            deleteAccount: {
                switch try await data.deleteAccount() {
                case .erased, .notNeeded: .deleted
                case .pending: .deletedCloudPending
                }
            }
        )
    }
}

extension SyncStatus {
    /// CalData's sync state (+ why it's off / what failed) → what Settings shows.
    @MainActor
    init(_ sync: SyncMonitor) {
        switch sync.state {
        case .iCloudOff:
            switch sync.offReason {
            case .restricted?: self = .restricted
            case .storageUnavailable?: self = .storageUnavailable
            case .noAccount?, nil: self = .off
            }
        case .checking, .syncing: self = .syncing
        case .upToDate: self = .upToDate
        case .failed(.quotaExceeded): self = .storageFull
        case .failed(.networkUnavailable): self = .offline
        case .failed(.accountTemporarilyUnavailable): self = .needsSignIn
        case .failed: self = .paused
        case .restartNeeded: self = .restartNeeded
        }
    }
}
