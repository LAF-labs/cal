import Testing
import Foundation
@testable import CalCore

@Suite struct LocalizationCoreTests {
    @Test func fillDoesNotDoubleAnAbbreviationsPeriod() {
        #expect(Localizer.fill("Il fera beau {day}.", ["day": "le 1 févr."]) == "Il fera beau le 1 févr.")
        #expect(Localizer.fill("Nothing planned {day}.", ["day": "today"]) == "Nothing planned today.")
        #expect(Localizer.fill("{day}, {n}.", ["day": "Mo.", "n": "3"]) == "Mo., 3.")
    }

    @Test func joinsWithoutSpace() {
        #expect(SentenceTemplate.join(["今天", "没有", "安排。"]) == "今天没有安排。")
        #expect(SentenceTemplate.join(["今日は", "予定3件、", "タスク2件あります。"]) == "今日は予定3件、タスク2件あります。")
        #expect(SentenceTemplate.join(["昨天有", "3 个日程", "和", "2 项待办。"]) == "昨天有 3 个日程和 2 项待办。")
        #expect(SentenceTemplate.join(["Es gibt heute", "Regen", "."]) == "Es gibt heute Regen.")
        #expect(SentenceTemplate.join(["You have", "3 events,", "2 tasks"]) == "You have 3 events, 2 tasks")
        #expect(SentenceTemplate.join(["오늘", "일정 3개,", "할 일 2개"]) == "오늘 일정 3개, 할 일 2개")
    }
}
