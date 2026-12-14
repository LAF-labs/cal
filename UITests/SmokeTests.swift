import XCTest

/// Smoke suite: walks every core flow and asserts the app stays up and key elements exist.
/// Runs four times — English/Korean × light/dark — through the subclasses at the bottom.
///
/// Launch arguments used (App/CalApp.swift):
/// - `-useSampleData` → the prototype's sample data in memory (fresh, predictable state per test)
/// - `-uiAppearance light|dark` → Settings › Appearance forced at launch
/// - `-settings.hasOnboarded NO` → UserDefaults argument domain, shows onboarding on the live store
@MainActor
class SmokeSuite: XCTestCase {
    class var language: String { "en" }
    class var appearance: String { "dark" }

    var app: XCUIApplication!
    var ko: Bool { Self.language == "ko" }
    func L(_ en: String, _ ko: String) -> String { self.ko ? ko : en }

    override func setUp() async throws {
        if type(of: self) == SmokeSuite.self { throw XCTSkip("Abstract base; runs via the language × appearance subclasses") }
        continueAfterFailure = false
        // A fresh simulator asks for notifications on the first save (default alert): allow it.
        addUIInterruptionMonitor(withDescription: "System alert") { alert in
            for title in ["Allow", "허용"] where alert.buttons[title].exists {
                alert.buttons[title].tap()
                return true
            }
            return false
        }
    }

    /// Answers the notification prompt if it is up (it covers the toast that follows a first save).
    func answerSystemAlert() {
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        guard alert.waitForExistence(timeout: 1.5) else { return }
        for title in ["Allow", "허용"] where alert.buttons[title].exists {
            alert.buttons[title].tap()
            return
        }
    }

    override func tearDown() async throws {
        if let app {
            XCTAssertEqual(app.state, .runningForeground, "Cal is no longer running (crash?)")
            app.terminate()
        }
    }

    func launch(sampleData: Bool = true, extra: [String] = []) {
        let app = XCUIApplication()
        let locale = ko ? "ko_KR" : "en_US"
        app.launchArguments = (sampleData ? ["-useSampleData"] : [])
            + ["-uiAppearance", Self.appearance, "-AppleLanguages", "(\(Self.language))", "-AppleLocale", locale] + extra
        app.launch()
        self.app = app
        XCTAssertTrue(tab("today").waitForExistence(timeout: 10) || !sampleData, "Today tab missing after launch")
    }

    // MARK: Queries

    /// Identifier queries (CalA11yID, shared with the app) keep working through a redesign; label
    /// queries remain only where a control has no identifier yet (Today, Calendar, editor).
    func id(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier].firstMatch }
    func tab(_ name: String) -> XCUIElement { app.buttons[CalA11yID.tab(name)].firstMatch }
    func button(_ label: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch }
    /// A row/button whose label starts with `text` (not the "Mark done: …" ring next to it).
    func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    /// Puts the caret at the end of a text field's text, then types.
    func append(_ text: String, to field: XCUIElement) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        field.typeText(text)
    }

    /// Drags a row sideways by a fraction of its width (reveals swipe actions without a full swipe).
    func drag(_ row: XCUIElement, by fraction: CGFloat) {
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: fraction < 0 ? 0.85 : 0.15, dy: 0.5))
        let end = start.withOffset(CGVector(dx: row.frame.width * fraction, dy: 0))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
    }
    func anyElement(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Exists and can be tapped: not just present in the tree under an overlay or a sheet.
    func requireHittable(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 5,
                         file: StaticString = #filePath, line: UInt = #line) {
        require(element, what, timeout: timeout, file: file, line: line)
        let hittable = expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: element)
        XCTAssertEqual(XCTWaiter.wait(for: [hittable], timeout: timeout), .completed,
                       "\(what) not hittable [\(Self.language)/\(Self.appearance)]", file: file, line: line)
    }

    func waitGone(_ element: XCUIElement, timeout: TimeInterval = 5, _ message: String) {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: timeout), .completed, message)
    }

    func require(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 5,
                 file: StaticString = #filePath, line: UInt = #line) {
        if !element.waitForExistence(timeout: timeout) {
            print("UITREE-BEGIN \(what)\n\(app.debugDescription)\nUITREE-END")
            XCTFail("\(what) not found [\(Self.language)/\(Self.appearance)]\n\(app.debugDescription)", file: file, line: line)
        }
    }

    /// Scrolls the main page until the element is hittable (or gives up).
    func scrollTo(_ element: XCUIElement, maxSwipes: Int = 4) {
        var n = 0
        while !(element.exists && element.isHittable) && n < maxSwipes {
            app.swipeUp(velocity: .slow); n += 1
        }
    }

    /// Taps `element` once it is hittable and waits for `opens` to appear. Taps once more if the first
    /// tap was swallowed: on a fresh simulator, a tap made while the notification prompt or the sheet
    /// dismissal is still settling can be lost.
    func tap(_ element: XCUIElement, opening opens: XCUIElement, timeout: TimeInterval = 4) {
        for _ in 0..<2 {
            let hittable = expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: element)
            _ = XCTWaiter.wait(for: [hittable], timeout: timeout)
            guard element.exists else { return }
            element.tap()
            if opens.waitForExistence(timeout: timeout) { return }
        }
    }

    func openEditorFromPlus() -> XCUIElement {
        id(CalA11yID.add).tap()
        let title = app.textFields[L("Title", "제목")]
        require(title, "Editor title field")
        return title
    }

    func toastUndo() -> XCUIElement { app.buttons[CalA11yID.toastAction].firstMatch }

    // MARK: Flows

    /// Skip (steps 1–3) goes straight to Today; nothing is asked.
    func testOnboardingSkip() {
        launch(sampleData: false, extra: ["-settings.hasOnboarded", "NO"])
        let skip = id(CalA11yID.onboardingSkip)
        require(skip, "Onboarding › Skip", timeout: 10)
        skip.tap()
        // Onboarding is an overlay: Today exists underneath it all along, so check it's gone (RL-6).
        waitGone(skip, timeout: 8, "Onboarding still up after Skip")
        requireHittable(tab("today"), "Today tab after onboarding")
        requireHittable(button(L("Settings", "설정")), "Settings button on Today")
    }

    /// The four steps with Continue, Not now (no calendar prompt) and swipes back and forth; Skip is
    /// gone on the last step; Start planning ends it.
    func testOnboardingWalkthrough() {
        // Step 3 asks for calendar access only while iOS hasn't been asked; an earlier test (or run)
        // may have granted it, which shows the connected state instead of Connect / Not now.
        XCUIApplication().resetAuthorizationStatus(for: .calendar)
        launch(sampleData: false, extra: ["-settings.hasOnboarded", "NO"])
        let next = id(CalA11yID.onboardingContinue)
        require(next, "Onboarding › Continue (step 1)", timeout: 10)
        next.tap()
        require(button(L("Today", "오늘")), "Step 2 › the three views' tabs")
        next.tap()
        let notNow = id(CalA11yID.onboardingNotNow)
        require(notNow, "Step 3 › Not now")
        require(id(CalA11yID.onboardingConnect), "Step 3 › Connect calendars")
        notNow.tap()
        let start = id(CalA11yID.onboardingStart)
        require(start, "Step 4 › Start planning")
        require(id(CalA11yID.onboardingNotifications), "Step 4 › Notifications switch")
        waitGone(id(CalA11yID.onboardingSkip), timeout: 3, "Skip still shows on the last step")
        app.swipeRight()
        require(notNow, "Swipe right › back to step 3")
        app.swipeLeft()
        require(start, "Swipe left › step 4 again")
        start.tap()
        waitGone(start, timeout: 8, "Onboarding still up after Start planning")
        requireHittable(tab("today"), "Today tab after onboarding")
    }

    func testEventCreateEditDeleteUndo() {
        launch()
        let name = "Smoke event \(Int.random(in: 100...999))"
        let title = openEditorFromPlus()
        require(button(L("Event", "일정")), "Kind switch › Event")
        title.typeText(name)
        button(L("Add event", "일정 추가")).tap()
        answerSystemAlert()
        require(toastUndo(), "Toast after adding an event")
        waitGone(title, "Editor still open after Add event")

        // Find it on Today and open it.
        let row = button(containing: name)
        scrollTo(row)
        require(row, "New event on Today")
        let editTitle = app.textFields[L("Title", "제목")]
        tap(row, opening: editTitle)
        require(editTitle, "Editor for the new event")
        append(" edited", to: editTitle)
        button(L("Save", "저장")).tap()
        waitGone(editTitle, "Editor still open after Save")
        let edited = button(containing: name + " edited")
        scrollTo(edited)
        require(edited, "Edited event title on Today")

        // Delete, then Undo brings it back.
        let delete = button(L("Delete event", "일정 삭제"))
        tap(edited, opening: delete)
        require(delete, "Delete event button")
        delete.tap()
        waitGone(edited, "Event still on Today after Delete")
        let undo = toastUndo()
        require(undo, "Undo toast after delete")
        undo.tap()
        scrollTo(edited)
        require(edited, "Event back after Undo")
    }

    func testTaskCreateEditDeleteUndo() {
        launch()
        tab("tasks").tap()
        let name = "Smoke task \(Int.random(in: 100...999))"
        let title = openEditorFromPlus()
        require(button(L("Task", "할 일")), "Kind switch › Task")
        title.typeText(name)
        button(L("Add task", "할 일 추가")).tap()
        answerSystemAlert()
        require(toastUndo(), "Toast after adding a task")
        waitGone(title, "Editor still open after Add task")

        let row = button(containing: name)
        scrollTo(row)
        require(row, "New task row")
        let editTitle = app.textFields[L("Title", "제목")]
        tap(row, opening: editTitle)
        require(editTitle, "Editor for the new task")
        append(" edited", to: editTitle)
        button(L("Save", "저장")).tap()
        waitGone(editTitle, "Editor still open after Save")
        let edited = button(containing: name + " edited")
        scrollTo(edited)
        require(edited, "Edited task row")

        let delete = button(L("Delete task", "할 일 삭제"))
        tap(edited, opening: delete)
        require(delete, "Delete task button")
        delete.tap()
        waitGone(edited, "Task still listed after Delete")
        let undo = toastUndo()
        require(undo, "Undo toast after deleting a task")
        undo.tap()
        scrollTo(edited)
        require(edited, "Task back after Undo")
    }

    /// Edits one occurrence of a repeating sample event ("Team sync", weekdays) and picks the scope.
    func testRecurringEditThisEventOnly() {
        launch()
        let series = ko ? "팀 싱크" : "Team sync"
        var row = button(containing: series)
        if !row.waitForExistence(timeout: 2) {
            // Weekend: find a weekday in the Calendar.
            tab("calendar").tap()
            let days = app.buttons.matching(NSPredicate(format: "value CONTAINS %@", ko ? "일정" : "event"))
            for i in 0..<min(days.count, 10) {
                days.element(boundBy: i).tap()
                row = button(containing: series)
                if row.waitForExistence(timeout: 1) { break }
            }
        }
        scrollTo(row)
        require(row, "A \(series) occurrence")
        row.tap()
        let title = app.textFields[L("Title", "제목")]
        require(title, "Editor for the repeating event")
        append(" moved", to: title)
        button(L("Save", "저장")).tap()
        let thisOnly = button(L("This event only", "이 일정만"))
        require(thisOnly, "Repeat scope prompt")
        require(button(L("All events", "모든 반복 일정")), "Repeat scope › All events")
        thisOnly.tap()
        waitGone(title, "Editor still open after choosing the scope")
        let edited = button(containing: series + " moved")
        scrollTo(edited)
        require(edited, "Edited occurrence")

        // "This event only": another day still has the unedited title (RL-10; All events would
        // have renamed every occurrence).
        tab("calendar").tap()
        let unedited = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", series + ",")).firstMatch
        let days = app.buttons.matching(NSPredicate(format: "value CONTAINS %@", ko ? "일정" : "event"))
        require(days.firstMatch, "Calendar days with events")
        var found = false
        for i in 0..<min(days.count, 14) {
            days.element(boundBy: i).tap()
            if unedited.waitForExistence(timeout: 1) { found = true; break }
        }
        XCTAssertTrue(found, "No other \(series) occurrence kept its title: the edit hit the whole series [\(Self.language)/\(Self.appearance)]")
    }

    func testIconSheet() {
        launch()
        let title = openEditorFromPlus()
        title.typeText(ko ? "치과" : "Dentist")
        let cap = button(L("Category and icon", "카테고리와 아이콘"))
        require(cap, "Category and icon button")
        cap.tap()
        let icon = button(L("Icon", "아이콘"))
        require(icon, "Icon row in the category panel")
        icon.tap()
        let search = app.textFields.matching(NSPredicate(format: "placeholderValue == %@ OR label == %@",
                                                         L("Search icons", "아이콘 검색"), L("Search icons", "아이콘 검색"))).firstMatch
        require(search, "Icon sheet search field")
        // Choose Auto: the sheet closes and the editor is back.
        let auto = button(containing: L("Auto", "자동"))
        require(auto, "Auto icon choice")
        auto.tap()
        waitGone(search, "Icon sheet still open after choosing")
        require(app.textFields[L("Title", "제목")], "Editor after the icon sheet")
        let editorTitle = app.textFields[L("Title", "제목")]
        button(L("Close", "닫기")).tap()
        // A new item with a title asks before discarding (RL-6: required, not optional).
        let discard = button(L("Discard changes", "변경 사항 버리기"))
        require(discard, "Discard prompt for a titled new item")
        discard.tap()
        // The dock stays in the tree under the sheet, so check the sheet itself is gone.
        waitGone(editorTitle, "Editor still open after Discard")
        requireHittable(tab("today"), "Today after closing the editor")
    }

    func testEverySettingsPage() {
        launch()
        button(L("Settings", "설정")).tap()
        let back = id(CalA11yID.settingsClose)
        require(back, "Settings close button")
        for route in ["categories", "calendars", "licences", "deleteAccount"] {
            let row = id(CalA11yID.settingsRow(route))
            scrollTo(row)
            require(row, "Settings row \(route)")
            row.tap()
            // The pushed page's own back button (not the main page's close button).
            let pageBack = id(CalA11yID.settingsBack)
            require(pageBack, "Back on \(route)")
            pageBack.tap()
            require(id(CalA11yID.settingsAppearance), "Settings main page after \(route)", timeout: 3)
            app.swipeDown(velocity: .fast)
        }
        let appearance = id(CalA11yID.settingsAppearance)
        appearance.tap()
        let dark = app.buttons[L("Dark", "다크")]
        require(dark, "Appearance › Dark")
        dark.tap()
        back.tap()
        require(tab("today"), "Today after leaving Settings")
    }

    func testMonthPicker() {
        launch()
        tab("calendar").tap()
        let title = app.buttons.matching(NSPredicate(format: "value == %@", L("Collapsed", "접힘"))).firstMatch
        require(title, "Month title (picker closed)")
        title.tap()
        require(app.buttons.matching(NSPredicate(format: "value == %@", L("Expanded", "펼쳐짐"))).firstMatch, "Month picker open")
        let next = button(L("Next year", "다음 해"))
        require(next, "Next year")
        next.tap()
        let year = Calendar.current.component(.year, from: Date()) + 1
        let march = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                      "\(year)", ko ? "3월" : "March")).firstMatch
        require(march, "March \(year) in the picker")
        march.tap()
        require(app.buttons.matching(NSPredicate(format: "value == %@", L("Collapsed", "접힘"))).firstMatch, "Picker closed after choosing")
        // The Today pill is enabled away from today and disabled once today is selected again.
        let today = button(L("Today", "오늘"))
        require(today, "Today pill")
        XCTAssertTrue(today.isEnabled, "Today pill disabled in March \(year) [\(Self.language)/\(Self.appearance)]")
        today.tap()
        let back = expectation(for: NSPredicate(format: "enabled == false"), evaluatedWith: today)
        XCTAssertEqual(XCTWaiter.wait(for: [back], timeout: 5), .completed, "Today pill didn't bring today back")
    }

    func testTaskSwipesAndContextMenu() {
        launch()
        tab("tasks").tap()
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", L("Mark done: ", "완료로 표시: ")))
        require(rows.firstMatch, "An open task")
        let name = String(rows.element(boundBy: 1).label.dropFirst(L("Mark done: ", "완료로 표시: ").count))
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND NOT (label BEGINSWITH %@)", name,
                                                   L("Mark done", "완료로 표시"))).firstMatch
        require(row, "Row for \(name)")

        // Drag left → Tomorrow → toast → Undo.
        drag(row, by: -0.4)
        // The revealed action buttons are labelled buttons.
        let tomorrow = id(CalA11yID.taskSwipeTomorrow)
        require(tomorrow, "Swipe action › Tomorrow")
        let before = row.label
        tomorrow.tap()
        let undo = toastUndo()
        require(undo, "Undo after moving to tomorrow")
        undo.tap()
        require(app.buttons.matching(NSPredicate(format: "label == %@", before)).firstMatch,
                "\(name) back as it was after Undo")

        // Full swipe right → done → toast.
        let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", L("Mark done: ", "완료로 표시: "))).element(boundBy: 0)
        let otherName = String(other.label.dropFirst(L("Mark done: ", "완료로 표시: ").count))
        let otherRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND NOT (label BEGINSWITH %@)", otherName,
                                                        L("Mark done", "완료로 표시"))).firstMatch
        otherRow.swipeRight(velocity: .fast)
        require(toastUndo(), "Undo after swipe-to-done")
        toastUndo().tap()
        require(button(L("Mark done: ", "완료로 표시: ") + otherName), "\(otherName) open again after Undo")

        // Context menu.
        row.press(forDuration: 1.0)
        let edit = button(L("Edit", "편집"))
        require(edit, "Context menu › Edit")
        require(button(L("Delete", "삭제")), "Context menu › Delete")
        edit.tap()
        require(app.textFields[L("Title", "제목")], "Editor from the context menu")
        button(L("Close", "닫기")).tap()
    }

    // MARK: QA regressions (docs/qa-report.md)

    /// R-3: the Delete all data confirmation is visible over the welcome screen.
    func testDeleteAccountMessageShowsOverOnboarding() {
        launch()
        button(L("Settings", "설정")).tap()
        let row = id(CalA11yID.settingsRow("deleteAccount"))
        scrollTo(row)
        require(row, "Settings › Delete all data")
        row.tap()
        let hold = id(CalA11yID.deleteAccountHold)
        scrollTo(hold)
        require(hold, "Hold to delete button")
        hold.press(forDuration: 2.8)
        require(id(CalA11yID.onboardingSkip), "Onboarding after Delete all data", timeout: 8)
        require(anyElement(containing: L("All your data is deleted.", "모든 데이터가 삭제됐어요.")),
                "Delete all data confirmation over onboarding", timeout: 4)
    }

    /// R-4: the screenshot/sample seed shows nothing a user can't make (no "Do not disturb" chip).
    func testSampleSeedHasNoDoNotDisturb() {
        launch()
        let dnd = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", L("Do not disturb", "방해 금지")))
        XCTAssertEqual(dnd.count, 0, "Sample data still shows Do not disturb")
    }

    /// D-13: "Pick a date…" moves a Someday task to today (today is preselected, so it's confirmed with ✓).
    func testSomedayTaskPickTodayMovesIt() {
        launch()
        tab("tasks").tap()
        let title = L("Fix the balcony light", "베란다 전등 고치기")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        scrollTo(row, maxSwipes: 6)
        require(row, "Someday task row")
        row.press(forDuration: 1.0)
        let pick = button(L("Pick a date…", "날짜 선택…"))
        require(pick, "Context menu › Pick a date…")
        pick.tap()
        let confirm = id(CalA11yID.pickDateConfirm)
        require(confirm, "Pick a date › ✓ for a Someday task")
        confirm.tap()
        waitGone(confirm, "Pick a date sheet still open")
        require(toastUndo(), "Undo after moving the Someday task")
    }
}

final class SmokeEnglishDark: SmokeSuite {}
final class SmokeEnglishLight: SmokeSuite { override class var appearance: String { "light" } }
final class SmokeKoreanDark: SmokeSuite { override class var language: String { "ko" } }
final class SmokeKoreanLight: SmokeSuite {
    override class var language: String { "ko" }
    override class var appearance: String { "light" }
}
