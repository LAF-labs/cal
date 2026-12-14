import Foundation
import SwiftUI
import Testing
import CalCore
import CalData
@testable import Cal

/// Regression tests for the release items of docs/engine-qa-report.md (RL-*) that live in App/.
/// Tools and UI-test items are checked by tools/ci.sh and UITests.
@MainActor
struct NotificationLinkTests {
    let id = UUID()

    /// RL-1: a reminder for a repeating event carries the occurrence, so the editor opens on that day.
    @Test func eventLinkWithOccurrenceOpensThatOccurrence() {
        let start = Date(timeIntervalSince1970: 1_781_000_000)
        let request = NotificationRouter.request(for: "event:\(id.uuidString)@\(Int(start.timeIntervalSince1970))")
        #expect(request == .edit(.event(id), occurrenceStart: start))
    }

    /// Reminders scheduled by older builds have no occurrence: they still open the event.
    @Test func oldEventLinkStillOpensTheEvent() {
        #expect(NotificationRouter.request(for: "event:\(id.uuidString)") == .edit(.event(id), occurrenceStart: nil))
    }

    @Test func taskLink() {
        #expect(NotificationRouter.request(for: "task:\(id.uuidString)") == .edit(.task(id)))
    }

    @Test func malformedLinksAreIgnored() {
        for link in [nil, "", "event", "event:", "event:nope", "event:\(id.uuidString)@", "event:\(id.uuidString)@soon",
                     "task:\(id.uuidString)@123", "note:\(id.uuidString)"] {
            #expect(NotificationRouter.request(for: link) == nil, "\(link ?? "nil")")
        }
    }
}

@MainActor
struct AppNoticeTests {
    /// RL-2: a rebuilt or unavailable store is told to the user; a normal open says nothing.
    @Test func storeNoticeFollowsTheRecovery() {
        let moved = URL(fileURLWithPath: "/tmp/Cal Recovered/1")
        #expect(StoreNotice(.none) == nil)
        #expect(StoreNotice(.movedAside(problem: .damaged, movedTo: moved, rebuildsFromICloud: true)) == .rebuilt(fromICloud: true))
        #expect(StoreNotice(.movedAside(problem: .newerVersion, movedTo: moved, rebuildsFromICloud: false)) == .rebuilt(fromICloud: false))
        #expect(StoreNotice(.unavailable(.locked)) == .unavailable(.locked))
        #expect(StoreNotice(.unavailable(.diskFull)) == .unavailable(.diskFull))
    }

    /// Every case has copy in both languages; the iCloud sentence appears only when iCloud rebuilds,
    /// and every unavailable case says nothing is saved.
    @Test func noticeCopy() {
        let all: [StoreNotice] = [.rebuilt(fromICloud: true), .rebuilt(fromICloud: false), .unavailable(.locked),
                                  .unavailable(.diskFull), .unavailable(.newerVersion), .unavailable(.damaged),
                                  .unavailable(.other("x"))]
        for language in CalLanguage.allCases {
            let locale = Locale(identifier: language.rawValue)
            let notSaved = Localizer(locale: locale, bundle: .main)("notice.notSaved")
            for notice in all {
                #expect(!notice.title(locale: locale).isEmpty)
                #expect(!notice.message(locale: locale).isEmpty)
                #expect(!notice.title(locale: locale).hasPrefix("notice."), "\(language): missing title")
            }
            #expect(StoreNotice.rebuilt(fromICloud: true).message(locale: locale).contains("iCloud"))
            #expect(!StoreNotice.rebuilt(fromICloud: false).message(locale: locale).contains("iCloud"))
            for problem in [StoreOpenProblem.locked, .diskFull, .newerVersion, .damaged, .other("x")] {
                #expect(StoreNotice.unavailable(problem).message(locale: locale).contains(notSaved))
            }
        }
        // English and Korean read as before the catalogs (2026-12-14).
        let ko = Locale(identifier: "ko_KR"), en = Locale(identifier: "en_US")
        #expect(StoreNotice.unavailable(.locked).message(locale: ko).contains("저장되지 않아요"))
        #expect(StoreNotice.unavailable(.locked).message(locale: en).hasSuffix(" Nothing you add now is saved."))
        #expect(StoreNotice.rebuilt(fromICloud: true).message(locale: en) == "Cal couldn’t open its data on this iPhone, so it started a fresh copy. Your plans in iCloud download again in a few minutes. The old data is kept aside on this iPhone. To get it back, contact support.")
    }

    /// RL-3: a notification tap never replaces an open sheet (and its draft); it waits.
    @Test func notificationRequestWaitsForTheOpenSheet() {
        #expect(EditorRequestRoute.route(isLoading: false, sheetOpen: false) == .openNow)
        #expect(EditorRequestRoute.route(isLoading: false, sheetOpen: true) == .waitForSheet)
        #expect(EditorRequestRoute.route(isLoading: true, sheetOpen: false) == .waitForStore)
        #expect(EditorRequestRoute.route(isLoading: true, sheetOpen: true) == .waitForStore)
    }
}

@MainActor
struct LaunchOptionTests {
    /// RL-11: `-uiAppearance` decides the window's appearance for the run only. The saved pref is
    /// never written (CalApp no longer assigns it into PrefsStore).
    @Test func appearanceOverrideIsForTheRunOnly() {
        #expect(LaunchOptions.appearance(saved: .system, override: .dark) == .dark)
        #expect(LaunchOptions.appearance(saved: .light, override: nil) == .light)

        let suite = "cal.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = PrefsStore(Prefs())
        _ = CalDataStack.startPrefs(prefs, defaults: defaults)
        let saved = prefs.prefs.appearance
        _ = LaunchOptions.appearance(saved: saved, override: saved == .dark ? .light : .dark)
        #expect(prefs.prefs.appearance == saved)
    }

    /// RL-13: going to the background writes the shared snapshot; becoming active refreshes.
    @Test func scenePhaseWork() {
        #expect(ScenePhaseWork(.background) == .wentToBackground)
        #expect(ScenePhaseWork(.active) == .becameActive)
        #expect(ScenePhaseWork(.inactive) == nil)
    }

    /// RL-12: the capture-only options are read in Debug (this test bundle runs a Debug host with no
    /// arguments, so all are off). Release has none: tools/ci.sh scans the archived binary.
    @Test func captureOptionsAreOffWithoutArguments() {
        #expect(!LaunchOptions.usesSampleData)
        #expect(LaunchOptions.screenshotNow == nil)
        #expect(LaunchOptions.emptyDays.isEmpty)
        #expect(LaunchOptions.mockLocation == nil)
    }
}
