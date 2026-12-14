import Foundation
import Observation
import CalCore

/// Pages inside Settings.
public enum SettingsRoute: Hashable, Sendable {
    case categories, calendars, licences, deleteAccount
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
    /// Notification permission was refused (checked on appear, on return, and when the summary flips).
    public var notificationsDenied: Bool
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

    /// Alerts or the summary are on, so a denied permission matters.
    public static func needsNotifications(_ prefs: Prefs) -> Bool {
        prefs.morningSummary || prefs.defaultAlert != nil
    }

    /// The "Notifications are off" card shows.
    public func showsNotificationsNotice(_ prefs: Prefs) -> Bool {
        notificationsDenied && Self.needsNotifications(prefs)
    }

    // MARK: Intents

    public func checkNotifications(_ services: SettingsServices) async {
        notificationsDenied = await services.notificationsAllowed() == false
    }

    /// The summary switch: saves at once; turning it on asks for permission.
    public func setMorningSummary(_ on: Bool, prefsStore: PrefsStore, services: SettingsServices) {
        prefsStore.prefs.morningSummary = on
        guard on else { notificationsDenied = false; return }
        Task {
            let allowed = await services.requestNotifications()
            notificationsDenied = !allowed
        }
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

    /// Under "Morning summary": the time and what it is, or that notifications are off.
    public func summarySubtitle(_ prefs: Prefs, clock: Clock) -> String {
        let copy = clock.copy
        if notificationsDenied && prefs.morningSummary {
            return copy("Notifications are off for Cal.")
        }
        let time = clock.format.time(minutes: 450)
        return copy("%@ · today’s plan in one line", time)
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

/// The three welcome screens.
public enum OnboardingStep: Int, CaseIterable, Sendable { case name, apple, permissions }

/// Welcome screens' state: the step, the typed name, the direction of the last move.
@Observable
public final class OnboardingModel {
    public var step: OnboardingStep
    public var name: String
    /// The last move went forward (the slide direction).
    public private(set) var forward = true

    public init(step: OnboardingStep = .name, name: String = "") {
        self.step = step
        self.name = name
    }

    /// The name with spaces collapsed, capped at `SettingsHomeModel.nameLimit` (EL-11).
    public var trimmedName: String { SettingsHomeModel.cleanName(name) }
    public var firstName: String { trimmedName.split(separator: " ").first.map(String.init) ?? "" }
    /// "Continue" on the name step needs a name ("Skip" doesn't).
    public var canContinue: Bool { !trimmedName.isEmpty }

    /// On appear: start from the saved name.
    public func appear(prefs: Prefs) {
        if name.isEmpty { name = prefs.name }
    }

    /// "Skip" on the name step: forget the typed name.
    public func skipName() { name = "" }

    /// Leaves the current step. From the name step the name is saved (an empty one only clears a
    /// saved name). Run the step change itself in the view's animation: `apply(next)`.
    public func leave(to next: OnboardingStep, prefsStore: PrefsStore) {
        if step == .name, !trimmedName.isEmpty || prefsStore.prefs.name.isEmpty == false {
            prefsStore.prefs.name = trimmedName
        }
        forward = next.rawValue > step.rawValue
    }

    public func apply(_ next: OnboardingStep) { step = next }

    /// Whether plans go to iCloud on this iPhone (an iCloud account with iCloud on for Cal).
    public static func usesICloud(_ status: SyncStatus) -> Bool {
        switch status {
        case .off, .restricted, .storageUnavailable: false
        case .syncing, .upToDate, .paused, .offline, .storageFull, .needsSignIn, .restartNeeded: true
        }
    }

    /// "Sign in, if you like." body. Only claims iCloud when it's on (D-18/D-19). "Apple\u{2060}로": a word
    /// joiner keeps the Korean particle on the same line as the word (no "Apple / 로" break).
    public static func appleStepBody(_ copy: Copy, iCloud: Bool) -> String {
        iCloud
            ? copy("Your plans live in your own iCloud either way. Signing in with Apple links Cal to your Apple Account; your email stays private.")
            : copy("Your plans stay on this iPhone either way, and sync with iCloud once it’s on. Signing in with Apple links Cal to your Apple Account; your email stays private.")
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
