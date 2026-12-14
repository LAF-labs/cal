import Foundation
import Testing
@testable import CalCore

@Suite struct ClockTests {
    let clock = Clock.preview

    @Test func previewNowIsFriday23January() {
        let c = clock.calendar.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: clock.now())
        #expect(c.year == 2026 && c.month == 1 && c.day == 23)
        #expect(c.hour == 9 && c.minute == 28)
        #expect(c.weekday == 6) // Friday
    }

    @Test func weekStartsOnMondayFromPrefs() {
        let week = clock.week(containing: clock.today)
        #expect(week.count == 7)
        #expect(clock.calendar.component(.day, from: week[0]) == 19) // Mon 19 Jan
        #expect(clock.calendar.component(.weekday, from: week[0]) == 2)
        #expect(clock.calendar.component(.day, from: week[6]) == 25)
    }

    @Test func weekStartFollowsSundayPref() {
        let sunday = Clock.fixed(at: SampleData.previewNow, prefs: Prefs(weekStart: 1))
        #expect(sunday.calendar.component(.day, from: sunday.startOfWeek(sunday.today)) == 18)
        #expect(sunday.orderedWeekdaySymbols(.short).first == "Sun")
        #expect(clock.orderedWeekdaySymbols(.short).first == "Mon")
    }

    @Test func monthGridPadsToWholeWeeks() {
        let grid = clock.monthGrid(clock.today)
        #expect(grid.count % 7 == 0)
        #expect(grid.count == 35) // Jan 2026 starts on Thursday: 3 lead + 31 + 1 tail
        #expect(grid.filter(\.isInMonth).count == 31)
        #expect(clock.calendar.component(.day, from: grid[0].day) == 29) // Mon 29 Dec
        #expect(grid[3].isInMonth && clock.calendar.component(.day, from: grid[3].day) == 1)
    }

    @Test func dayArithmetic() {
        let tomorrow = clock.day(clock.today, plus: 1)
        #expect(clock.daysBetween(clock.today, tomorrow) == 1)
        #expect(clock.daysBetween(tomorrow, clock.today) == -1)
        #expect(clock.daysBetween(clock.now(), clock.today) == 0)
        let feb = clock.month(clock.today, plus: 1)
        #expect(clock.calendar.component(.month, from: feb) == 2)
        #expect(clock.monthInterval(clock.today).duration == 31 * 86_400)
    }

    @Test func minutesAndNextHalfHour() {
        #expect(clock.minutesIntoDay(clock.now()) == 9 * 60 + 28)
        #expect(clock.minutesIntoDay(clock.nextHalfHour()) == 9 * 60 + 30)
        let late = clock.date(on: clock.today, minutes: 1440 + 30)
        #expect(clock.daysBetween(clock.today, late) == 1)
        #expect(clock.minutesIntoDay(late) == 30)
    }

    @Test func prefsFirstName() {
        #expect(Prefs(name: "  Noor Haddad ").firstName == "Noor")
        #expect(Prefs(name: "   ").firstName == nil)
    }
}

@Suite @MainActor struct InMemoryStoreTests {
    let clock = Clock.preview

    @Test func sampleTodayMatchesPrototype() {
        let store = InMemoryStore(clock: clock)
        let events = store.events(on: clock.today)
        #expect(events.map(\.title) == ["Morning routine", "Team sync", "Deep work"])
        #expect(events.first { $0.title == "Deep work" }?.doNotDisturb == true)
        let tasks = store.tasks(on: clock.today)
        #expect(tasks.count == 7)
        #expect(tasks.filter(\.isDone).count == 2)
        #expect(store.overdueTasks(today: clock.today).map(\.title) == ["Send invoice to Lumen"])
        #expect(store.somedayTasks.count == 2)
    }

    @Test func allDayEventSortsFirst() {
        let store = InMemoryStore(clock: clock)
        let sunday = clock.day(clock.today, plus: 2)
        let events = store.events(on: sunday)
        #expect(events.first?.title == "Mom’s birthday")
        #expect(events.first?.isAllDay == true)
    }

    @Test func undoValues() {
        let store = InMemoryStore(clock: clock, sample: false)
        let task = CalTask(title: "Test", dueDay: clock.today, categoryID: CalCategory.workID)
        #expect(store.save(task) == nil)
        var edited = store.task(id: task.id)!
        edited.title = "Edited"
        #expect(store.save(edited)?.title == "Test")
        let before = store.toggleDone(edited)
        #expect(before.isDone == false)
        #expect(store.task(id: task.id)?.isDone == true)
        #expect(store.task(id: task.id)?.doneAt != nil)
        let deleted = store.delete(store.task(id: task.id)!)
        #expect(deleted?.title == "Edited")
        #expect(store.tasks.isEmpty)
        store.save(deleted!)
        #expect(store.tasks.count == 1)
    }

    @Test func deletingCategoryReassignsItems() {
        let store = InMemoryStore(clock: clock)
        let workCount = store.tasks.filter { $0.categoryID == CalCategory.workID }.count
        store.delete(.work)
        #expect(store.category(id: CalCategory.workID) == nil)
        #expect(store.tasks.filter { $0.categoryID == CalCategory.personalID }.count >= workCount)
    }

    @Test func moveOverdueReturnsPreviousValues() {
        let store = InMemoryStore(clock: clock)
        let before = store.moveOverdue(to: clock.today)
        #expect(before.map(\.title) == ["Send invoice to Lumen"])
        #expect(store.overdueTasks(today: clock.today).isEmpty)
        #expect(store.tasks(on: clock.today).contains { $0.title == "Send invoice to Lumen" })
        before.forEach { store.save($0) }
        #expect(store.overdueTasks(today: clock.today).count == 1)
    }

    @Test func scopedSaveDefaultsToWholeSeries() {
        let store = InMemoryStore(clock: clock)
        var e = store.events(on: clock.today)[1]
        let start = e.start
        e.title = "Renamed"
        #expect(store.save(e, scope: .thisEvent, occurrenceStart: start)?.title == "Team sync")
        #expect(store.event(id: e.id)?.title == "Renamed")
        #expect(store.delete(e, scope: .allEvents, occurrenceStart: start) != nil)
    }

    @Test func occurrenceLookupFindsTheTappedDay() {
        let store = InMemoryStore(clock: clock)
        let e = store.events(on: clock.today)[1]
        #expect(store.occurrence(id: e.id, start: e.start)?.start == e.start)
        #expect(store.occurrence(id: e.id, start: e.start.addingTimeInterval(1800))?.id == e.id)
        #expect(store.occurrence(id: UUID(), start: e.start) == nil)
    }

    @Test func koreanSampleKeepsIconsAndLogic() {
        var ko = clock
        ko.locale = Locale(identifier: "ko_KR")
        let en = InMemoryStore(clock: clock).events(on: clock.today)
        let kr = InMemoryStore(clock: ko, localizedSample: true).events(on: clock.today)
        #expect(kr.map(\.title).contains("집중 작업"))
        #expect(kr.map(\.resolvedIconName) == en.map(\.resolvedIconName))
        #expect(kr.map { $0.recurrence != nil } == en.map { $0.recurrence != nil })
        #expect(InMemoryStore(clock: ko).events(on: clock.today).map(\.title) == en.map(\.title))
    }

    @Test func displaySortSinksDoneAndOrdersByTime() {
        let store = InMemoryStore(clock: clock)
        let sorted = store.tasks(on: clock.today).sorted(by: CalSort.tasksForDisplay)
        let firstTwo = sorted.prefix(2).map(\.title)
        let lastTwoDone = sorted.suffix(2).allSatisfy(\.isDone)
        #expect(firstTwo == ["Reply to Mateo’s email", "Pick up dry cleaning"])
        #expect(lastTwoDone)
    }

    @Test func deleteCategoryMovesItemsAndReturnsUndo() throws {
        let store = InMemoryStore(clock: clock)
        let homeCount = store.itemCount(inCategory: CalCategory.homeID)
        #expect(homeCount > 0)
        let result = try #require(store.deleteCategory(.home, moveItemsTo: CalCategory.healthID))
        #expect(store.category(id: CalCategory.homeID) == nil)
        #expect(store.itemCount(inCategory: CalCategory.homeID) == 0)
        #expect(result.tasks.count + result.events.count == homeCount)
        #expect(result.tasks.allSatisfy { $0.categoryID == CalCategory.homeID })
        #expect(store.deleteCategory(.health, moveItemsTo: CalCategory.health.id) == nil) // same target
        store.save(result.category)
        result.tasks.forEach { store.save($0) }
        result.events.forEach { store.save($0) }
        #expect(store.itemCount(inCategory: CalCategory.homeID) == homeCount)
    }

    @Test func unknownColorDecodesAsBlue() throws {
        let decoded = try JSONDecoder().decode([CategoryColor].self, from: Data(#"["pink","ultraviolet"]"#.utf8))
        #expect(decoded == [.pink, .blue])
        #expect(CategoryColor.allCases.count == 8)
        #expect(CategoryColor.decoding(nil) == .blue)
    }

    @Test func appAnchorsSampleOnRealToday() {
        let other = Clock.fixed(at: Date(timeIntervalSince1970: 1_796_600_000), prefs: .preview)
        let store = InMemoryStore(clock: other)
        #expect(store.tasks(on: other.today).count == 7)
        #expect(store.events(on: other.today).count == 3)
    }
}

@Suite struct ToastTests {
    @Test func subjectFillsPlaceholder() throws {
        let t = Toast("‘%@’을(를) 내일로 옮겼어요", subject: "리스본 항공권 예매")
        #expect(t.fullText == "‘리스본 항공권 예매’을(를) 내일로 옮겼어요")
        let parts = try #require(t.subjectParts)
        #expect(parts.before == "‘")
        #expect(parts.after == "’을(를) 내일로 옮겼어요")
    }

    @Test func plainToastIsUnchanged() {
        let t = Toast("3 tasks moved to today")
        #expect(t.fullText == "3 tasks moved to today")
        #expect(t.subjectParts == nil)
    }
}
