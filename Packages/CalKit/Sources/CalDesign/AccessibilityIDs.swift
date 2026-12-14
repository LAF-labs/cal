/// Accessibility identifiers: stable names for UI tests, independent of visible text, language and
/// look (they survive a redesign as long as the control still exists). Never shown or spoken.
///
/// The UI test target compiles this file too (project.yml), so tests and views share one list.
/// Plain strings only: no imports, so it builds in both targets.
public enum CalA11yID {
    // App shell
    public static func tab(_ name: String) -> String { "tab.\(name)" }   // tab.today · tab.calendar · tab.tasks
    public static let add = "dock.add"
    public static let toast = "toast"
    public static let toastAction = "toast.action"
    public static let openSettings = "today.settings"

    // Settings
    public static let settingsClose = "settings.close"
    public static let settingsBack = "settings.back"
    public static func settingsRow(_ route: String) -> String { "settings.row.\(route)" }   // categories · calendars · licences · deleteAccount
    public static let settingsAppearance = "settings.appearance"
    public static let settingsVersion = "settings.version"
    public static let settingsDiagnostics = "settings.diagnostics"
    public static let deleteAccountHold = "settings.deleteAccount.hold"

    // Onboarding
    public static let onboardingContinue = "onboarding.continue"
    public static let onboardingSkip = "onboarding.skip"
    public static let onboardingNotNow = "onboarding.notNow"
    public static let onboardingStart = "onboarding.start"
    public static let onboardingConnect = "onboarding.connectCalendars"
    public static let onboardingNotifications = "onboarding.notifications"

    // Tasks
    public static let taskRing = "task.ring"
    public static let taskSwipeTomorrow = "task.swipe.tomorrow"
    public static let taskSwipeDelete = "task.swipe.delete"
    public static let pickDateConfirm = "tasks.pickDate.confirm"
    public static let pickDateSomeday = "tasks.pickDate.someday"
    public static let pickDateClose = "tasks.pickDate.close"
}
