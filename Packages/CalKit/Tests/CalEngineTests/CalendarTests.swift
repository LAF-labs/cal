import Foundation
import Testing
import CalCore
@testable import CalEngine

@Suite struct FeatureCalendarTests {

    // MARK: Copy

    @Test func dayLoadBuckets() {
        #expect(DayLoad(busy: 0) == .open)
        #expect(DayLoad(busy: 1) == .light)
        #expect(DayLoad(busy: 3) == .light)
        #expect(DayLoad(busy: 4) == .full)
    }

    @Test func englishDayLines() {
        let copy = CalendarCopy(language: .english)
        #expect(copy.dayLine(name: "Tuesday", isPast: false, load: .light) == "Tuesday looks easy.")
        #expect(copy.dayLine(name: "Tuesday", isPast: false, load: .open) == "Tuesday is wide open.")
        #expect(copy.dayLine(name: "Monday", isPast: true, load: .light) == "Monday was light.")
        #expect(copy.dayLine(name: "Monday", isPast: true, load: .open) == "Monday was quiet.")
        #expect(copy.eventsPart("2 events", followedByTasks: true) == "2 events")
        #expect(copy.eventsPart("2 events", followedByTasks: false) == "2 events.")
        #expect(copy.andWord == "and")
        #expect(copy.dayLine(name: "Today", isPast: false, load: .full) == "Today is full.")
    }

    @Test func koreanParticles() {
        let copy = CalendarCopy(language: .korean)
        #expect(copy.dayLine(name: "화요일", isPast: false, load: .light) == "화요일은 여유로워요.")
        #expect(copy.dayLine(name: "어제", isPast: true, load: .open) == "어제는 조용했어요.")
        #expect(copy.eventsPart("일정 2개", followedByTasks: true) == "일정 2개,")
        #expect(copy.dayLine(name: "오늘", isPast: false, load: .full) == "오늘은 바빠요.")
        #expect(CalendarCopy.topicParticle(after: "오늘") == "은")
        #expect(copy.andWord == nil)
    }


    @MainActor @Test func sentenceForSampleDays() {
        let clock = Clock.preview
        let store = InMemoryStore(clock: clock)

        let today = DaySentencePlan(agenda: DayAgenda(day: clock.today, store: store), clock: clock)
        #expect(today.dayLine.hasPrefix("Today "))
        #expect(today.emptyLine == nil)

        // A day far from the sample data is empty.
        let empty = DaySentencePlan(agenda: DayAgenda(day: clock.day(clock.today, plus: 300), events: [], tasks: []), clock: clock)
        #expect(empty.dayLine.hasSuffix("is wide open."))
        #expect(empty.emptyLine == "Tap + to plan something.")
        #expect(empty.eventsText == nil && empty.tasksText == nil)

        let past = DaySentencePlan(agenda: DayAgenda(day: clock.day(clock.today, plus: -300), events: [], tasks: []), clock: clock)
        #expect(past.dayLine.hasSuffix("was quiet."))
        #expect(past.emptyLine == "Nothing was planned.")
    }
}
