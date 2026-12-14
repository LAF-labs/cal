import Foundation
import Observation
import CalCore

/// Everything Settings needs from the data layer, as plain values and closures.
///
/// Features never import CalData, so the App builds one of these from `CalDataStack` and injects it
/// with `.environment(\.settingsServices, …)`. Closures that read `@Observable` state (sync state,
/// calendar access, calendar list) are called from `body`, so SwiftUI keeps the rows live.
public struct SettingsServices: Sendable {
    // MARK: iCloud

    /// iCloud sync state for the About row.
    public var syncStatus: @MainActor () -> SyncStatus

    // MARK: Calendars (EventKit)

    public var calendarAccess: @MainActor () -> CalendarPermission
    /// Shows the system prompt the first time; afterwards returns the current state.
    public var requestCalendarAccess: @MainActor () async -> CalendarPermission
    public var calendars: @MainActor () -> [SettingsCalendar]
    public var hiddenCalendarIDs: @MainActor () -> Set<String>
    public var setCalendarHidden: @MainActor (_ id: String, _ hidden: Bool) -> Void
    /// Where new events go: nil = Cal's own store. Leave both nil when the data layer can't
    /// create events in other calendars yet; the "New events go to" group is then hidden.
    public var defaultCalendarID: (@MainActor () -> String?)?
    public var setDefaultCalendarID: (@MainActor (String?) -> Void)?

    // MARK: Notifications

    /// Current permission: true = allowed, false = denied, nil = not asked yet.
    public var notificationsAllowed: @MainActor () async -> Bool?
    /// Shows the system prompt (first time only); returns whether alerts can be delivered.
    public var requestNotifications: @MainActor () async -> Bool

    // MARK: Weather

    /// Location permission for the Today weather (Settings › Weather). The App reads it from
    /// `TodayWeather`; the default says not asked.
    public var locationPermission: @MainActor () -> LocationPermission = { .notAsked }
    /// The system prompt (approximate location), then a forecast; returns the answer.
    public var requestLocation: @MainActor () async -> LocationPermission = { .notAsked }
    /// The weather data's legal page (WeatherKit attribution).
    public var weatherLegalURL: @MainActor () -> URL = { WeatherCredit.apple.legalPageURL }

    // MARK: Account

    /// Deletes every app-owned record here and in iCloud, synced prefs and pending notifications.
    /// Used when `deleteAccount` is nil.
    public var deleteAllData: @MainActor () throws -> Void
    /// Delete account, including Cal's zone in the user's iCloud. Preferred over `deleteAllData`.
    public var deleteAccount: (@MainActor () async throws -> AccountDeletionOutcome)?

    public init(
        syncStatus: @escaping @MainActor () -> SyncStatus,
        calendarAccess: @escaping @MainActor () -> CalendarPermission,
        requestCalendarAccess: @escaping @MainActor () async -> CalendarPermission,
        calendars: @escaping @MainActor () -> [SettingsCalendar],
        hiddenCalendarIDs: @escaping @MainActor () -> Set<String>,
        setCalendarHidden: @escaping @MainActor (String, Bool) -> Void,
        defaultCalendarID: (@MainActor () -> String?)? = nil,
        setDefaultCalendarID: (@MainActor (String?) -> Void)? = nil,
        notificationsAllowed: @escaping @MainActor () async -> Bool?,
        requestNotifications: @escaping @MainActor () async -> Bool,
        deleteAllData: @escaping @MainActor () throws -> Void,
        deleteAccount: (@MainActor () async throws -> AccountDeletionOutcome)? = nil
    ) {
        self.syncStatus = syncStatus
        self.calendarAccess = calendarAccess
        self.requestCalendarAccess = requestCalendarAccess
        self.calendars = calendars
        self.hiddenCalendarIDs = hiddenCalendarIDs
        self.setCalendarHidden = setCalendarHidden
        self.defaultCalendarID = defaultCalendarID
        self.setDefaultCalendarID = setDefaultCalendarID
        self.notificationsAllowed = notificationsAllowed
        self.requestNotifications = requestNotifications
        self.deleteAllData = deleteAllData
        self.deleteAccount = deleteAccount
    }

    /// Runs Delete account with whichever hook the App provided.
    public func performAccountDeletion() async throws -> AccountDeletionOutcome {
        if let deleteAccount { return try await deleteAccount() }
        try deleteAllData()
        return .deleted
    }

    public var supportsDefaultCalendar: Bool { defaultCalendarID != nil && setDefaultCalendarID != nil }
}

/// iCloud sync state, mirrored from CalData's `SyncState` (+ `SyncProblem`, `ICloudOffReason`) by the App.
public enum SyncStatus: Hashable, Sendable {
    /// No iCloud account, or iCloud is off for Cal: data stays on this iPhone.
    case off
    /// iCloud is blocked on this iPhone (Screen Time, a management profile).
    case restricted
    case syncing
    case upToDate
    /// The last sync failed for an unknown reason; CloudKit retries on its own.
    case paused
    /// Offline or CloudKit busy; resumes with the connection.
    case offline
    /// The user's iCloud storage is full.
    case storageFull
    /// The iCloud account needs the user to sign in again in Settings.
    case needsSignIn
    /// iCloud became available after launch; it's picked up on next launch.
    case restartNeeded
    /// Cal couldn't open its storage and runs from memory this launch (changes won't be kept).
    case storageUnavailable
}

/// How Delete account went (mirrors CalData's `CloudErasure`).
public enum AccountDeletionOutcome: Hashable, Sendable {
    /// Gone from this iPhone and from iCloud (or iCloud was never used).
    case deleted
    /// Gone from this iPhone; the iCloud copy is removed the next time Cal reaches iCloud.
    case deletedCloudPending
}

/// EventKit permission, mirrored from CalData's `CalendarAccess`.
public enum CalendarPermission: String, Hashable, Sendable {
    case notDetermined, fullAccess, writeOnly, denied, restricted
}

/// One EventKit calendar, mirrored from CalData's `ExternalCalendar`.
public struct SettingsCalendar: Identifiable, Hashable, Sendable {
    public var id: String
    public var title: String
    /// Account name ("iCloud", "Gmail", "Work").
    public var sourceTitle: String
    /// "#RRGGBB".
    public var colorHex: String
    public var isReadOnly: Bool

    public init(id: String, title: String, sourceTitle: String, colorHex: String, isReadOnly: Bool) {
        self.id = id
        self.title = title
        self.sourceTitle = sourceTitle
        self.colorHex = colorHex
        self.isReadOnly = isReadOnly
    }

    /// The colour as 0…1 red, green, blue; nil when `colorHex` doesn't parse (drawn grey).
    public var rgb: (red: Double, green: Double, blue: Double)? {
        let hex = colorHex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard let value = UInt32(hex, radix: 16) else { return nil }
        return (Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255)
    }
}

// MARK: - Previews and tests

extension SettingsServices {
    /// Does nothing; Settings shows "not asked" states. The environment default.
    public static let placeholder = SettingsServices(
        syncStatus: { .off },
        calendarAccess: { .notDetermined },
        requestCalendarAccess: { .notDetermined },
        calendars: { [] },
        hiddenCalendarIDs: { [] },
        setCalendarHidden: { _, _ in },
        notificationsAllowed: { nil },
        requestNotifications: { false },
        deleteAllData: {}
    )

    /// A working in-memory stand-in for previews, snapshot tests and sample-data screenshots.
    /// Sample calendar names follow `locale` (EN / KO).
    public static func preview(
        sync: SyncStatus = .upToDate,
        access: CalendarPermission = .fullAccess,
        calendars: [SettingsCalendar]? = nil,
        hidden: Set<String> = ["birthdays"],
        notifications: Bool? = true,
        locale: Locale = .current
    ) -> SettingsServices {
        let calendars = calendars ?? SettingsCalendar.samples(locale: locale)
        let state = PreviewState(access: access, hidden: hidden)
        return SettingsServices(
            syncStatus: { sync },
            calendarAccess: { state.access },
            requestCalendarAccess: { state.access = .fullAccess; return .fullAccess },
            calendars: { state.access == .fullAccess ? calendars : [] },
            hiddenCalendarIDs: { state.hidden },
            setCalendarHidden: { id, hidden in
                if hidden { state.hidden.insert(id) } else { state.hidden.remove(id) }
            },
            defaultCalendarID: { state.defaultCalendar },
            setDefaultCalendarID: { state.defaultCalendar = $0 },
            notificationsAllowed: { notifications },
            requestNotifications: { notifications ?? true },
            deleteAllData: {}
        )
    }

    @MainActor @Observable
    final class PreviewState {
        var access: CalendarPermission
        var hidden: Set<String>
        var defaultCalendar: String?
        init(access: CalendarPermission, hidden: Set<String>) {
            self.access = access
            self.hidden = hidden
        }
    }
}

extension SettingsCalendar {
    /// Sample calendars with names in `locale`'s language (`sample.*` in the `Settings` table).
    public static func samples(locale: Locale = .current) -> [SettingsCalendar] {
        let l = Localizer(locale: locale, bundle: .module, table: "Settings")
        return samples.map { calendar in
            var c = calendar
            c.title = l("sample." + (calendar.id == "work" ? "Calendar" : calendar.title))
            c.sourceTitle = calendar.sourceTitle == "iCloud" ? "iCloud" : l("sample." + calendar.sourceTitle)
            return c
        }
    }

    public static let samples: [SettingsCalendar] = [
        .init(id: "home", title: "Home", sourceTitle: "iCloud", colorHex: "#34C759", isReadOnly: false),
        .init(id: "family", title: "Family", sourceTitle: "iCloud", colorHex: "#FF9500", isReadOnly: false),
        .init(id: "work", title: "Calendar", sourceTitle: "Work", colorHex: "#007AFF", isReadOnly: false),
        .init(id: "holidays", title: "Holidays", sourceTitle: "Other", colorHex: "#AF52DE", isReadOnly: true),
        .init(id: "birthdays", title: "Birthdays", sourceTitle: "Other", colorHex: "#8E8E93", isReadOnly: true),
    ]
}



// MARK: - Diagnostics

/// Builds the on-device diagnostics report (MetricKit payloads + Cal's log) and returns its file.
/// The App provides it; Settings › About shows "Export diagnostics" only when it's set.
public struct ExportDiagnosticsAction: Sendable {
    private let run: @MainActor @Sendable () async -> URL?
    public init(_ run: @escaping @MainActor @Sendable () async -> URL?) { self.run = run }
    @MainActor public func callAsFunction() async -> URL? { await run() }
}
