import Foundation
import Testing
@testable import CalData
import CalCore

@Suite("Notification planning")
struct NotificationPlannerTests {
    /// The plan; summaries (always planned) are left out unless `summaries`.
    func plan(events: [CalEvent] = [], tasks: [CalTask] = [], prefs: Prefs = Prefs(name: "Noor"), summaries: Bool = false) -> [PlannedAlert] {
        NotificationPlanner.plan(
            events: events, tasks: tasks, now: clock.now(), clock: clock, prefs: prefs,
            eventsOn: { d in events.filter { cal.isDate($0.start, inSameDayAs: d) } },
            tasksOn: { d in tasks.filter { $0.dueDay.map { cal.isDate($0, inSameDayAs: d) } ?? false } }
        ).filter { summaries || $0.kind != .summary }
    }

    @Test func eventAlertsFromOffsets() {
        let lunch = CalEvent(title: "Lunch", start: at(23, 12), end: at(23, 13), categoryID: "personal", alertOffsets: [0, 900])
        let alerts = plan(events: [lunch])
        #expect(alerts.map(\.fireDate) == [at(23, 11, 45), at(23, 12)])
        #expect(alerts.allSatisfy { $0.title == "Lunch" && $0.kind == .event })
        #expect(alerts[0].itemLink == "event:\(lunch.id.uuidString)@\(Int(alerts[0].occurrenceStart!.timeIntervalSince1970))")
    }

    @Test func pastExternalAndDoneItemsAreSkipped() {
        let past = CalEvent(title: "Standup", start: at(23, 9), end: at(23, 9, 15), categoryID: "work", alertOffsets: [300])
        let external = CalEvent(title: "Call", start: at(23, 15), end: at(23, 16), categoryID: "work", alertOffsets: [600], externalIdentifier: "ek")
        let done = CalTask(title: "Done", dueDay: day(23), dueTime: DateComponents(hour: 18, minute: 0), categoryID: "home", isDone: true, alertOffset: 0)
        let open = CalTask(title: "Dry cleaning", dueDay: day(23), dueTime: DateComponents(hour: 18, minute: 0), categoryID: "home", alertOffset: 0)
        let alerts = plan(events: [past, external], tasks: [done, open])
        #expect(alerts.map(\.title) == ["Dry cleaning"])
        #expect(alerts.first?.fireDate == at(23, 18))
        #expect(alerts.first?.body == "Due at 18:00")
    }

    @Test func morningSummaryForUpcomingDays() {
        let standup = CalEvent(title: "Standup", start: at(24, 9), end: at(24, 9, 15), categoryID: "work")
        // Always on, and no name in the title (like the Today headline), even with a name saved.
        let alerts = plan(events: [standup], prefs: Prefs(name: "Noor Haddad"), summaries: true)
        let summaries = alerts.filter { $0.kind == .summary }
        // Today's 7:30 has passed (now is 9:28); the next 6 days remain.
        #expect(summaries.count == 6)
        #expect(summaries.first?.fireDate == at(24, 7, 30))
        #expect(summaries.first?.title == "Good morning.")
        #expect(summaries.first?.body == "1 event today. First up: Standup at 9:00.")
    }

    @Test func notificationsOffPlansNothing() {
        let lunch = CalEvent(title: "Lunch", start: at(23, 12), end: at(23, 13), categoryID: "personal", alertOffsets: [0])
        #expect(!plan(events: [lunch], summaries: true).isEmpty)
        #expect(plan(events: [lunch], prefs: Prefs(name: "Noor", notifications: false), summaries: true).isEmpty)
    }

    @Test func summaryBodyKorean() {
        let ko = Clock.previewKorean
        let e = CalEvent(title: "회의", start: at(24, 9), end: at(24, 10), categoryID: "work")
        let body = NotificationPlanner.summaryBody(events: [e], tasks: [], overdue: 2, clock: ko)
        #expect(body.contains("회의"))
        #expect(body.contains("2"))
        #expect(NotificationPlanner.summaryBody(events: [], tasks: [], overdue: 0, clock: ko) == "오늘은 계획이 없어요. 여유로운 하루 보내세요.")
    }

    @Test func respectsPendingLimit() {
        let many = (0..<100).map { i in
            CalEvent(title: "E\(i)", start: at(24, 9).addingTimeInterval(Double(i) * 600), end: at(24, 9).addingTimeInterval(Double(i) * 600 + 300), categoryID: "work", alertOffsets: [0])
        }
        let alerts = plan(events: many, summaries: true)
        #expect(alerts.count == 60)
        #expect(alerts.first { $0.kind == .event }?.title == "E0")
        #expect(alerts.contains { $0.kind == .summary })   // the next summary is kept within the cap
    }
}

@MainActor
@Suite("Prefs persistence")
struct PrefsPersistenceTests {
    func defaults() -> UserDefaults { UserDefaults(suiteName: "CalDataPrefs-\(UUID().uuidString)")! }

    @Test func savesLocallyAndToICloud() {
        let d = defaults(), kvs = FakeKVS()
        let store = PrefsStore()
        let sync = PrefsPersistence(store: store, defaults: d, cloud: kvs)
        sync.start()
        store.prefs.name = "Noor"
        store.prefs.weekStart = 2
        store.prefs.haptics = false
        #expect(kvs.values["prefs.name"] as? String == "Noor")
        #expect((kvs.values["prefs.weekStart"] as? NSNumber)?.intValue == 2)
        #expect(kvs.values["prefs.haptics"] == nil) // device-local

        let reloaded = PrefsStore()
        PrefsPersistence(store: reloaded, defaults: d, cloud: nil).start()
        #expect(reloaded.prefs.name == "Noor")
        #expect(reloaded.prefs.haptics == false)
    }

    @Test func otherDevicesChangesWinAndNilSyncs() {
        let kvs = FakeKVS()
        let store = PrefsStore(Prefs(name: "Old", weekStart: 2, hour24: true))
        let sync = PrefsPersistence(store: store, defaults: defaults(), cloud: kvs)
        sync.start()
        kvs.values["prefs.name"] = "New"
        kvs.values["prefs.weekStart"] = "none" // cleared on the other device → follow the locale
        sync.cloudDidChange()
        #expect(store.prefs.name == "New")
        #expect(store.prefs.weekStart == nil)
        #expect(store.prefs.hour24 == true) // untouched keys keep the local value
    }

    @Test func freshInstallTakesCloudValues() {
        let kvs = FakeKVS()
        // An old build's summary key is ignored (the summary is always on now).
        kvs.values = ["prefs.name": "Noor", "prefs.defaultAlert": "none", "prefs.morningSummary": NSNumber(value: false)]
        let store = PrefsStore()
        PrefsPersistence(store: store, defaults: defaults(), cloud: kvs).start()
        #expect(store.prefs.name == "Noor")
        #expect(store.prefs.defaultAlert == nil)
    }

    @Test func syncStateLabels() {
        #expect(SyncState.upToDate(nil).label(locale: Locale(identifier: "en_US")) == "Up to date")
        #expect(SyncState.syncing.label(locale: Locale(identifier: "en_US")) == "Syncing…")
        #expect(SyncState.iCloudOff.label(locale: Locale(identifier: "en_US")) == "iCloud is off")
        #expect(SyncState.upToDate(nil).label(locale: Locale(identifier: "ko_KR")) == "최신 상태")
    }

    @Test func syncMonitorFollowsMirroringEvents() {
        let monitor = SyncMonitor(location: .iCloud(containerIdentifier: "iCloud.test"), accountAvailable: { true })
        #expect(monitor.state == .upToDate(nil))
        let id = UUID()
        monitor.handle(.init(id: id, finished: nil, succeeded: false, problem: nil))
        #expect(monitor.state == .syncing)
        monitor.handle(.init(id: id, finished: at(23, 9), succeeded: true, problem: nil))
        #expect(monitor.state == .upToDate(at(23, 9)))
        monitor.handle(.init(id: UUID(), finished: at(23, 10), succeeded: false, problem: .other("x"), signedOut: true))
        #expect(monitor.state == .iCloudOff)
        #expect(SyncMonitor(location: .inMemory).state == .iCloudOff)
        #expect(SyncMonitor(location: .localOnly, accountAvailable: { true }).state == .restartNeeded)
        #expect(SyncMonitor(location: .iCloud(containerIdentifier: "x"), accountAvailable: { false }).state == .iCloudOff)
    }
}

@MainActor
struct AppearancePrefsTests {
    @Test func appearanceIsSavedLocallyNotSynced() {
        let d = UserDefaults(suiteName: "CalDataPrefs-\(UUID().uuidString)")!, kvs = FakeKVS()
        let store = PrefsStore()
        let sync = PrefsPersistence(store: store, defaults: d, cloud: kvs)
        sync.start()
        store.prefs.appearance = .light
        #expect(kvs.values.keys.allSatisfy { !$0.contains("appearance") }) // device-local, like haptics

        let reloaded = PrefsStore()
        PrefsPersistence(store: reloaded, defaults: d, cloud: nil).start()
        #expect(reloaded.prefs.appearance == .light)
    }

    @Test func prefsSavedBeforeAppearanceStillLoad() throws {
        // JSON written by a build without `appearance` (defaultAlert nil = key omitted).
        let old = #"{"name":"Noor","weekStart":2,"defaultLength":1800,"morningSummary":false,"haptics":false}"#
        let prefs = try JSONDecoder().decode(Prefs.self, from: Data(old.utf8))
        #expect(prefs.name == "Noor" && prefs.weekStart == 2 && prefs.hour24 == nil)
        #expect(prefs.defaultLength == 1800 && prefs.defaultAlert == nil)
        #expect(!prefs.haptics)
        #expect(prefs.appearance == .system)

        var p = Prefs.preview
        p.appearance = .dark
        let round = try JSONDecoder().decode(Prefs.self, from: JSONEncoder().encode(p))
        #expect(round == p)
    }
}
