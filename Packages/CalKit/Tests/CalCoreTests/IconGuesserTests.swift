import Testing
@testable import CalCore

@Suite struct IconGuesserTests {
    @Test(arguments: [
        ("Team sync", "people"),
        ("Design review", "people"),
        ("Deep work", "laptop"),
        ("Morning routine", "cup"),
        ("Coffee with Sam", "cup"),
        ("Lunch break", "fork"),
        ("Farmers market", "leaf"),
        ("Yoga with Priya", "yoga"),
        ("Evening walk", "run"),
        ("Product launch", "flag"),
        ("Flight to Lisbon", "plane"),
        ("Dentist", "tooth"),
        ("Mom’s birthday", "cake"),
        ("Wrap Idris’s present", "gift"),
        ("Call Grandma", "phone"),
        ("Pay rent", "money"),
    ])
    func english(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: CalCategory.personalID) == icon)
    }

    @Test(arguments: [
        ("팀 회의", "people"),
        ("점심 약속", "fork"),
        ("요가 수업", "yoga"),
        ("치과", "tooth"),
        ("엄마 생일", "cake"),
        ("공항 가기", "plane"),
        ("장보기", "cart"),
    ])
    func korean(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: CalCategory.personalID) == icon)
    }

    @Test func caseInsensitive() {
        #expect(IconGuesser.guess(title: "GYM", category: nil) == "dumbbell")
    }

    @Test func wordBoundaries() {
        #expect(IconGuesser.guess(title: "Run club", category: nil) == "run")
        #expect(IconGuesser.guess(title: "Brunch", category: nil) == "fork") // "run" needs a word start
    }

    @Test func fallsBackToCategory() {
        #expect(IconGuesser.guess(title: "Zxqv", category: CalCategory.workID) == "laptop")
        #expect(IconGuesser.guess(title: "", category: CalCategory.healthID) == "leaf")
        #expect(IconGuesser.guess(title: "Zxqv", category: "custom") == "cal")
        #expect(IconGuesser.guess(title: "Zxqv", category: nil) == "cal")
    }

    @Test func autoIconOnEvents() {
        var e = CalEvent(title: "Team sync", start: .now, end: .now, categoryID: CalCategory.workID)
        #expect(e.resolvedIconName == "people")
        e.iconName = "star"; e.iconIsAuto = false
        #expect(e.resolvedIconName == "star")
    }
}
