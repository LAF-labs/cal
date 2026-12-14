import Foundation
import SwiftUI
import Testing
import CalCore
@testable import FeatureToday

@Suite struct FeatureTodayTests {
    @Test func moduleLoads() {
        #expect(!FeatureTodayModule.title.isEmpty)
    }
}

// MARK: - Timeline

@Suite struct TimelineLayoutTests {
    let clock = Clock.preview
    var today: Date { clock.today }

    func event(_ title: String, _ start: Int, _ end: Int, allDay: Bool = false) -> CalEvent {
        CalEvent(title: title, start: clock.date(on: today, minutes: start), end: clock.date(on: today, minutes: end),
                 isAllDay: allDay, categoryID: CalCategory.workID)
    }

    /// The prototype's Friday: 8:00–8:30, 9:00–9:45, 10:00–11:30 → tops 0/80/160, heights 40/60/120
    /// (×0.875 = 0/70/140 and 35/52.5/105 pt, a 245 pt thread).
    @Test func samplePositionsMatchPrototype() throws {
        let store = InMemoryStore(clock: clock)
        let layout = try #require(TimelineLayout(events: store.events(on: today), dayStart: today))
        #expect(layout.items.map(\.event.title) == ["Morning routine", "Team sync", "Deep work"])
        #expect(layout.items.map(\.top) == [0, 80, 160])
        #expect(layout.items.map(\.height) == [40, 60, 120])
        #expect(layout.height == 280)
        #expect(layout.items.allSatisfy { $0.lane == 0 })
        #expect(abs(layout.y(at: 9 * 60 + 28) * TimelineLayout.baseScale - 102.667) < 0.01) // prototype now line: 102.7
    }

    @Test func longGapsAreCompressed() throws {
        let layout = try #require(TimelineLayout(events: [event("a", 480, 540), event("b", 840, 900)], dayStart: today))
        // 5 h gap → 40 + 240 × 0.12 = 68.8 min-units → ×80/60.
        let expected = 80 + (40 + 240 * 0.12) * 80.0 / 60.0
        #expect(abs(layout.items[1].top - expected) < 0.001)
    }

    @Test func firstEventOnTheHalfHourIsNotStretched() throws {
        let layout = try #require(TimelineLayout(events: [event("a", 510, 540)], dayStart: today))
        #expect(layout.items[0].top == 0)
        #expect(layout.items[0].height == 40)
    }

    @Test func overlapsTakeLanes() throws {
        let layout = try #require(TimelineLayout(events: [
            event("a", 600, 660), event("b", 615, 700), event("c", 620, 640), event("d", 630, 650), event("e", 700, 720),
        ], dayStart: today))
        #expect(layout.items.map(\.lane) == [0, 1, 2, 2, 0])
    }

    /// A 15-minute event still draws 40 pt, so the next one that starts before that bottom
    /// takes another lane, and their text shares one column after the cluster's lanes.
    @Test func lanesFollowDrawnCapsules() throws {
        let layout = try #require(TimelineLayout(events: [
            event("Standup", 540, 555), event("Design review", 545, 600), event("Dentist", 560, 590),
            event("Lunch", 750, 810),
        ], dayStart: today))
        #expect(layout.items.map(\.lane) == [0, 1, 2, 0])
        #expect(layout.items.map(\.cluster) == [0, 0, 0, 1])
        #expect(layout.items.map(\.clusterLanes) == [3, 3, 3, 1])
    }

    @Test func shortEventsKeepMinimumHeight() throws {
        let layout = try #require(TimelineLayout(events: [event("a", 600, 610)], dayStart: today))
        #expect(layout.items[0].height == 40)
    }

    @Test func allDayOnlyHasNoTimeline() {
        #expect(TimelineLayout(events: [event("x", 0, 1440, allDay: true)], dayStart: today) == nil)
        #expect(TimelineLayout(events: [], dayStart: today) == nil)
    }

    @Test func nowLineOnlyDuringTheDaysEvents() throws {
        let layout = try #require(TimelineLayout(events: [event("a", 480, 510), event("b", 600, 690)], dayStart: today))
        #expect(!layout.showsNowLine(at: 470))
        #expect(layout.showsNowLine(at: 568))
        #expect(!layout.showsNowLine(at: 700))
    }

    @Test func phases() {
        #expect(EventPhase(start: 480, end: 510, now: 568) == .done)
        #expect(EventPhase(start: 540, end: 585, now: 568) == .now(progress: 28.0 / 45.0, minutesLeft: 17))
        #expect(EventPhase(start: 600, end: 690, now: 568) == .upcoming)
        // Seconds into the minute still count as a whole minute left.
        #expect(EventPhase(start: 540, end: 585, now: 568.5) == .now(progress: 28.5 / 45.0, minutesLeft: 17))
    }
}

// MARK: - Copy

@Suite struct TodayCopyTests {
    let en = TodayCopy(clock: .preview)
    let ko = TodayCopy(clock: .previewKorean)

    func text(_ copy: TodayCopy, _ e: Int, _ open: Int) -> String {
        TodayCopy.plainText(copy.scheduleLine(day: Clock.preview.today, today: Clock.preview.today, events: e, openTasks: open))
    }

    /// The schedule line is the headline when there's no forecast (owner, 2026-12-14: shorter, no name).
    @Test func englishVariants() {
        #expect(text(en, 3, 5) == "3 events and 5 tasks today.")
        #expect(text(en, 1, 1) == "1 event and 1 task today.")
        #expect(text(en, 2, 0) == "2 events today.")
        #expect(text(en, 0, 4) == "4 tasks today.")
        #expect(text(en, 0, 0) == "Nothing planned today.")
    }

    @Test func koreanVariants() {
        #expect(text(ko, 3, 5) == "오늘은 일정 3개, 할 일 5개 있어요.")
        #expect(text(ko, 2, 0) == "오늘은 일정 2개 있어요.")
        #expect(text(ko, 0, 0) == "오늘은 일정이 없어요.")
    }

    @Test func scheduleLineIsOneLine() {
        #expect(!en.scheduleLine(day: Clock.preview.today, today: Clock.preview.today, events: 3, openTasks: 5).contains(.lineBreak))
    }

    @Test func greetingWithoutNameHasNoComma() {
        #expect(en.format.greeting(.morning, name: nil) == "Good morning.")
        #expect(en.format.greeting(.morning, name: "Noor") == "Good morning, Noor.")
        #expect(en.format.greeting(.stillUp, name: "Noor") == "Still up, Noor?")
    }

    @Test func minutesLeft() {
        #expect(en.minutesLeft(17) == "17 min left")
        #expect(en.minutesLeft(75) == "1 hr 15 min left")
        #expect(ko.minutesLeft(17) == "17분 남음")
    }

    @Test func toastAndMore() {
        #expect(en.movedToToday(1) == "1 task moved to today")
        #expect(en.movedToToday(3) == "3 tasks moved to today")
        #expect(en.showMore(3) == "Show 3 more")
    }
}

// MARK: - Week strip

@MainActor
@Suite struct WeekStripTests {
    /// Today's circle is spoken as "Today, …"; event counts follow; empty days say only the date.
    @Test func dayLabels() {
        let clock = Clock.preview
        let copy = TodayCopy(clock: clock)
        let today = clock.today
        let label = WeekStrip.dayLabel(today, isToday: true, events: 3, clock: clock, copy: copy)
        #expect(label.hasPrefix("Today, "))
        #expect(label.hasSuffix(", 3 events"))
        let empty = WeekStrip.dayLabel(clock.day(today, plus: 1), isToday: false, events: 0, clock: clock, copy: copy)
        #expect(!empty.contains("Today") && !empty.contains("event"))
        let ko = TodayCopy(clock: .previewKorean)
        #expect(WeekStrip.dayLabel(today, isToday: true, events: 1, clock: .previewKorean, copy: ko).hasPrefix("오늘, "))
    }

    /// The strip follows the week-start pref and crosses month boundaries without gaps.
    @Test(arguments: [1, 2])
    func weekStartAndMonthBoundary(weekStart: Int) {
        var prefs = Prefs.preview
        prefs.weekStart = weekStart
        // Thu 31 Dec 2026: the week runs into January 2027.
        let clock = Clock.fixed(at: SampleData.previewNow, prefs: prefs)
        let new = clock.calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 10))!
        let week = clock.week(containing: new)
        #expect(week.count == 7)
        #expect(clock.calendar.component(.weekday, from: week[0]) == weekStart)
        for i in 1..<7 { #expect(clock.day(week[i - 1], plus: 1) == week[i]) }
        #expect(week.contains { clock.calendar.component(.month, from: $0) == 1 })
    }

    /// Busy days keep their beads under the circle (never wider than the disc + 4 pt).
    @Test func busyDayBeadsFit() {
        let clock = Clock.preview
        let today = clock.today
        let events = (0..<12).map { i in
            CalEvent(title: "E\(i)", start: clock.date(on: today, minutes: 480 + i * 30),
                     end: clock.date(on: today, minutes: 480 + i * 30 + 90), categoryID: CalCategory.workID)
        }
        let marks = WeekStrip.marks(events, colorFor: { _ in .blue }, fitting: 44)
        #expect(!marks.isEmpty && marks.count < events.count)
    }
}

@MainActor
@Suite struct WeekEventsTests {
    @Test(arguments: ["Asia/Seoul", "America/New_York", "America/Santiago"])
    func matchesPerDayQueries(zone: String) throws {
        let tz = try #require(TimeZone(identifier: zone))
        let clock = Clock.fixed(at: SampleData.previewNow, prefs: .preview, timeZone: tz)
        let store = HeavySeed.store(clock: clock)
        var day = try #require(clock.calendar.date(from: DateComponents(year: 2025, month: 12, day: 20)))
        for _ in 0..<60 { // ~ a year of weeks incl. both DST changes
            let week = clock.week(containing: day)
            let data = WeekEvents(days: week, clock: clock, store: store)
            for d in week {
                #expect(data.events(on: d)?.map(\.id) == store.events(on: d).map(\.id), "\(zone) \(d)")
            }
            #expect(data.events(on: clock.day(week[0], plus: -1)) == nil)
            day = clock.day(day, plus: 6 * 7 + 3)
        }
    }

    /// On a 25-hour day (DST ends) an event in the last hour keeps its length on the timeline.
    @Test func longDayKeepsTheLastHour() throws {
        let tz = try #require(TimeZone(identifier: "America/New_York"))
        let clock = Clock.fixed(at: SampleData.previewNow, prefs: .preview, timeZone: tz)
        let day = try #require(clock.calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let length = clock.day(day, plus: 1).timeIntervalSince(day) / 60
        #expect(length == 1500)
        let late = CalEvent(title: "Late", start: day.addingTimeInterval(1440 * 60),
                            end: day.addingTimeInterval(1490 * 60), categoryID: CalCategory.workID)
        let layout = try #require(TimelineLayout(events: [late], dayStart: day, dayMinutes: length))
        #expect(layout.items[0].start == 1440 && layout.items[0].end == 1490)
        let squashed = try #require(TimelineLayout(events: [late], dayStart: day))
        #expect(squashed.items[0].end == 1440) // the old 1440 clamp
    }
}

@Suite struct ReadOnlyCopyTests {
    @Test func words() {
        #expect(TodayCopy(clock: .preview).readOnly == "Read only")
        #expect(TodayCopy(clock: .previewKorean).readOnly == "읽기 전용")
    }

    /// The wording Today shares with Calendar and the Editor ("종일", "완료 취소") and 해요체 hints.
    @Test func sharedWording() {
        let en = TodayCopy(clock: .preview), ko = TodayCopy(clock: .previewKorean)
        #expect(ko.allDay == "종일")
        #expect(ko.markDone("A", isDone: true) == "완료 취소: A")
        #expect(ko.markDone("A", isDone: false) == "완료로 표시: A")
        #expect(en.openEventHint == "Opens the event")
        #expect(en.openTaskHint == "Opens the task")
        let hints = [ko.openEventHint, ko.openTaskHint, ko.viewHint, ko.showInCalendarHint]
        #expect(hints == ["일정을 열어요", "할 일을 열어요", "자세히 보여 줘요", "캘린더에서 이날을 보여 줘요"])
        #expect(hints.allSatisfy { $0.hasSuffix("요") })
    }
}

// MARK: - Actions

@MainActor
@Suite struct TodayActionsTests {
    /// "Move all to today" then Undo: the overdue task is back under From earlier (due yesterday)
    /// and gone from today's list, so the headline count returns to 5.
    @Test func moveAllThenUndoRestores() throws {
        let clock = Clock.preview
        let today = clock.today
        let store = InMemoryStore(clock: clock)
        let late = store.overdueTasks(today: today)
        let openBefore = store.tasks(on: today).filter { !$0.isDone }.count
        try #require(late.map(\.title) == ["Send invoice to Lumen"])

        let snapshot = TodayActions.moveToToday(late, today: today, in: store)
        #expect(store.overdueTasks(today: today).isEmpty)
        #expect(store.tasks(on: today).filter { !$0.isDone }.count == openBefore + 1)

        TodayActions.restore(snapshot, in: store)
        #expect(store.overdueTasks(today: today).map(\.id) == late.map(\.id))
        #expect(store.overdueTasks(today: today).first?.dueDay == clock.day(today, plus: -1))
        #expect(!store.tasks(on: today).contains { $0.id == late[0].id })
        #expect(store.tasks(on: today).filter { !$0.isDone }.count == openBefore)
    }

    /// The move keeps the task's time and order.
    @Test func moveKeepsTimeAndOrder() {
        let clock = Clock.preview
        let today = clock.today
        var late = CalTask(title: "Late", dueDay: clock.day(today, plus: -3), dueTime: DateComponents(hour: 8, minute: 15),
                           categoryID: CalCategory.workID, order: 42)
        let store = InMemoryStore(categories: CalCategory.defaults, events: [], tasks: [late], calendar: clock.calendar)
        TodayActions.moveToToday([late], today: today, in: store)
        late.dueDay = today
        #expect(store.task(id: late.id) == late)
    }
}
