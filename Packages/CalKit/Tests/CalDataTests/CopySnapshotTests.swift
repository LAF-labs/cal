import Testing
import Foundation
@testable import CalData
import CalCore

/// CalData's words (write errors, the iCloud row, notification bodies) dumped per locale and
/// compared with `Snapshots/`. EN and KO were recorded before the localization refactor
/// (2026-12-14), so they prove those stayed byte-identical. Record again with `RECORD_COPY=1`.
@MainActor
@Suite("CalData copy snapshots")
struct DataCopySnapshotTests {
    static let snapshotDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Snapshots")

    @Test func english() throws { try check("en_US", file: "data-en_US.txt") }
    @Test func korean() throws { try check("ko_KR", file: "data-ko_KR.txt") }

    func check(_ identifier: String, file: String) throws {
        let dump = Self.dump(Locale(identifier: identifier))
        let url = Self.snapshotDir.appendingPathComponent(file)
        if ProcessInfo.processInfo.environment["RECORD_COPY"] == "1" || !FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.createDirectory(at: Self.snapshotDir, withIntermediateDirectories: true)
            try dump.write(to: url, atomically: true, encoding: .utf8)
            return
        }
        let golden = try String(contentsOf: url, encoding: .utf8)
        #expect(golden == dump, "\(file) differs:\n\(dump)")
    }

    static func dump(_ locale: Locale) -> String {
        var out: [String] = []
        func put(_ label: String, _ value: String) { out.append("\(label) = \(value)") }
        let errors: [DataError] = [.saveFailed("x"), .readOnlyCalendar, .calendarAccessDenied, .externalEventMissing, .externalSaveFailed("x"), .invitationReadOnly]
        for e in errors { put("error(\(e))", e.message(locale: locale)) }
        let states: [SyncState] = [.iCloudOff, .checking, .syncing, .upToDate(nil), .failed(.networkUnavailable), .failed(.quotaExceeded),
                                   .failed(.accountTemporarilyUnavailable), .failed(.other("x")), .restartNeeded]
        for s in states { put("sync(\(s))", s.label(locale: locale)) }

        let clock = Clock.fixed(at: SampleData.previewNow, prefs: .preview, locale: locale)
        let today = clock.today
        let e1 = CalEvent(title: "Standup", start: clock.date(on: today, minutes: 540), end: clock.date(on: today, minutes: 570), categoryID: CalCategory.workID)
        let allDay = CalEvent(title: "Trip", start: today, end: clock.day(today, plus: 1), isAllDay: true, categoryID: CalCategory.workID)
        let t1 = CalTask(title: "Gym", dueDay: today, categoryID: CalCategory.healthID)
        for (events, tasks, overdue) in [([], [], 0), ([e1], [], 0), ([], [t1], 0), ([e1, allDay], [t1, t1], 2), ([allDay], [], 1), ([], [], 3)] as [([CalEvent], [CalTask], Int)] {
            put("summary(e\(events.count), t\(tasks.count), o\(overdue))", NotificationPlanner.summaryBody(events: events, tasks: tasks, overdue: overdue, clock: clock))
        }
        let soon = Clock.fixed(at: clock.date(on: today, minutes: 300), prefs: .preview, locale: locale)
        var alarmed = e1; alarmed.alertOffsets = [0, 900]
        var allDayAlarmed = allDay; allDayAlarmed.start = clock.day(today, plus: 1); allDayAlarmed.end = clock.day(today, plus: 2); allDayAlarmed.alertOffsets = [-32_400]
        var task = t1; task.dueTime = DateComponents(hour: 18, minute: 0); task.alertOffset = 600
        var prefs = Prefs.preview; prefs.morningSummary = true; prefs.name = "Noor"
        let plan = NotificationPlanner.plan(events: [alarmed, allDayAlarmed], tasks: [task], now: soon.now(), clock: soon, prefs: prefs,
                                            eventsOn: { _ in [e1] }, tasksOn: { _ in [t1] })
        for a in plan.prefix(6) { put("plan(\(a.kind))", "\(a.title) | \(a.body)") }
        return out.joined(separator: "\n") + "\n"
    }
}
