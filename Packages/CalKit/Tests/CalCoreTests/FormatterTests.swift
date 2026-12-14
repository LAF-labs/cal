import Foundation
import Testing
@testable import CalCore

@Suite struct FormatterTests {
    let en = Clock.preview.format
    let ko = Clock.previewKorean.format
    let clock = Clock.preview

    var en12: CalFormatter {
        CalFormatter(clock: .fixed(at: SampleData.previewNow, prefs: Prefs(weekStart: 2, hour24: false)))
    }
    var ko12: CalFormatter {
        CalFormatter(clock: .fixed(at: SampleData.previewNow, prefs: Prefs(hour24: false), locale: Locale(identifier: "ko_KR")))
    }

    func at(_ h: Int, _ m: Int) -> Date { clock.date(on: clock.today, minutes: h * 60 + m) }

    @Test func times24() {
        #expect(en.time(at(9, 28)) == "9:28")
        #expect(en.time(at(18, 5)) == "18:05")
        #expect(ko.time(at(9, 28)) == "9:28")
        #expect(en.time(minutes: 1440 + 60) == "1:00")
    }

    @Test func times12() {
        #expect(en12.time(at(9, 28)) == "9:28 AM")
        #expect(en12.time(at(18, 5)) == "6:05 PM")
        #expect(ko12.time(at(9, 28)) == "오전 9:28")
        #expect(ko12.time(at(18, 5)) == "오후 6:05")
    }

    @Test func ranges() {
        #expect(en.timeRange(at(9, 0), at(9, 45)) == "9:00 – 9:45")
        #expect(en12.timeRange(at(9, 0), at(9, 45)) == "9:00 – 9:45 AM")
        #expect(en12.timeRange(at(11, 0), at(13, 30)) == "11:00 AM – 1:30 PM")
        #expect(ko12.timeRange(at(9, 0), at(9, 45)) == "오전 9:00 – 9:45")
        #expect(ko12.timeRange(at(11, 0), at(13, 30)) == "오전 11:00 – 오후 1:30")
    }

    @Test func durations() {
        #expect(en.durationShort(45 * 60) == "45m")
        #expect(en.durationShort(3600) == "1h")
        #expect(en.durationShort(90 * 60) == "1h 30m")
        #expect(en.durationWords(3600) == "1 hr")
        #expect(en.durationWords(150 * 60) == "2 hrs 30 min")
        #expect(en.durationWords(30 * 60) == "30 min")
        #expect(ko.durationShort(90 * 60) == "1시간 30분")
        #expect(ko.durationWords(45 * 60) == "45분")
    }

    @Test func relativeDays() {
        let today = clock.today
        #expect(en.relativeDayPhrase(today, today: today) == "today")
        #expect(en.relativeDayPhrase(clock.day(today, plus: 1), today: today) == "tomorrow")
        #expect(en.relativeDayPhrase(clock.day(today, plus: -1), today: today) == "yesterday")
        #expect(en.relativeDayPhrase(clock.day(today, plus: 3), today: today) == "on Monday")
        #expect(en.relativeDayPhrase(clock.day(today, plus: 7), today: today) == "on Fri, Jan 30")
        #expect(ko.relativeDayPhrase(today, today: today) == "오늘")
        #expect(ko.relativeDayPhrase(clock.day(today, plus: 1), today: today) == "내일")
        #expect(ko.relativeDayPhrase(clock.day(today, plus: 3), today: today) == "월요일")
        #expect(ko.relativeDayPhrase(clock.day(today, plus: 7), today: today) == "1월 30일 (금)")
        #expect(en.relativeDayName(clock.day(today, plus: 4), today: today) == "Tuesday")
        #expect(en.relativeDayName(today, today: today) == "Today")
    }

    @Test func datesShowYearOnlyWhenDifferent() {
        let today = clock.today
        let nextYear = clock.calendar.date(byAdding: .year, value: 1, to: today)!
        #expect(en.shortDate(today, today: today) == "Fri, Jan 23")
        #expect(en.shortDate(nextYear, today: today).contains("2027"))
        #expect(en.lateLabel(clock.day(today, plus: -1), today: today) == "Yesterday")
        #expect(en.lateLabel(clock.day(today, plus: -3), today: today) == "Jan 20")
        #expect(ko.lateLabel(clock.day(today, plus: -3), today: today) == "1월 20일")
        #expect(en.monthName(today) == "January")
        #expect(ko.monthName(today) == "1월")
    }

    @Test func counts() {
        #expect(en.count(1, .event) == "1 event")
        #expect(en.count(3, .event) == "3 events")
        #expect(en.count(0, .task) == "0 tasks")
        #expect(en.count(1, .task) == "1 task")
        #expect(ko.count(3, .event) == "일정 3개")
        #expect(ko.count(1, .task) == "할 일 1개")
    }

    @Test func greetings() {
        #expect(Greeting(minutes: 9 * 60 + 28) == .morning)
        #expect(Greeting(minutes: 4 * 60) == .stillUp)
        #expect(Greeting(minutes: 22 * 60) == .stillUp)
        #expect(Greeting(minutes: 13 * 60) == .afternoon)
        #expect(Greeting(minutes: 17 * 60) == .evening)
        #expect(en.greeting(.morning, name: "Noor") == "Good morning, Noor.")
        #expect(en.greeting(.stillUp, name: nil) == "Still up?")
        #expect(ko.greeting(.morning, name: "Noor") == "Noor님, 좋은 아침이에요.")
    }

    @Test func alerts() {
        #expect(en.alertLabel(nil, isTask: false) == "No alert")
        #expect(en.alertLabel(0, isTask: false) == "At start")
        #expect(en.alertLabel(0, isTask: true) == "At time")
        #expect(en.alertLabel(15 * 60, isTask: false) == "15 min before")
        #expect(en.alertLabel(3600, isTask: false) == "1 hr before")
        #expect(en.alertLabel(2 * 3600, isTask: false) == "2 hrs before")
        #expect(en.alertLabel(90 * 60, isTask: false) == "90 min before")
        #expect(en.alertLabel(86_400, isTask: false) == "1 day before")
        #expect(en.alertLabel(2 * 86_400, isTask: false) == "2 days before")
        #expect(ko.alertLabel(2 * 3600, isTask: false) == "2시간 전")
        #expect(ko.alertLabel(600, isTask: false) == "10분 전")
        #expect(ko.alertLabel(nil, isTask: true) == "알림 없음")
    }

    /// English uses the same unit words for lengths and alerts ("1 hr", "10 min").
    @Test func englishUnitsMatchAcrossDurationsAndAlerts() {
        for (seconds, words) in [(600.0, "10 min"), (3600, "1 hr"), (7200, "2 hrs")] {
            #expect(en.durationWords(seconds) == words)
            #expect(en.alertLabel(seconds, isTask: false) == words + " before")
        }
    }

    @Test func categoryNamesLocalize() {
        let ko = Locale(identifier: "ko_KR")
        #expect(CalCategory.work.localizedName(locale: ko) == "업무")
        #expect(CalCategory.work.localizedName(locale: Locale(identifier: "en_US")) == "Work")
        var renamed = CalCategory.work
        renamed.name = "Studio"
        #expect(renamed.localizedName(locale: ko) == "Studio")
    }
}

@Suite struct KoreanParticleTests {
    @Test func objectParticles() {
        #expect(CalFormatter.objectParticle("리스본 항공권 예매") == "를")
        #expect(CalFormatter.objectParticle("치과 예약") == "을")
        #expect(CalFormatter.objectParticle("Team sync") == "를")
        #expect(CalFormatter.objectParticle("Mail") == "을")
        #expect(CalFormatter.objectParticle("회의 3") == "을")
    }
    @Test func otherParticles() {
        #expect(CalFormatter.subjectParticle("업무") == "가")
        #expect(CalFormatter.subjectParticle("건강") == "이")
        #expect(CalFormatter.directionParticle("업무") == "로")
        #expect(CalFormatter.directionParticle("내일") == "로")
        #expect(CalFormatter.directionParticle("건강") == "으로")
        // Final ㄹ behind a bracket, English and digits (launch audit).
        #expect(CalFormatter.directionParticle("2월 1일 (일)") == "로")
        #expect(CalFormatter.directionParticle("2월 2일 (월)") == "로")
        #expect(CalFormatter.directionParticle("Hotel") == "로")
        #expect(CalFormatter.directionParticle("Room 1") == "로")
        #expect(CalFormatter.directionParticle("Room 3") == "으로")
        #expect(CalFormatter.objectParticle("Dinner") == "를")
        #expect(CalFormatter.objectParticle("Team meeting") == "을")
        #expect(CalFormatter.objectParticle("Book") == "을")
        #expect(CalFormatter.objectParticle("Report") == "를")
        #expect(CalFormatter.objectParticle("Yoga") == "를")
        #expect(CalFormatter.objectParticle("‘장보기’") == "를")
    }
}
