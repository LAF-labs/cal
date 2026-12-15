import XCTest

/// Layout checks that must hold on every iPhone size. Run them on the smallest and the largest
/// phone with `tools/sizes/uitest.sh` (iPhone SE 3rd gen, 375×667 with a home button, then
/// iPhone 17 Pro Max, 440×956; one simulator at a time, each deleted after). Not part of the
/// `tools/ci.sh` smoke gate, which runs on one iPhone 17 Pro.
///
/// English, sample data, the clock pinned to Tue 8 Dec 2026 15:20 (labels below depend on it).
@MainActor
final class DeviceSizeTests: XCTestCase {
    var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = true
    }

    override func tearDown() async throws {
        app?.terminate()
    }

    func launch(sampleData: Bool = true, _ extra: [String] = []) {
        let app = XCUIApplication()
        app.launchArguments = (sampleData ? ["-useSampleData", "-screenshotNow", "2026-12-08T15:20"] : [])
            + ["-uiAppearance", "dark", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        app.launch()
        self.app = app
        if sampleData {
            XCTAssertTrue(app.buttons[CalA11yID.tab("today")].waitForExistence(timeout: 15), "Today tab missing")
        }
    }

    // MARK: Helpers

    var window: CGRect { app.windows.firstMatch.frame }
    func id(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier].firstMatch }
    func button(_ label: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch }
    func wait(_ s: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
    var size: String { "\(Int(window.width))×\(Int(window.height))" }

    /// The on-screen keyboard's top edge, or nil when none shows (a hardware keyboard is attached).
    func keyboardTop(timeout: TimeInterval = 4) -> CGFloat? {
        let kb = app.keyboards.firstMatch
        guard kb.waitForExistence(timeout: timeout) else { return nil }
        wait(0.8)   // let it finish sliding in
        closeKeyboardIntro()
        return kb.frame.height > 50 && kb.frame.minY < window.maxY - 10 ? kb.frame.minY : nil
    }

    /// A fresh simulator puts the QuickPath intro over the first keyboard.
    func closeKeyboardIntro() {
        let intro = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Speed up your typing'")).firstMatch
        guard intro.exists else { return }
        // Its own Continue, below the intro text (the welcome screen has a Continue too).
        let below = app.buttons.matching(NSPredicate(format: "label == 'Continue'")).allElementsBoundByIndex
            .first { $0.frame.minY > intro.frame.minY }
        (below ?? app.buttons["Continue"].firstMatch).tap()
        wait(0.6)
    }

    func assertInside(_ e: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let f = e.frame, w = window.insetBy(dx: -0.5, dy: -0.5)
        XCTAssertTrue(w.contains(f), "\(what) \(f) leaves the \(size) window", file: file, line: line)
    }

    func assertAbove(_ e: XCUIElement, keyboard top: CGFloat, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.exists, "\(what) missing", file: file, line: line)
        XCTAssertLessThanOrEqual(e.frame.maxY, top + 0.5, "\(what) \(e.frame) is under the keyboard (top \(top)) on \(size)",
                                 file: file, line: line)
    }

    // MARK: Shell

    /// The tab island and + button sit inside the window, side by side, clear of the bottom edge
    /// (home indicator or home button).
    func testDockFitsAndClearsTheBottomEdge() {
        launch()
        let tabs = ["today", "calendar", "tasks"].map { app.buttons[CalA11yID.tab($0)].firstMatch }
        let add = id(CalA11yID.add)
        for (t, name) in zip(tabs, ["today", "calendar", "tasks"]) {
            assertInside(t, "tab \(name)")
            XCTAssertTrue(t.isHittable, "tab \(name) not hittable on \(size)")
        }
        assertInside(add, "+ button")
        XCTAssertTrue(add.isHittable, "+ not hittable on \(size)")
        XCTAssertLessThan(tabs[2].frame.maxX, add.frame.minX, "island runs into the + button on \(size)")
        XCTAssertLessThanOrEqual(add.frame.maxY, window.maxY - 20, "+ button too close to the bottom edge on \(size)")
    }

    /// Seven days of the week strip and seven columns of the month grid, inside the window and apart.
    func testWeekStripAndMonthGridFit() {
        launch()
        let week = app.buttons.matching(NSPredicate(format: "label MATCHES %@", "^(Today, )?(Sunday|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday), December [0-9]+.*"))
        XCTAssertTrue(week.firstMatch.waitForExistence(timeout: 5))
        // The strip also lays out the weeks either side, off screen: count this week's page only.
        let days = week.allElementsBoundByIndex.filter {
            $0.frame.minY < window.height / 2 && $0.frame.midX > window.minX && $0.frame.midX < window.maxX
        }
        XCTAssertEqual(days.count, 7, "week strip shows \(days.count) days on \(size)")
        for d in days { assertInside(d, "week day '\(d.label)'") }
        let xs = days.map(\.frame).sorted { $0.minX < $1.minX }
        for (a, b) in zip(xs, xs.dropFirst()) { XCTAssertLessThanOrEqual(a.maxX, b.minX + 0.5, "week days overlap on \(size)") }

        app.buttons[CalA11yID.tab("calendar")].firstMatch.tap()
        wait(1.2)
        let grid = app.buttons.matching(NSPredicate(format: "label MATCHES %@", ".*December (1|2|3|4|5|6|7)(,.*)?$"))
        let first = grid.allElementsBoundByIndex.filter { $0.frame.height > 20 }
        XCTAssertGreaterThanOrEqual(first.count, 7, "month grid's first week not found on \(size)")
        for d in first { assertInside(d, "month day '\(d.label)'") }
    }

    /// The week strip (owner, 2026-12-15): a second tap on the picked day stays on Today, and the
    /// strip pages a week per swipe, staying inside the window at every size.
    func testWeekStripPagesAndStaysOnToday() {
        launch()
        func day(_ d: Int) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label MATCHES %@", ".*December \(d)(,.*)?")).allElementsBoundByIndex
                .first { $0.isHittable } ?? app.buttons["no such day"]
        }
        let todayTab = app.buttons[CalA11yID.tab("today")].firstMatch
        XCTAssertTrue(day(9).waitForExistence(timeout: 5), "tomorrow in the week strip")
        day(9).tap(); wait(0.6)
        day(9).tap(); wait(1.2)
        XCTAssertTrue(todayTab.isSelected, "a second tap on the picked day left Today on \(size)")
        XCTAssertTrue(day(9).exists, "week strip gone after the second tap on \(size)")

        day(8).swipeLeft(); wait(1.2)
        XCTAssertTrue(day(16).exists, "next week not shown after a left swipe on \(size)")
        XCTAssertFalse(day(8).exists, "this week still shown after a left swipe on \(size)")
        assertInside(day(16), "next week's day")
        day(16).swipeRight(); wait(1.2)
        XCTAssertTrue(day(8).exists, "back to this week after a right swipe on \(size)")
        day(8).swipeRight(); wait(1.2)
        XCTAssertTrue(day(1).exists, "last week not shown after a right swipe on \(size)")
        todayTab.tap(); wait(1.2)
        XCTAssertTrue(day(8).exists, "re-selecting Today didn't come back to this week on \(size)")
    }

    // MARK: Editor

    /// New event with the keyboard up: the title, the chips and ✓ stay above it.
    func testEditorFieldsClearTheKeyboard() {
        launch()
        id(CalA11yID.add).tap()
        let title = app.textFields["Title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "editor title")
        guard let top = keyboardTop() else { return }   // hardware keyboard: nothing to cover
        assertAbove(title, keyboard: top, "title field")
        assertAbove(button("Date"), keyboard: top, "Date chip")
        assertAbove(button("Time"), keyboard: top, "Time chip")
        XCTAssertTrue(button("Close").isHittable, "✕ not hittable with the keyboard up on \(size)")
    }

    /// ✓ on the keyboard with an empty title ends editing and leaves the placeholder showing
    /// (it used to leave a space behind, which hid "New event").
    func testReturnOnEmptyTitleKeepsThePlaceholder() {
        launch()
        id(CalA11yID.add).tap()
        let title = app.textFields["Title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "editor title")
        guard keyboardTop() != nil else { return }
        app.keyboards.buttons.element(boundBy: app.keyboards.buttons.count - 1).tap()   // ✓ / return
        wait(1.0)
        let value = title.value as? String ?? ""
        XCTAssertTrue(value.isEmpty || value == title.placeholderValue, "title holds '\(value)' after ✓ on an empty title")
    }

    /// The task date panel's "December 2026" stays on one line at AX3 beside "No date" and the arrows.
    func testDatePanelHeaderStaysOnOneLineAtAX3() {
        launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        app.buttons[CalA11yID.tab("tasks")].firstMatch.tap()
        wait(1.0)
        id(CalA11yID.add).tap()
        wait(1.4)
        closeKeyboardIntro()
        let date = button("Date")
        XCTAssertTrue(date.waitForExistence(timeout: 5), "Date chip")
        date.tap()
        wait(1.2)
        // Month and year read as one element, "December, 2026".
        let header = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'December' AND label ENDSWITH '2026'")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 4), "month header")
        let noDate = button("No date")
        XCTAssertTrue(noDate.exists, "No date button")
        // One line of the header is no taller than the 44 pt row it sits in (two lines were ~70).
        XCTAssertLessThan(header.frame.height, 56, "month header wraps (\(header.frame)) on \(size)")
        assertInside(header, "month header")
        assertInside(noDate, "No date")
    }

    /// The icon sheet: five icons a row, all inside the window.
    func testIconSheetFiveAcross() {
        launch()
        id(CalA11yID.add).tap()
        wait(1.4)
        closeKeyboardIntro()
        button("Category").tap()
        wait(1.2)
        let icon = button("Icon")
        if !icon.isHittable { app.swipeUp(velocity: .slow) }
        icon.tap()
        XCTAssertTrue(app.staticTexts["Choose an icon"].waitForExistence(timeout: 4), "icon sheet")
        wait(1.0)
        let search = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Search icons' OR placeholderValue == 'Search icons'")).firstMatch
        let below = search.exists ? search.frame.maxY : 0
        let icons = app.buttons.allElementsBoundByIndex.filter {
            $0.frame.width > 40 && $0.frame.width < 100 && $0.frame.minY > below + 80 && $0.frame.maxY < window.maxY
        }
        XCTAssertFalse(icons.isEmpty, "no icons found")
        let rows = Dictionary(grouping: icons) { Int($0.frame.midY.rounded()) }
        XCTAssertEqual(rows.values.map(\.count).max(), 5, "icon rows hold \(rows.values.map(\.count)) on \(size)")
        for i in icons { assertInside(i, "icon '\(i.label)'") }
    }

    // MARK: Settings

    /// Every Settings row fits the width, top to bottom.
    func testSettingsRowsFit() {
        launch()
        button("Settings").tap()
        XCTAssertTrue(id(CalA11yID.settingsClose).waitForExistence(timeout: 4), "Settings")
        for _ in 0..<4 {
            for row in app.buttons.allElementsBoundByIndex where row.frame.minY > 0 && row.frame.maxY < window.maxY {
                let f = row.frame
                XCTAssertTrue(f.minX >= -0.5 && f.maxX <= window.maxX + 0.5, "Settings row '\(row.label)' \(f) leaves the \(size) window")
            }
            app.swipeUp(velocity: .slow)
        }
    }

    // MARK: Onboarding

    /// The welcome screen's Skip and Continue sit fully on screen and can be tapped: after
    /// Settings › Delete all data brings it back mid-session, and at first launch. (The old name step
    /// left them under the keyboard; the four-step onboarding has no text field, so this guards the
    /// fixed bottom chrome on the smallest and largest phone.)
    func testOnboardingAfterDeleteAccountButtonsReachable() {
        launch()
        let settings = button("Settings")
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "settings button")
        settings.tap()
        wait(1.4)
        let row = id(CalA11yID.settingsRow("deleteAccount"))
        for _ in 0..<6 where !row.isHittable { app.swipeUp(velocity: .slow) }
        row.tap()
        wait(1.2)
        let hold = id(CalA11yID.deleteAccountHold)
        for _ in 0..<4 where !hold.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(hold.waitForExistence(timeout: 4), "delete hold button")
        hold.press(forDuration: 2.8)
        assertWelcomeButtonsReachable()
    }

    func testOnboardingButtonsReachable() {
        launch(sampleData: false, ["-settings.hasOnboarded", "NO"])
        assertWelcomeButtonsReachable()
    }

    private func assertWelcomeButtonsReachable(file: StaticString = #filePath, line: UInt = #line) {
        let skip = id(CalA11yID.onboardingSkip)
        let next = id(CalA11yID.onboardingContinue)
        XCTAssertTrue(skip.waitForExistence(timeout: 15), "welcome screen", file: file, line: line)
        XCTAssertTrue(next.waitForExistence(timeout: 4), "Continue", file: file, line: line)
        wait(1)
        let screen = app.windows.firstMatch.frame
        for (e, what) in [(skip, "Skip"), (next, "Continue")] {
            XCTAssertTrue(screen.contains(e.frame), "\(what) \(e.frame) runs off the screen \(screen) on \(size)", file: file, line: line)
            XCTAssertTrue(e.isHittable, "\(what) not hittable on \(size)", file: file, line: line)
        }
    }
}
