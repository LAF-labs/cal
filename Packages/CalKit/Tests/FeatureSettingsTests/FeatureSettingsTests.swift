import Foundation
import Testing
import CalCore
@testable import FeatureSettings

@MainActor
@Suite struct CategoryEditingTests {
    let clock = Clock.preview

    func editing(_ store: InMemoryStore = .preview()) -> CategoryEditing {
        CategoryEditing(store: store, clock: clock)
    }

    @Test func moduleLoads() {
        #expect(!FeatureSettingsModule.title.isEmpty)
    }

    @Test func addUsesFirstFreeColourUntilFull() {
        let store = InMemoryStore.preview()
        let e = editing(store)
        let before = store.categories.count
        if CategoryEditing.limit > before {
            let new = try! #require(e.add(name: "Study"))
            #expect(!store.categories.filter { $0.id != new.id }.map(\.colorToken).contains(new.colorToken))
            #expect(new.order == before)
        }
        while e.canAdd { e.add(name: "More") }
        #expect(store.categories.count == CategoryEditing.limit)
        #expect(e.add(name: "Too many") == nil)
        // No colour used twice.
        #expect(Set(store.categories.map(\.colorToken)).count == store.categories.count)
    }

    @Test func recolourRefusesTakenColour() {
        let store = InMemoryStore.preview()
        let e = editing(store)
        let work = store.category(for: CalCategory.workID)
        e.recolor(work, to: .coral) // personal has coral
        #expect(store.category(for: CalCategory.workID).colorToken == .blue)
    }

    @Test func recolourToFreeColour() throws {
        let store = InMemoryStore.preview()
        let e = editing(store)
        store.delete(store.category(for: CalCategory.healthID)) // frees green
        e.recolor(store.category(for: CalCategory.workID), to: .green)
        #expect(store.category(for: CalCategory.workID).colorToken == .green)
    }

    @Test func renameTrimsAndKeepsEmpty() {
        let store = InMemoryStore.preview()
        let e = editing(store)
        e.rename(store.category(for: CalCategory.workID), to: "  Deep   work  ")
        #expect(store.category(for: CalCategory.workID).name == "Deep work")
        e.rename(store.category(for: CalCategory.workID), to: "   ")
        #expect(store.category(for: CalCategory.workID).name == "Deep work")
        e.rename(store.category(for: CalCategory.workID), to: String(repeating: "x", count: 40))
        #expect(store.category(for: CalCategory.workID).name.count == 24)
    }

    @Test func reorderWritesSequentialOrder() {
        let store = InMemoryStore.preview()
        let e = editing(store)
        let ids = e.categories.map(\.id).reversed()
        e.reorder(Array(ids))
        #expect(e.categories.map(\.id) == Array(ids))
        #expect(e.categories.map(\.order) == Array(0..<ids.count))
    }

    @Test func deleteMovesItemsToTargetAndUndoRestores() throws {
        let store = InMemoryStore.preview()
        let e = editing(store)
        let work = store.category(for: CalCategory.workID)
        let workTasks = store.tasks.filter { $0.categoryID == work.id }.count
        let count = e.itemCount(in: work.id)
        #expect(count >= workTasks)
        #expect(count > 0)

        let deletion = try #require(e.delete(work, moveItemsTo: CalCategory.homeID))
        #expect(store.category(id: work.id) == nil)
        #expect(e.itemCount(in: work.id) == 0)
        #expect(store.tasks.filter { $0.categoryID == CalCategory.homeID }.count >= workTasks)
        #expect(e.categories.map(\.order) == Array(0..<store.categories.count))

        e.restore(deletion)
        #expect(store.category(id: work.id) != nil)
        #expect(e.itemCount(in: work.id) == count)
        #expect(e.categories.first?.id == work.id)
    }

    @Test func cannotDeleteLastCategory() {
        let store = InMemoryStore(categories: [.work], events: [], tasks: [], calendar: clock.calendar)
        let e = editing(store)
        #expect(!e.canDelete)
        #expect(e.delete(.work, moveItemsTo: CalCategory.workID) == nil)
    }
}

@MainActor
@Suite struct AccountStoreTests {
    @Test func signInPersistsAndOnboardingFlag() {
        let storage = MemoryAccountStorage()
        let account = AccountStore(storage: storage) { _ in .authorized }
        #expect(!account.isSignedIn && !account.hasOnboarded)
        account.signedIn(userID: "abc")
        account.finishOnboarding()
        #expect(storage.appleUserID == "abc" && storage.hasOnboarded)
        let reopened = AccountStore(storage: storage) { _ in .authorized }
        #expect(reopened.isSignedIn && reopened.hasOnboarded)
    }

    @Test func revokedCredentialSignsOutButKeepsOnboarding() async {
        let storage = MemoryAccountStorage()
        storage.appleUserID = "abc"
        storage.hasOnboarded = true
        let account = AccountStore(storage: storage) { _ in .revoked }
        await account.refreshCredentialState()
        #expect(!account.isSignedIn)
        #expect(storage.appleUserID == nil)
        #expect(account.hasOnboarded)
    }

    @Test func authorizedCredentialStays() async {
        let storage = MemoryAccountStorage()
        storage.appleUserID = "abc"
        let account = AccountStore(storage: storage) { _ in .authorized }
        await account.refreshCredentialState()
        #expect(account.isSignedIn)
    }

    @Test func resetForgetsEverything() {
        let account = AccountStore.preview(signedIn: true, onboarded: true)
        account.reset()
        #expect(!account.isSignedIn && !account.hasOnboarded)
    }
}

@MainActor
@Suite struct CopyTests {
    @Test func followsClockLanguage() {
        #expect(Clock.preview.copy("Settings.", "설정.") == "Settings.")
        #expect(Clock.previewKorean.copy("Settings.", "설정.") == "설정.")
    }
}

// MARK: - Launch readiness

@MainActor
@Suite struct AccountLifecycleTests {
    func signedIn(_ state: AccountStore.CredentialState) -> AccountStore {
        let storage = MemoryAccountStorage()
        storage.appleUserID = "apple.user"
        storage.hasOnboarded = true
        return AccountStore(storage: storage) { _ in state }
    }

    @Test func signOutForgetsTheLinkButKeepsOnboarding() {
        let account = signedIn(.authorized)
        account.signOut()
        #expect(!account.isSignedIn && account.hasOnboarded && !account.appleIDWasDisconnected)
    }

    @Test func revokedOnLaunchSaysSoOnce() async {
        let account = signedIn(.revoked)
        await account.refreshCredentialState()
        #expect(!account.isSignedIn && account.appleIDWasDisconnected)
        account.dismissDisconnectedNotice()
        #expect(!account.appleIDWasDisconnected)
    }

    @Test func notFoundIsTreatedLikeRevoked() async {
        let account = signedIn(.notFound)
        await account.refreshCredentialState()
        #expect(!account.isSignedIn && account.appleIDWasDisconnected)
    }

    @Test func signingInAgainClearsTheNotice() async {
        let account = signedIn(.revoked)
        await account.refreshCredentialState()
        account.signedIn(userID: "apple.user")
        #expect(account.isSignedIn && !account.appleIDWasDisconnected)
    }

    @Test func signedOutUsersAreNeverToldTheyWereDisconnected() async {
        let account = AccountStore(storage: MemoryAccountStorage()) { _ in .revoked }
        await account.refreshCredentialState()
        #expect(!account.appleIDWasDisconnected)
    }

    @Test func deleteAccountPrefersTheFullDeletion() async throws {
        var plainCalls = 0
        var services = SettingsServices.placeholder
        services.deleteAllData = { plainCalls += 1 }
        #expect(try await services.performAccountDeletion() == .deleted)
        #expect(plainCalls == 1)
        services.deleteAccount = { .deletedCloudPending }
        #expect(try await services.performAccountDeletion() == .deletedCloudPending)
        #expect(plainCalls == 1)
    }

    @Test func deleteAccountFailureIsReported() async {
        struct Boom: Error {}
        var services = SettingsServices.placeholder
        services.deleteAccount = { throw Boom() }
        await #expect(throws: Boom.self) { try await services.performAccountDeletion() }
    }
}

@MainActor
@Suite struct SyncCopyTests {
    static let all: [SyncStatus] = [.off, .restricted, .syncing, .upToDate, .paused, .offline, .storageFull, .needsSignIn, .restartNeeded, .storageUnavailable]

    @Test func everyStateHasWordsInBothLanguages() {
        for ko in [false, true] {
            let copy = Copy(Locale(identifier: ko ? "ko_KR" : "en_US"))
            var labels = Set<String>()
            for status in Self.all {
                let label = SyncCopy.label(status, copy)
                #expect(!label.isEmpty)
                labels.insert(label)
                if ko { #expect(label.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) } || label.contains("iCloud")) }
            }
            // syncing and paused/others are all distinct words.
            #expect(labels.count == Self.all.count)
        }
    }

    @Test func everyProblemExplainsWhatHappensToChanges() {
        let copy = Copy(Locale(identifier: "en_US"))
        for status in Self.all where status != .syncing && status != .upToDate {
            let text = SyncCopy.explanation(status, copy) ?? ""
            #expect(!text.isEmpty, "\(status) needs an explanation")
        }
        #expect(SyncCopy.explanation(.upToDate, copy) == nil)
    }

    /// QA R-1: the pages are the GitHub Pages site in `site/` (LAF-labs org: `https://laf-labs.github.io/cal/`).
    @Test func linksLiveInOnePlace() {
        let root = SettingsLinks.siteRoot
        #expect(root.hasPrefix("https://") && root.hasSuffix(".github.io/cal/"))
        #expect(SettingsLinks.marketing.absoluteString.removingPercentEncoding == root)
        #expect(SettingsLinks.support.absoluteString.removingPercentEncoding == root + "support/")
        #expect(SettingsLinks.privacy.absoluteString.removingPercentEncoding == root + "privacy/")
    }
}

/// QA round 2026-12-08 (D-18, D-19, D-26, R-3).
@MainActor
@Suite struct QARegressionTests {
    let en = Copy(Locale(identifier: "en_US"))
    let ko = Copy(Locale(identifier: "ko_KR"))

    @Test func onboardingClaimsICloudOnlyWhenItIsOn() {
        #expect(OnboardingView.usesICloud(.upToDate))
        #expect(OnboardingView.usesICloud(.offline))
        #expect(!OnboardingView.usesICloud(.off))
        #expect(!OnboardingView.usesICloud(.restricted))
        #expect(!OnboardingView.usesICloud(.storageUnavailable))
        #expect(OnboardingView.appleStepBody(en, iCloud: true).contains("iCloud either way"))
        #expect(OnboardingView.appleStepBody(en, iCloud: false).contains("on this iPhone"))
        #expect(OnboardingView.appleStepBody(ko, iCloud: false).contains("이 iPhone에 저장되고"))
        #expect(!OnboardingView.appleStepBody(ko, iCloud: false).contains("내 iCloud에 저장돼요"))
    }

    @Test func koreanParticleStaysWithApple() {
        for iCloud in [true, false] {
            let body = OnboardingView.appleStepBody(ko, iCloud: iCloud)
            #expect(body.contains("Apple\u{2060}로"))
            #expect(!body.contains("Apple로"))
        }
    }

    @Test func deleteAccountMessageWaitsForTheWelcomeScreen() {
        let account = AccountStore.preview(signedIn: true, onboarded: true)
        account.farewellMessage = "Your account is deleted."
        account.reset()
        #expect(!account.hasOnboarded)
        #expect(account.farewellMessage == "Your account is deleted.") // shown, then cleared, by onboarding
    }

    /// "Hold to delete" text on its 14 % danger tint over the light background: ≥ 4.5:1.
    @Test func holdToDeleteLabelPassesAAInLight() {
        func lum(_ hex: Int) -> Double {
            func ch(_ v: Int) -> Double {
                let c = Double(v) / 255
                return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * ch(hex >> 16 & 0xFF) + 0.7152 * ch(hex >> 8 & 0xFF) + 0.0722 * ch(hex & 0xFF)
        }
        func mix(_ a: Int, _ b: Int, _ t: Double) -> Int {
            func c(_ s: Int) -> Int { Int((Double(a >> s & 0xFF) * t + Double(b >> s & 0xFF) * (1 - t)).rounded()) }
            return c(16) << 16 | c(8) << 8 | c(0)
        }
        let tint = mix(0xC42E26, 0xF4F2ED, 0.14)        // danger 14 % over bg (light)
        let text = 0xA8241D                               // CalColor.dangerText (light)
        let ratio = (lum(tint) + 0.05) / (lum(text) + 0.05)
        #expect(ratio >= 4.5, "contrast \(ratio)")
    }
}
