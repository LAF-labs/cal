import Foundation
import SwiftUI
import Testing
import CalCore
import CalDesign
@testable import FeatureSettings

/// Renders Settings, its pages and the welcome screens with ImageRenderer into
/// `<repo>/.build/snapshots/settings/`. Not a pixel diff: a smoke test plus pictures to review.
@MainActor
@Suite(.serialized) struct SettingsSnapshotTests {
    static let outDir: URL = {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let dir = repo.appendingPathComponent(".build/snapshots/settings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    struct Env {
        var store = InMemoryStore.preview()
        var clock = Clock.preview
        var prefs = Prefs.preview
        var services = SettingsServices.preview()
        var account = AccountStore.preview()
        var width: CGFloat = 402
        var dynamicType: DynamicTypeSize = .large
    }

    /// A page as it sits under the 62 pt status area and the glass back button.
    func renderPage(_ name: String, _ env: Env = Env(), @ViewBuilder _ page: () -> some View) throws {
        let view = page()
            .environment(\.settingsBack, SettingsBackAction {})
        .frame(width: env.width, alignment: .top)
        .background(CalColor.bg)
        try render(name, view, env)
    }

    func render(_ name: String, _ view: some View, _ env: Env) throws {
        let content = view
            .environment(\.settingsStaticRender, true)
            .environment(\.calendarStore, env.store)
            .environment(\.clock, env.clock)
            .environment(\.prefsStore, PrefsStore(env.prefs))
            .environment(\.settingsServices, env.services)
            .environment(env.account)
            .environment(\.dynamicTypeSize, env.dynamicType)
            .environment(\.locale, env.clock.locale)
        // Dark → `<name>.png`, light → `<name>-light.png`.
        for scheme in [ColorScheme.dark, .light] {
            let renderer = ImageRenderer(content: content.environment(\.colorScheme, scheme))
            renderer.scale = 2
            let image = try #require(renderer.uiImage, "\(name) did not render")
            #expect(image.size.width >= env.width - 1 && image.size.height > 50)
            let data = try #require(image.pngData())
            let suffix = scheme == .light ? "-light" : ""
            try data.write(to: Self.outDir.appendingPathComponent("\(name)\(suffix).png"))
        }
    }

    // MARK: Settings

    @Test func s01_home() throws { try renderPage("01-home") { SettingsHome() } }

    @Test func s02_homeKorean() throws {
        var env = Env(); env.clock = .previewKorean
        env.services = .preview(locale: env.clock.locale)
        try renderPage("02-home-ko", env) { SettingsHome() }
    }

    @Test func s03_homeSignedOutICloudOff() throws {
        var env = Env()
        env.account = .preview(signedIn: false)
        env.prefs.name = ""
        env.services = .preview(sync: .off, access: .notDetermined)
        try renderPage("03-home-signed-out", env) { SettingsHome() }
    }

    @Test func s04_homeSE() throws {
        var env = Env(); env.width = 375
        env.prefs.hour24 = false
        env.clock = .fixed(at: SampleData.previewNow, prefs: env.prefs)
        try renderPage("04-home-se-12h", env) { SettingsHome() }
    }

    @Test func s05_homeLargeType() throws {
        var env = Env(); env.dynamicType = .accessibility2
        try renderPage("05-home-ax2", env) { SettingsHome() }
    }

    // MARK: Pages

    @Test func s06_categories() throws { try renderPage("06-categories") { CategoriesPage() } }

    @Test func s07_categoriesExpanded() throws {
        try renderPage("07-categories-colour") { CategoriesPage(expanded: CalCategory.workID) }
    }

    @Test func s07b_categoriesExpandedSE() throws {
        var env = Env(); env.width = 375
        try renderPage("07b-categories-colour-se", env) { CategoriesPage(expanded: CalCategory.workID) }
    }

    @Test func s08_categoriesKorean() throws {
        var env = Env(); env.clock = .previewKorean
        try renderPage("08-categories-ko", env) { CategoriesPage(expanded: CalCategory.homeID) }
    }

    @Test func s09_calendars() throws { try renderPage("09-calendars") { CalendarsPage() } }

    @Test func s10_calendarsNotAsked() throws {
        var env = Env(); env.services = .preview(access: .notDetermined)
        try renderPage("10-calendars-ask", env) { CalendarsPage() }
    }

    @Test func s11_calendarsDenied() throws {
        var env = Env(); env.services = .preview(access: .denied)
        try renderPage("11-calendars-denied", env) { CalendarsPage() }
    }

    @Test func s12_licences() throws { try renderPage("12-licences") { LicencesPage() } }

    @Test func s13_deleteAccount() throws {
        try renderPage("13-delete-account") { DeleteAccountPage(onDeleted: {}) }
    }

    @Test func s14_deleteAccountHolding() throws {
        var env = Env(); env.clock = .previewKorean; env.account = .preview(signedIn: false)
        try renderPage("14-delete-account-ko", env) { DeleteAccountPage(onDeleted: {}) }
        try render("14b-hold-progress", HoldToConfirmButton(title: "Hold to delete everything", doneTitle: "Deleting…",
                                                            haptics: false, action: {}, progress: 0.55)
            .padding(20).frame(width: 402).background(CalColor.bg), Env())
    }

    // MARK: Onboarding

    func renderOnboarding(_ name: String, _ step: OnboardingView.Step, _ env: Env = Env()) throws {
        let view = OnboardingView(step: step)
            .padding(.top, 62).padding(.bottom, 34)
            .frame(width: env.width, height: 874)
            .background(CalColor.bg)
        try render(name, view, env)
    }

    @Test func s15_onboardingIntro() throws {
        var env = Env(); env.account = .preview(signedIn: false, onboarded: false)
        try renderOnboarding("15-onboarding-intro", .intro, env)
        try renderOnboarding("15b-onboarding-views", .views, env)
    }

    @Test func s16_onboardingCalendars() throws {
        var env = Env(); env.account = .preview(signedIn: false, onboarded: false)
        env.services = .preview(access: .notDetermined)
        try renderOnboarding("16-onboarding-calendars", .calendars, env)
    }

    @Test func s17_onboardingFinish() throws {
        var env = Env(); env.account = .preview(signedIn: false, onboarded: false)
        env.services = .preview(notifications: nil)
        try renderOnboarding("17-onboarding-finish", .finish, env)
    }

    @Test func s18_onboardingKorean() throws {
        var env = Env(); env.clock = .previewKorean; env.account = .preview(signedIn: false, onboarded: false)
        for step in OnboardingView.Step.allCases {
            try renderOnboarding("18-onboarding-ko-\(step.rawValue + 1)", step, env)
        }
    }

    // MARK: Launch states (permissions, iCloud problems, account)

    @Test func s19_notificationsOff() throws {
        var env = Env(); env.services = .preview(notifications: false)
        try renderPage("19-notifications-off", env) { SettingsHome(notificationsDenied: true) }
        env.clock = .previewKorean
        try renderPage("19b-notifications-off-ko", env) { SettingsHome(notificationsDenied: true) }
    }

    @Test(arguments: [SyncStatus.off, .restricted, .offline, .storageFull, .needsSignIn, .paused, .restartNeeded, .storageUnavailable])
    func s20_syncStates(_ status: SyncStatus) throws {
        var env = Env(); env.services = .preview(sync: status)
        try render("20-sync-\(status)", SyncRowProbe().frame(width: 402).background(CalColor.bg), env)
    }

    @Test func s21_signedInAndDisconnected() async throws {
        try renderPage("21-account-signed-in") { AccountCard().padding(.top, 8) }
        let storage = MemoryAccountStorage()
        storage.appleUserID = "u"
        storage.hasOnboarded = true
        let account = AccountStore(storage: storage) { _ in .revoked }
        await account.refreshCredentialState()
        var env = Env(); env.account = account
        try renderPage("21b-account-disconnected", env) { AccountCard().padding(.top, 8) }
        env.clock = .previewKorean
        try renderPage("21c-account-disconnected-ko", env) { AccountCard().padding(.top, 8) }
    }

    @Test func s22_deleteAccountICloudOff() throws {
        var env = Env(); env.services = .preview(sync: .off)
        try renderPage("22-delete-account-icloud-off", env) { DeleteAccountPage(onDeleted: {}) }
    }

    @Test func s23_accessibilityXL() throws {
        var env = Env(); env.dynamicType = .accessibility3; env.width = 375
        env.services = .preview(sync: .storageFull, notifications: false)
        try renderPage("23-home-ax3-se", env) { SettingsHome(notificationsDenied: true) }
        try renderPage("23b-calendars-denied-ax3", env) { CalendarsPage() }
        env.services = .preview(access: .denied)
        try renderPage("23c-delete-ax3", env) { DeleteAccountPage(onDeleted: {}) }
        env.account = .preview(signedIn: false, onboarded: false)
        try renderOnboarding("23d-onboarding-finish-ax3", .finish, env)
    }
}

/// The About group alone, to look at every iCloud state.
private struct SyncRowProbe: View {
    var body: some View {
        SettingsPage(headline: []) {
            SettingsGroup("About") {
                SyncRow()
            }
        }
    }
}
