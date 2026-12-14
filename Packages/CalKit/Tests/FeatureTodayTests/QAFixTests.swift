import Foundation
import SwiftUI
import UIKit
import Testing
import CalCore
import CalDesign
@testable import FeatureToday

/// Regression tests for docs/qa-report.md TC-1 … TC-6 (Today side).
@MainActor
@Suite struct QAFixTests {
    let clock = Clock.preview
    var today: Date { clock.today }

    func event(_ title: String, _ start: Int, _ end: Int, day: Date? = nil, id: UUID = UUID()) -> CalEvent {
        let d = day ?? today
        return CalEvent(id: id, title: title, start: clock.date(on: d, minutes: start), end: clock.date(on: d, minutes: end),
                        categoryID: CalCategory.workID)
    }

    // MARK: TC-1

    /// A ticked overdue task stays under "From earlier", struck through, in its place, until the
    /// day ends; Undo (save the task as it was) brings it back open, once.
    @Test func tickedOverdueTaskStaysOnTheCard() throws {
        let store = InMemoryStore(clock: clock)
        let late = store.overdueTasks(today: today)
        let task = try #require(late.first)
        var kept: Set<UUID> = []

        kept.insert(task.id)
        let old = store.toggleDone(task)
        #expect(store.overdueTasks(today: today).allSatisfy { $0.id != task.id }) // the store files it away
        let shown = TodayActions.lateTasks(today: today, kept: kept, in: store)
        #expect(shown.map(\.id) == late.map(\.id))
        #expect(shown.first { $0.id == task.id }?.isDone == true)

        // Without the session's memory (a new day) it's gone.
        #expect(TodayActions.lateTasks(today: today, kept: [], in: store).allSatisfy { $0.id != task.id })

        // Undo.
        store.save(old)
        let undone = TodayActions.lateTasks(today: today, kept: kept, in: store)
        #expect(undone.filter { $0.id == task.id }.count == 1)
        #expect(undone.first { $0.id == task.id }?.isDone == false)
    }

    @Test func tickedTodayTaskIsNotLate() {
        let store = InMemoryStore(clock: clock)
        let todays = store.tasks(on: today)
        let kept = Set(todays.map(\.id))
        for t in todays where !t.isDone { store.toggleDone(t) }
        let late = TodayActions.lateTasks(today: today, kept: kept, in: store)
        #expect(late.allSatisfy { TodayActions.isOverdue($0, today: today) })
        #expect(Set(late.map(\.id)).isDisjoint(with: kept))
    }

    @Test func doneToastCopy() {
        let en = TodayCopy(clock: .preview), ko = TodayCopy(clock: .previewKorean)
        #expect(Toast(en.doneToast, subject: "Pay rent").fullText == "Done “Pay rent”")
        #expect(Toast(ko.doneToast, subject: "월세 내기").fullText == "‘월세 내기’ 완료했어요")
    }

    // MARK: TC-2

    /// Two occurrences of one series on the same day (a daily 22:00–06:00 event) get distinct keys.
    @Test func occurrencesHaveDistinctKeys() {
        let id = UUID()
        let yesterday = clock.day(today, plus: -1)
        let a = CalEvent(id: id, title: "Night shift", start: clock.date(on: yesterday, minutes: 22 * 60),
                         end: clock.date(on: today, minutes: 6 * 60), categoryID: CalCategory.workID)
        let b = CalEvent(id: id, title: "Night shift", start: clock.date(on: today, minutes: 22 * 60),
                         end: clock.date(on: clock.day(today, plus: 1), minutes: 6 * 60), categoryID: CalCategory.workID)
        #expect(a.id == b.id)
        #expect(a.occurrenceKey != b.occurrenceKey)
        let layout = TimelineLayout(events: [a, b], dayStart: today)
        #expect(Set(layout?.items.map(\.id) ?? []).count == 2)
    }

    // MARK: TC-3

    @Test func multiDayEventIsAChipNotACapsule() {
        // Conference Mon 09:00 – Wed 17:00, seen on the middle day and the first day.
        let monday = clock.day(today, plus: -1), wednesday = clock.day(today, plus: 1)
        let conf = CalEvent(title: "Conference", start: clock.date(on: monday, minutes: 540),
                            end: clock.date(on: wednesday, minutes: 1020), categoryID: CalCategory.workID)
        for day in [monday, today, wednesday] {
            #expect(TimelineLayout.spansDay(conf, dayStart: day))
        }
        let sync = event("Sync", 600, 630)
        let layout = TimelineLayout(events: [conf, sync], dayStart: today)
        #expect(layout?.items.map(\.event.title) == ["Sync"])
        #expect(layout?.items.first?.lane == 0)
    }

    @Test func overnightEventStaysOnTheTimelineButIsCapped() throws {
        let late = event("Release night", 6 * 60, 24 * 60)
        #expect(!TimelineLayout.spansDay(late, dayStart: today))
        let layout = try #require(TimelineLayout(events: [late], dayStart: today))
        // 18 h covered → 180 + 900 × 0.12 = 288 min-units → 384 pt (not 1,440).
        #expect(abs(layout.items[0].height - 384) < 0.01)
        // A 90-minute event keeps its true length.
        let short = try #require(TimelineLayout(events: [event("a", 600, 690)], dayStart: today))
        #expect(short.items[0].height == 120)
    }

    @Test func eventRangeShowsDatesAcrossDays() {
        let f = clock.format
        let sameDay = event("a", 540, 1020)
        #expect(f.eventRange(sameDay) == f.timeRange(sameDay.start, sameDay.end))
        let toMidnight = event("b", 22 * 60, 24 * 60)
        #expect(f.eventRange(toMidnight) == f.timeRange(toMidnight.start, toMidnight.end))
        let conf = CalEvent(title: "Conference", start: clock.date(on: today, minutes: 540),
                            end: clock.date(on: clock.day(today, plus: 2), minutes: 1020), categoryID: CalCategory.workID)
        let range = f.eventRange(conf)
        #expect(range.hasPrefix(f.dayMonth(conf.start) + ", "))
        #expect(range.contains(" – " + f.dayMonth(conf.end) + ", "))
        let ko = Clock.previewKorean.format
        #expect(ko.eventRange(conf) == ko.dayMonth(conf.start) + " " + ko.time(conf.start) + " – "
                + ko.dayMonth(conf.end) + " " + ko.time(conf.end))
    }

    // MARK: TC-4

    @Test func headlineCountsAllDayEvents() {
        let birthday = CalEvent(title: "Mom’s birthday", start: today, end: clock.day(today, plus: 1),
                                isAllDay: true, categoryID: CalCategory.homeID)
        let counted = TodayHeadline.counted([birthday])
        #expect(counted.count == 1)
        let text = TodayCopy.plainText(TodayCopy(clock: clock).scheduleLine(day: today, today: today, events: counted.count, openTasks: 0))
        #expect(text == "1 event today.")
    }

    // MARK: TC-5

    @Test func taskRowsAre52Points() {
        let task = CalTask(title: "Pay rent", dueDay: today, categoryID: CalCategory.homeID)
        let card = TasksCard(late: [], today: [task], todayDate: today, isExpanded: .constant(false),
                             copy: TodayCopy(clock: clock), colorFor: { _ in .blue },
                             onToggle: { _ in }, onOpen: { _ in }, onMoveLate: {}, onToggleMore: { _ in })
            .environment(\.clock, clock)
            .fixedSize(horizontal: false, vertical: true) // as in the scroll view: ideal height
        let size = UIHostingController(rootView: card).sizeThatFits(in: CGSize(width: 362, height: 1000))
        #expect(abs(size.height - (CalMetrics.taskRow + 12)) < 0.5) // 6 pt card padding above and below
    }

    // MARK: TC-6

    @Test func fourOverlappingEventsDontStack() throws {
        let events = (0..<5).map { event("e\($0)", 600, 660) }
        let layout = try #require(TimelineLayout(events: events, dayStart: today))
        let drawn = layout.items.filter { !$0.isCollapsed }
        #expect(drawn.map(\.lane) == [0, 1])
        #expect(layout.items.filter(\.isCollapsed).count == 3)
        #expect(layout.overflows == [TimelineLayout.Overflow(cluster: 0, top: 0, count: 3)])
        #expect(layout.items.allSatisfy { $0.clusterLanes == TimelineLayout.maxLanes })

        // Three overlapping keep three capsule lanes and no marker.
        let three = try #require(TimelineLayout(events: Array(events.prefix(3)), dayStart: today))
        #expect(three.items.map(\.lane) == [0, 1, 2])
        #expect(three.overflows.isEmpty)
    }
}
