import Foundation
import Observation
import CalCore

/// Pages inside Settings.
public enum SettingsRoute: Hashable, Sendable {
    case categories, calendars, licences, deleteAccount, weather
}

/// Cal's web pages: the static site in `site/`, served by GitHub Pages. The one place to change
/// them. `<GITHUB_USER>` is a placeholder: `tools/site/fill.sh` puts in the real account.
public enum SettingsLinks {
    /// Root of the site (App Store Connect "Marketing URL").
    public static let siteRoot = "https://<GITHUB_USER>.github.io/cal/"
    /// Marketing page.
    public static let marketing = page("")
    /// Help, contact and feedback (App Store Connect "Support URL").
    public static let support = page("support/")
    /// Privacy policy (App Store Connect "Privacy Policy URL").
    public static let privacy = page("privacy/")

    /// The placeholder makes the URL invalid, so it's percent-encoded until it's filled in.
    private static func page(_ path: String) -> URL {
        let raw = siteRoot + path
        return URL(string: raw) ?? URL(string: raw.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed)!)!
    }
}

/// A file handed to the share sheet (diagnostics export).
public struct SharedFile: Identifiable, Sendable {
    public let url: URL
    public var id: URL { url }
    public init(url: URL) { self.url = url }
}

// MARK: - iCloud row

/// What the iCloud row says, per state. Every problem state says what happens to the user's
/// changes and, when there is one, what they can do.
public enum SyncCopy {
    public static func label(_ status: SyncStatus, _ copy: Copy) -> String {
        switch status {
        case .off: copy("Off")
        case .restricted: copy("Restricted")
        case .syncing: copy("Syncing…")
        case .upToDate: copy("Up to date")
        case .paused: copy("Paused")
        case .offline: copy("Waiting")
        case .storageFull: copy("Storage full")
        case .needsSignIn: copy("Sign in needed")
        case .restartNeeded: copy("Reopen Cal")
        case .storageUnavailable: copy("Not saving")
        }
    }

    /// States where sync isn't working and the user may want to act.
    public static func isProblem(_ status: SyncStatus) -> Bool {
        switch status {
        case .storageFull, .needsSignIn, .storageUnavailable, .restricted: true
        default: false
        }
    }

    public static func explanation(_ status: SyncStatus, _ copy: Copy) -> String? {
        switch status {
        case .off:
            copy("Plans stay on this iPhone. To sync, sign in to iCloud in Settings and turn it on for Cal.")
        case .restricted:
            copy("iCloud is restricted on this iPhone, for example by Screen Time. Plans stay on this iPhone.")
        case .paused:
            copy("Your changes are saved on this iPhone. Cal will try again on its own.")
        case .offline:
            copy("No connection right now. Your changes are saved and sync when you’re back online.")
        case .storageFull:
            copy("Your iCloud storage is full. Changes stay on this iPhone until there’s room. Manage storage in Settings › your name › iCloud.")
        case .needsSignIn:
            copy("iCloud needs you to sign in again. Open Settings › your name. Your changes are saved meanwhile.")
        case .restartNeeded:
            copy("iCloud is ready. Reopen Cal to start syncing.")
        case .storageUnavailable:
            copy("Cal couldn’t open its storage, so changes made now won’t be kept. Restart your iPhone and open Cal again.")
        case .syncing, .upToDate:
            nil
        }
    }
}

// MARK: - Home

/// Settings' first page: option lists and their labels, the notifications warning, the diagnostics
/// row, the name in the account card. Lives as `@State` in `SettingsHome`.
@Observable
public final class SettingsHomeModel {
    /// Notification permission was refused (checked on appear, on return, and when the switch flips).
    public var notificationsDenied: Bool
    /// Notification permission is granted (false while iOS hasn't asked yet, or refused).
    public var notificationsAllowed = false
    /// Diagnostics row: always in Debug builds; in Release after a long press on the version line.
    public var showsDiagnostics: Bool
    public private(set) var isExporting = false
    /// The exported diagnostics file, for the share sheet.
    public var exportedFile: SharedFile?

    public init(notificationsDenied: Bool = false, showsDiagnostics: Bool = SettingsHomeModel.debugBuild) {
        self.notificationsDenied = notificationsDenied
        self.showsDiagnostics = showsDiagnostics
    }

    public static let alertOptions: [TimeInterval?] = [nil, 0, 300, 600, 900, 1800, 3600, 86_400]
    public static let weekStartOptions: [Int?] = [nil, 1, 2, 7]
    public static let lengthOptions: [TimeInterval] = [900, 1800, 2700, 3600, 5400, 7200]

    #if DEBUG
    public static let debugBuild = true
    #else
    public static let debugBuild = false
    #endif

    /// "1.0 (12)" from the main bundle.
    public static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    // MARK: State

    /// The "Notifications are off" card shows: the switch is on but iOS refuses.
    public func showsNotificationsNotice(_ prefs: Prefs) -> Bool {
        notificationsDenied && prefs.notifications
    }

    /// Settings › Notifications shows on: the user wants them and iOS allows them.
    public func notificationsOn(_ prefs: Prefs) -> Bool {
        prefs.notifications && notificationsAllowed
    }

    // MARK: Intents

    public func checkNotifications(_ services: SettingsServices) async {
        let status = await services.notificationsAllowed()
        notificationsDenied = status == false
        notificationsAllowed = status == true
    }

    /// Settings › Notifications (alerts and the morning summary): saves at once; turning it on asks
    /// iOS for permission (the first time; after a refusal the notice links to iOS Settings).
    public func setNotifications(_ on: Bool, prefsStore: PrefsStore, services: SettingsServices) {
        prefsStore.prefs.notifications = on
        guard on else { return }
        Task {
            let allowed = await services.requestNotifications()
            notificationsAllowed = allowed
            notificationsDenied = !allowed
        }
    }

    /// Under "Notifications": what it brings (the 7:30 summary and alerts), or that iOS has them off.
    public func notificationsSubtitle(_ prefs: Prefs, clock: Clock) -> String {
        let copy = clock.copy
        if notificationsDenied && prefs.notifications {
            return copy("Notifications are off for Cal.")
        }
        return copy("Today’s plan every morning at %@, plus your alerts", clock.format.time(minutes: 450))
    }

    /// "Export diagnostics": builds the file once at a time, then raises the share sheet.
    public func exportDiagnostics(_ action: ExportDiagnosticsAction) {
        guard !isExporting else { return }
        isExporting = true
        Task {
            exportedFile = await action().map(SharedFile.init)
            isExporting = false
        }
    }

    /// Long press on the version line (Release builds).
    public func revealDiagnostics() { showsDiagnostics = true }

    /// The account card's name field: at most `nameLimit` characters while typing.
    public static let nameLimit = 24

    /// A name as it is saved: spaces collapsed, at most `nameLimit` characters (D-12). The engine
    /// enforces the cap, whatever the field or Sign in with Apple hands it (EL-11).
    public static func cleanName(_ raw: String) -> String {
        let flat = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(flat.prefix(nameLimit)).trimmingCharacters(in: .whitespaces)
    }

    /// Commits the typed name (spaces collapsed, capped); nothing is written when it didn't change.
    public static func commitName(_ draft: String, prefsStore: PrefsStore) {
        let clean = cleanName(draft)
        if clean != prefsStore.prefs.name { prefsStore.prefs.name = clean }
    }

    /// Sign in with Apple gave a first name: use it (capped) when no name is saved yet.
    public static func adoptSignInName(_ given: String?, prefsStore: PrefsStore) {
        guard let given, prefsStore.prefs.name.isEmpty else { return }
        let clean = cleanName(given)
        if !clean.isEmpty { prefsStore.prefs.name = clean }
    }

    // MARK: Words

    /// "Settings." / "Make it yours, Noor."
    public static func headline(firstName: String?, copy: Copy) -> (title: String, detail: String) {
        let second: String = if let firstName {
            copy("Make it yours, %@.", firstName)
        } else {
            copy("Make it yours.")
        }
        return (copy("Settings."), second)
    }

    /// "3 categories" for the dots' VoiceOver label.
    public static func categoriesLabel(_ count: Int, copy: Copy) -> String {
        copy("%lld categories", count)
    }

    /// Standalone weekday name in the clock's language (1 = Sunday).
    public static func weekdayName(_ weekday: Int, clock: Clock) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = clock.locale
        return calendar.standaloneWeekdaySymbols[(weekday - 1) % 7]
    }

    public static func weekStartLabel(_ day: Int?, clock: Clock) -> String {
        guard let day else { return clock.copy("Automatic") }
        return weekdayName(day, clock: clock)
    }

    /// Settings › Display › Temperature: System / Celsius (°C) / Fahrenheit (°F).
    public static func temperatureLabel(_ unit: TemperatureUnit, copy: Copy) -> String {
        switch unit {
        case .system: copy("System")
        case .celsius: copy("Celsius (°C)")
        case .fahrenheit: copy("Fahrenheit (°F)")
        }
    }

    /// The Weather row's value: On / Off.
    public static func weatherValue(_ prefs: Prefs, copy: Copy) -> String {
        prefs.showWeather ? copy("On") : copy("Off")
    }

    public static func appearanceLabel(_ appearance: Appearance, copy: Copy) -> String {
        switch appearance {
        case .system: copy("System")
        case .light: copy("Light")
        case .dark: copy("Dark")
        }
    }

    public static func hourLabel(_ is24: Bool, copy: Copy) -> String {
        is24 ? copy("24-hour") : copy("12-hour")
    }

    /// The Calendars row's value: the access state, or the first two shown calendars.
    public static func calendarsSummary(_ services: SettingsServices, copy: Copy) -> String {
        switch services.calendarAccess() {
        case .notDetermined: return copy("Off")
        case .denied: return copy("No access")
        case .writeOnly: return copy("Add only")
        case .restricted: return copy("Restricted")
        case .fullAccess:
            let hidden = services.hiddenCalendarIDs()
            let shown = services.calendars().filter { !hidden.contains($0.id) }.map(\.title)
            if shown.isEmpty { return copy("None shown") }
            let names = shown.count == 1 ? shown[0] : copy("%1$@, %2$@", shown[0], shown[1])
            return names + (shown.count > 2 ? " +\(shown.count - 2)" : "")
        }
    }
}

// MARK: - Calendars page

/// Settings › Calendars: which card or list shows for the access state, and the access prompt.
@Observable
public final class CalendarsPageModel {
    /// The system prompt is up: the button waits.
    public private(set) var isAsking = false

    public init() {}

    /// What the page shows for `access`.
    public enum Content: Hashable, Sendable {
        /// The calendar list, grouped by account, and (when supported) where new events go.
        case list
        /// Not asked yet: explain, then show the system prompt.
        case ask
        /// Add-only or refused: explain, link to iOS Settings.
        case openSettings(CalendarPermission)
        /// Screen Time or a profile: explain, no way out.
        case restricted
    }

    public static func content(for access: CalendarPermission) -> Content {
        switch access {
        case .fullAccess: .list
        case .notDetermined: .ask
        case .writeOnly, .denied: .openSettings(access)
        case .restricted: .restricted
        }
    }

    /// Account names in first-seen order ("iCloud", "Work", "Other").
    public static func sources(_ calendars: [SettingsCalendar]) -> [String] {
        calendars.reduce(into: [String]()) { if !$0.contains($1.sourceTitle) { $0.append($1.sourceTitle) } }
    }

    /// Calendars that can take new events.
    public static func destinations(_ calendars: [SettingsCalendar]) -> [SettingsCalendar] {
        calendars.filter { !$0.isReadOnly }
    }

    /// "Allow access". A second tap while the system prompt is coming does nothing (EL-14).
    public func requestAccess(_ services: SettingsServices) {
        guard !isAsking else { return }
        isAsking = true
        Task {
            _ = await services.requestCalendarAccess()
            isAsking = false
        }
    }
}

// MARK: - Onboarding

/// The four welcome screens (owner-approved design, canvas "온보딩 시안", 2026-12-14): the day in a
/// sentence, the three views, the user's calendars, then Sign in with Apple and notifications.
/// No name step: Today no longer greets by name, and Sign in with Apple fills it in.
public enum OnboardingStep: Int, CaseIterable, Sendable {
    case intro, views, calendars, finish

    public var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
    public var previous: OnboardingStep? { OnboardingStep(rawValue: rawValue - 1) }
    /// Steps 1–3 show Skip (straight to Today, nothing asked); the last one ends with Start planning.
    public var showsSkip: Bool { self != .finish }
}

/// The calendars step: what happened to "Connect calendars".
public enum OnboardingCalendars: Equatable, Sendable {
    /// Not asked yet (or the user moved on with Not now).
    case idle
    /// The system prompt is up.
    case asking
    /// Full access: the user's calendars show in Cal.
    case connected
    /// Refused (now or before): Settings can turn it on later.
    case denied

    /// After an answer the buttons become Continue.
    public var isAnswered: Bool { self == .connected || self == .denied }
}

/// Welcome screens' state: the step, the direction of the last move, the calendar answer and the
/// notifications switch. Permissions are asked only from their own controls (calendar access from
/// "Connect calendars", notifications from the switch); location is never asked here.
@Observable
public final class OnboardingModel {
    public var step: OnboardingStep
    /// The last move went forward (the slide direction).
    public private(set) var forward = true
    public private(set) var calendars: OnboardingCalendars = .idle
    /// The notifications switch is Settings › Notifications itself: same pref, same permission
    /// state, same request (today-weather's decision, 2026-12-14).
    public let notifications = SettingsHomeModel(showsDiagnostics: false)

    public init(step: OnboardingStep = .intro) {
        self.step = step
    }

    /// Records the direction of the coming move, before it animates: the leaving page reads it.
    public func aim(at next: OnboardingStep) {
        forward = next.rawValue >= step.rawValue
    }

    /// Moves to `next`; run it inside the view's animation.
    public func go(to next: OnboardingStep) {
        aim(at: next)
        step = next
    }

    /// On appear: whether calendars are already connected (welcome screen again after Delete
    /// account), and the notification permission, so the switch shows what Settings shows.
    public func appear(_ services: SettingsServices) async {
        if services.calendarAccess() == .fullAccess { calendars = .connected }
        await notifications.checkNotifications(services)
    }

    /// "Connect calendars": the system prompt (first time only), then the answer. A second tap
    /// while the prompt is coming does nothing.
    public func connectCalendars(_ services: SettingsServices) async {
        guard calendars == .idle else { return }
        calendars = .asking
        let access = await services.requestCalendarAccess()
        calendars = access == .fullAccess ? .connected : .denied
    }

    /// The switch reads on only when the user wants notifications and iOS allows them.
    public func notificationsOn(_ prefs: Prefs) -> Bool { notifications.notificationsOn(prefs) }

    /// The switch: saves at once; turning it on asks iOS (the first time).
    public func setNotifications(_ on: Bool, prefsStore: PrefsStore, services: SettingsServices) {
        notifications.setNotifications(on, prefsStore: prefsStore, services: services)
    }

    /// Under the switch: the 7:30 summary and alerts, or that iOS has them off.
    public func notificationsSubtitle(_ prefs: Prefs, clock: Clock) -> String {
        notifications.notificationsSubtitle(prefs, clock: clock)
    }

    /// Under the calendars step's buttons once answered. `count`: the user's calendars Cal can show.
    public static func calendarsResult(_ state: OnboardingCalendars, count: Int, copy: Copy) -> String? {
        switch state {
        case .idle, .asking: nil
        case .connected: count > 0 ? copy("%lld calendars connected.", count) : copy("Calendars connected.")
        case .denied: copy("You can turn this on in Settings any time.")
        }
    }

    /// Whether plans go to iCloud on this iPhone (an iCloud account with iCloud on for Cal).
    public static func usesICloud(_ status: SyncStatus) -> Bool {
        switch status {
        case .off, .restricted, .storageUnavailable: false
        case .syncing, .upToDate, .paused, .offline, .storageFull, .needsSignIn, .restartNeeded: true
        }
    }

    /// Under Sign in with Apple: it's optional. Only claims iCloud when it's on (D-18/D-19).
    /// "Apple\u{2060}로": a word joiner keeps the Korean particle with the word (no "Apple / 로" break).
    public static func appleStepBody(_ copy: Copy, iCloud: Bool) -> String {
        iCloud
            ? copy("Optional. Your plans live in your own iCloud either way, and your email stays private.")
            : copy("Optional. Your plans stay on this iPhone either way, and sync with iCloud once it’s on. Your email stays private.")
    }
}

// MARK: - Delete account

/// Settings › Delete account: the iCloud caveat and the delete itself.
@Observable
public final class DeleteAccountModel {
    /// The delete is running: the hold button shows "Deleting…" and ignores more holds.
    public private(set) var isDeleting = false

    public init() {}

    /// When iCloud can't be reached now, the iCloud copy goes later; say so before, not after.
    public static func iCloudNote(_ status: SyncStatus, copy: Copy) -> String? {
        switch status {
        case .syncing, .upToDate, .storageUnavailable:
            return nil
        case .off, .restricted, .restartNeeded:
            return copy("iCloud is off right now. If Cal synced before, its copy in iCloud is deleted the next time Cal opens with iCloud on.")
        case .paused, .offline, .storageFull, .needsSignIn:
            return copy("iCloud can’t be reached right now, so its copy is deleted as soon as Cal connects again.")
        }
    }

    /// The farewell line after a delete.
    public static func farewell(_ outcome: AccountDeletionOutcome, copy: Copy) -> String {
        outcome == .deleted
            ? copy("Your account is deleted.")
            : copy("Deleted. iCloud’s copy goes when Cal reconnects.")
    }

    /// Deletes everything, resets the prefs and says goodbye: on the welcome screen when there is
    /// an account (its own toast host), else as a toast. A failure says so and allows a retry.
    public func delete(services: SettingsServices, prefsStore: PrefsStore, account: AccountStore?, clock: Clock,
                       showToast: ShowToastAction, onDeleted: @escaping () -> Void) {
        guard !isDeleting else { return }
        isDeleting = true
        let copy = clock.copy
        Task {
            do {
                let outcome = try await services.performAccountDeletion()
                prefsStore.prefs = Prefs()
                let message = Self.farewell(outcome, copy: copy)
                // The account goes with the data, whatever view started this (EL-15b).
                account?.reset()
                if let account { account.farewellMessage = message } else { showToast(Toast(message)) }
                onDeleted()
            } catch {
                isDeleting = false
                showToast(Toast(copy("Couldn’t delete. Try again.")))
            }
        }
    }
}

/// Settings › Weather (canvas board 13): show weather, the location permission and what to do about it.
public enum WeatherSettings {
    public enum LocationAction: Equatable, Sendable {
        /// Not asked yet: "Allow now" shows the system prompt.
        case ask
        /// Denied: "Turn on in iPhone Settings".
        case openSettings
        case none
    }

    public static func permissionLabel(_ permission: LocationPermission, copy: Copy) -> String {
        switch permission {
        case .notAsked: copy("Not asked")
        case .allowed: copy("Allowed")
        case .denied: copy("Denied")
        }
    }

    /// The line under the permission row.
    public static func permissionDetail(_ permission: LocationPermission, copy: Copy) -> String {
        switch permission {
        case .notAsked: copy("Today shows a “See weather here” button once. Allowing here asks the same question.")
        case .allowed: copy("Approximate location, only while you use Cal. Used only to fetch the weather, never saved.")
        case .denied: copy("Location is off for Cal, so the weather can’t show.")
        }
    }

    public static func action(_ permission: LocationPermission) -> LocationAction {
        switch permission {
        case .notAsked: .ask
        case .denied: .openSettings
        case .allowed: .none
        }
    }
}
