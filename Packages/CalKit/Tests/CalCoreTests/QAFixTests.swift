import Foundation
import Testing
@testable import CalCore

/// Regression tests for the QA report's CalCore items (D-11, D-20, D-21).
@Suite struct QAFixTests {
    let en = Clock.preview.format
    let ko = Clock.previewKorean.format

    // D-20: synced all-day alarms are relative to the day's midnight, often negative.
    @Test func allDayAlertLabels() {
        #expect(ko.alertLabel(-9 * 3600, isTask: false, isAllDay: true) == "당일 9:00")
        #expect(en.alertLabel(-9 * 3600, isTask: false, isAllDay: true) == "On the day at 9:00")
        #expect(ko.alertLabel(15 * 3600, isTask: false, isAllDay: true) == "전날 9:00")
        #expect(en.alertLabel(15 * 3600, isTask: false, isAllDay: true) == "Day before at 9:00")
        #expect(ko.alertLabel(39 * 3600, isTask: false, isAllDay: true) == "2일 전 9:00")
        #expect(en.alertLabel(39 * 3600, isTask: false, isAllDay: true) == "2 days before at 9:00")
        // Whole days and timed events read as before.
        #expect(ko.alertLabel(86_400, isTask: false, isAllDay: true) == "1일 전")
        #expect(en.alertLabel(15 * 3600, isTask: false) == "15 hrs before")
        #expect(!ko.alertLabel(-9 * 3600, isTask: false, isAllDay: true).contains("-"))
    }

    // D-21: false positives from the QA report.
    @Test(arguments: [
        ("친구 약속", "pill"), ("미용실 예약", "pill"), ("회의 요약", "pill"), ("기술 블로그", "drink"),
        ("Theater", "fork"), ("Barber", "drink"), ("Spring cleaning", "phone"),
        ("Update slides", "heart"), ("Parking ticket", "leaf"),
    ])
    func noFalsePositive(title: String, wrong: String) {
        #expect(IconGuesser.guess(title: title, category: nil) != wrong)
    }

    @Test(arguments: [
        ("미용실 예약", "scissors"), ("Barber", "scissors"), ("Spring cleaning", "home"),
        ("Parking ticket", "ticket"), ("약 먹기", "pill"), ("Vitamins", "pill"), ("술 한잔", "drink"),
        ("Drinks with Sam", "drink"), ("Dinner", "fork"),
    ])
    func stillGuessed(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: nil) == icon)
    }

    // The morning summary is always on now (owner, thread a013b976): prefs saved with the old
    // switch still load, and the key isn't written any more.
    @Test func oldMorningSummaryKeyIsIgnored() throws {
        let kept = try JSONDecoder().decode(Prefs.self, from: Data(#"{"name":"Noor","morningSummary":false}"#.utf8))
        #expect(kept.name == "Noor")
        let written = String(decoding: try JSONEncoder().encode(Prefs.preview), as: UTF8.self)
        #expect(!written.contains("morningSummary"))
    }

    // Sample mode: ticking a task off uses the store's clock (screenshots pin it).
    @MainActor @Test func sampleStoreTicksOffOnItsClock() {
        let clock = Clock.preview
        let store = InMemoryStore(clock: clock, sample: false)
        let t = CalTask(title: "Pay rent", dueDay: clock.calendar.startOfDay(for: clock.now()), categoryID: "home")
        _ = store.save(t)
        _ = store.toggleDone(t)
        #expect(store.task(id: t.id)?.doneAt == clock.now())
    }

    // D-11 (TC-1): a ticked overdue task stays in the overdue section until the day ends.
    @MainActor @Test func overdueDoneTodayStaysInSection() {
        let clock = Clock.preview
        let cal = clock.calendar
        let today = clock.now()
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: today))!
        let open = CalTask(title: "Open", dueDay: yesterday, categoryID: "home")
        let doneToday = CalTask(title: "Ticked", dueDay: yesterday, categoryID: "home", isDone: true, doneAt: today)
        let doneEarlier = CalTask(title: "Old", dueDay: yesterday, categoryID: "home", isDone: true, doneAt: yesterday)
        #expect(open.isOverdue(today: today, calendar: cal))
        #expect(!doneToday.isOverdue(today: today, calendar: cal))
        #expect(doneToday.isOverdueDoneToday(today: today, calendar: cal))
        #expect(!doneEarlier.isOverdueDoneToday(today: today, calendar: cal))

        let store = InMemoryStore(clock: clock, sample: false)
        for t in [open, doneToday, doneEarlier] { _ = store.save(t) }
        let titles = Set(store.overdueTasks(today: today, keepingDoneToday: true, calendar: cal).map(\.title))
        #expect(titles == ["Open", "Ticked"])
        #expect(store.overdueTasks(today: today, keepingDoneToday: false, calendar: cal).map(\.title) == ["Open"])
    }
}
