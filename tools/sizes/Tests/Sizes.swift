import XCTest

/// Walks the 26 screen states of `docs/screens/ko/` (plus the editor with the on-screen keyboard)
/// on whatever simulator it runs on, in KO or EN, and writes `<NN>.png` + `<NN>.txt` (the element
/// tree, for tools/sizes/audit.py). Drives the INSTALLED Debug app (com.laflabs.cal, -useSampleData).
/// Env (TEST_RUNNER_ prefix from run.sh): SIZE_DIR, SIZE_LANG ko|en, SIZE_APPEARANCE dark|light,
/// SIZE_ARGS (extra launch args, space separated), SIZE_ONLY (comma list of state names to keep).
/// A missing control skips the states that need it instead of stopping the run.
@MainActor
final class Sizes: XCTestCase {
    var app: XCUIApplication!
    let env = ProcessInfo.processInfo.environment
    var dir: URL { URL(fileURLWithPath: env["SIZE_DIR"] ?? "/tmp/size-shots", isDirectory: true) }
    var ko: Bool { env["SIZE_LANG"] != "en" }
    func L(_ en: String, _ ko: String) -> String { self.ko ? ko : en }

    override func setUp() async throws { continueAfterFailure = true }

    // MARK: Plumbing

    func launch() {
        let app = XCUIApplication(bundleIdentifier: "com.laflabs.cal")
        app.launchArguments = ["-useSampleData", "-uiAppearance", env["SIZE_APPEARANCE"] ?? "dark",
                               "-AppleLanguages", ko ? "(ko)" : "(en)", "-AppleLocale", ko ? "ko_KR" : "en_US",
                               "-screenshotNow", "2026-12-08T15:20"]
            + (env["SIZE_ARGS"].map { $0.split(separator: " ").map(String.init) } ?? [])
        app.terminate()
        app.launch()
        self.app = app
        _ = tab("today").waitForExistence(timeout: 20)
        settle(1.2)
    }

    func tab(_ name: String) -> XCUIElement { app.buttons[CalA11yID.tab(name)].firstMatch }
    func id(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func button(_ label: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch }
    func button(begins: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", begins)).firstMatch }
    func button(contains: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", contains)).firstMatch }
    func segment(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ AND identifier == ''", label)).firstMatch
    }

    func note(_ s: String) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("_missing.log")
        let line = Data((s + "\n").utf8)
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(line); try? h.close() }
        else { try? line.write(to: url) }
    }

    /// Scrolls (up to `swipes`) until hittable; false (and a note) if it never shows.
    @discardableResult
    func reach(_ e: XCUIElement, _ what: String, timeout: TimeInterval = 5, swipes: Int = 0) -> Bool {
        guard e.waitForExistence(timeout: timeout) else { note("missing: \(what)"); dump("FAIL-\(what)"); return false }
        var waited = 0.0
        while !e.isHittable && waited < 3 { settle(0.5); waited += 0.5 }   // still fading in
        var n = 0
        while !e.isHittable && n < swipes { app.swipeUp(velocity: .slow); settle(0.4); n += 1 }
        if !e.isHittable {
            note("not hittable: \(what)"); dump("UNHITTABLE-\(what)")
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("UNHITTABLE-\(what).png"))
            return false
        }
        return true
    }
    @discardableResult
    func tap(_ e: XCUIElement, _ what: String, settle s: TimeInterval = 0.9, swipes: Int = 0) -> Bool {
        guard reach(e, what, swipes: swipes) else { return false }
        e.tap(); settle(s); return true
    }
    func settle(_ s: TimeInterval = 0.9) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    func dump(_ name: String) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? app.debugDescription.write(to: dir.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
    }
    func shot(_ name: String) {
        if let only = env["SIZE_ONLY"], !only.isEmpty, !only.split(separator: ",").contains(Substring(name)) { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
        dump(name)
    }

    /// A fresh simulator shows the QuickPath intro over the first keyboard: close it.
    func closeKeyboardIntro() {
        let intro = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Speed up your typing'")).firstMatch
        guard intro.exists else { return }
        // Its own Continue, below the intro text (the English welcome screen has a Continue too).
        let below = app.buttons.matching(NSPredicate(format: "label == 'Continue'")).allElementsBoundByIndex
            .first { $0.frame.minY > intro.frame.minY }
        (below ?? app.buttons["Continue"].firstMatch).tap()
        settle(0.6)
    }
    var keyboardUp: Bool { app.keyboards.count > 0 && app.keyboards.element.frame.minY < app.frame.maxY - 10 }
    /// Hides the keyboard without the return key: in the editor, opening and closing the date panel
    /// (return on an empty title leaves a newline in the field, which hides the placeholder).
    func dismissKeyboard() {
        closeKeyboardIntro()
        let date = button(L("Date", "날짜"))
        if keyboardUp && date.exists && date.isHittable {
            date.tap(); settle(0.8); date.tap(); settle(0.8)
            return
        }
        if keyboardUp {
            let done = app.keyboards.buttons.matching(NSPredicate(format: "label == 'Done' OR label == 'done' OR label == '완료' OR label == 'return' OR label == 'Return'")).firstMatch
            if done.exists { done.tap() } else { app.keyboards.buttons.element(boundBy: app.keyboards.buttons.count - 1).tap() }
            settle(0.9)
        }
    }
    func drag(_ row: XCUIElement, by fraction: CGFloat) {
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: fraction < 0 ? 0.85 : 0.15, dy: 0.5))
        let end = start.withOffset(CGVector(dx: row.frame.width * fraction, dy: 0))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
    }
    @discardableResult
    func openNew(keepKeyboard: Bool = false) -> Bool {
        guard tap(id(CalA11yID.add), "add", settle: 1.4) else { return false }
        closeKeyboardIntro()
        if !keepKeyboard { dismissKeyboard(); settle(0.6) }
        return true
    }

    // MARK: States

    func test1Tabs() {
        launch()
        shot("01-today")
        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show ' OR label CONTAINS '개 더 보기'")).firstMatch
        if tap(more, "more", swipes: 3) {
            app.swipeUp(velocity: .slow); settle(0.5); app.swipeUp(velocity: .slow); settle(1.2)
            shot("02-today-tasks-open")
        }
        guard tap(tab("calendar"), "calendar tab", settle: 1.2) else { return }
        shot("03-calendar")
        if tap(button(begins: L("December 2026", "2026년 12월")), "month header", settle: 1.2) {
            shot("04-calendar-months")
            let nov = app.buttons.matching(NSPredicate(format: "label == '11월' OR label BEGINSWITH '2026년 11월' OR label BEGINSWITH '11월,' OR label BEGINSWITH 'November' OR label == 'Nov'")).firstMatch
            if tap(nov, "November", settle: 1.2) {
                let day = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '11월 5일' OR label CONTAINS 'November 5'")).firstMatch
                if tap(day, "Nov 5", settle: 1.2) { shot("05-calendar-other-month") }
            }
        }
        guard tap(tab("tasks"), "tasks tab", settle: 1.2) else { return }
        shot("06-tasks")
        if tap(segment(L("Work", "업무")), "work filter", settle: 1.0),
           tap(button(L("Mark done: Reply to Mateo’s email", "완료로 표시: 마테오 메일 답장")), "mateo ring", settle: 1.0) {
            shot("07-tasks-filter-done")
        }
    }

    func test2Gestures() {
        launch()
        if tap(tab("tasks"), "tasks tab", settle: 1.2) {
            let row = button(begins: L("Pick up dry cleaning", "세탁물 찾기"))
            if reach(row, "laundry row", swipes: 3) { drag(row, by: -0.4); settle(1.0); shot("23-swipe-actions") }
        }
        launch()
        if tap(tab("tasks"), "tasks tab", settle: 1.2) {
            let row = button(begins: L("Book flights to Lisbon", "리스본 항공권 예매"))
            if reach(row, "lisbon row", swipes: 3) {
                row.press(forDuration: 1.0); settle(1.2); shot("24-context-menu")
                if tap(button(L("Pick a date…", "날짜 선택…")), "pick a date", settle: 1.4) { shot("26-pick-date") }
            }
        }
    }

    func test3Sheet() {
        launch()
        if openNew(keepKeyboard: true) {
            settle(0.6)
            shot("25-editor-keyboard")
            dismissKeyboard(); settle(0.6)
            shot("08-sheet-new-event")
            if tap(button(L("Date", "날짜")), "date chip", settle: 1.2) { shot("09-sheet-date") }
            if tap(button(L("Time", "시간")), "time chip", settle: 1.2) { shot("10-sheet-time") }
            if tap(button(L("Category", "카테고리")), "category chip", settle: 1.2) {
                shot("11-sheet-category-icon")
                if tap(button(L("Icon", "아이콘")), "icon row", settle: 1.5, swipes: 2) { shot("11b-icon-sheet") }
            }
        }
        launch()
        if openNew() {
            if tap(button(L("Alert", "알림")), "alert chip", settle: 1.2) { shot("12-sheet-alert") }
            if tap(button(L("Repeat", "반복")), "repeat chip", settle: 1.2),
               tap(button(L("Weekly", "매주")), "weekly", settle: 0.8),
               tap(button(L("After a number of times", "횟수 지정")), "count", settle: 1.2, swipes: 2) {
                shot("12b-sheet-repeat")
            }
        }
        launch()
        if openNew() {
            if tap(segment(L("Task", "할 일")), "task segment", settle: 1.0) {
                dismissKeyboard()
                if tap(button(L("Date", "날짜")), "date chip", settle: 1.0),
                   tap(button(L("No date", "날짜 없음")), "no date", settle: 1.2, swipes: 2) {
                    dismissKeyboard()
                    shot("13-sheet-new-task-nodate")
                }
            }
        }
    }

    func test4Edit() {
        launch()
        let focus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '집중 작업, 오전 10:00' OR label BEGINSWITH 'Deep work, 10:00' OR label BEGINSWITH '집중 작업, 10:00'")).firstMatch
        if tap(focus, "focus event", settle: 1.4, swipes: 2) {
            dismissKeyboard()
            shot("14-edit-event")
            if tap(button(L("Alert", "알림")), "alert chip", settle: 1.0),
               tap(button(begins: L("30 min", "30분")), "30 min", settle: 0.8, swipes: 2),
               tap(button(L("Close", "닫기")), "close", settle: 1.4) {
                shot("15-edit-discard")
            }
        }
        launch()
        app.swipeUp(velocity: .slow); settle(1.2)
        if tap(button(L("Book flights to Lisbon", "리스본 항공권 예매")), "lisbon", settle: 1.4, swipes: 3) {
            dismissKeyboard()
            shot("16-edit-task")
            if tap(button(L("Delete task", "할 일 삭제")), "delete task", settle: 1.0, swipes: 2) {
                let confirm = app.buttons.matching(NSPredicate(format: "label == '삭제' OR label == '할 일 삭제' OR label == 'Delete' OR label == 'Delete task'")).firstMatch
                if confirm.waitForExistence(timeout: 1.0) && app.sheets.count + app.alerts.count > 0 { confirm.tap(); settle(1.0) }
                settle(0.4)
                shot("17-toast-deleted")
            }
        }
    }

    /// Settings › Delete account straight away (no keyboard before it): the welcome screen that comes back.
    func test8DeleteOnly() {
        launch()
        guard tap(id(CalA11yID.openSettings).exists ? id(CalA11yID.openSettings) : button(L("Settings", "설정")), "settings", settle: 1.4) else { return }
        guard tap(id(CalA11yID.settingsRow("deleteAccount")), "delete account", settle: 1.2, swipes: 6) else { return }
        let hold = id(CalA11yID.deleteAccountHold)
        guard reach(hold, "hold", swipes: 4) else { return }
        hold.press(forDuration: 2.8)
        settle(3.0)
        shot("29-onboarding-after-delete")
    }

    func test5Settings() {
        launch()
        guard tap(id(CalA11yID.openSettings).exists ? id(CalA11yID.openSettings) : button(L("Settings", "설정")), "settings", settle: 1.4) else { return }
        shot("18-settings")
        for _ in 0..<4 { app.swipeUp(velocity: .slow) }
        settle(1.2)
        shot("19-settings-bottom")
        for _ in 0..<4 { app.swipeDown(velocity: .fast) }
        settle(1.0)
        if tap(id(CalA11yID.settingsRow("categories")), "categories", settle: 1.4, swipes: 3) {
            shot("20-categories-manager")
            if tap(button(L("New category", "새 카테고리")), "new category", settle: 1.6) {
                closeKeyboardIntro(); settle(0.5)
                shot("20b-category-new-keyboard")
                dismissKeyboard()
                // A second new category lands lower: its name field must still clear the keyboard.
                if tap(button(L("New category", "새 카테고리")), "new category 2", settle: 1.6, swipes: 3) {
                    shot("20c-category-second-keyboard")
                    dismissKeyboard()
                }
            }
            for _ in 0..<3 { app.swipeDown(velocity: .fast) }   // the back button scrolls with the page
            settle(0.8)
            tap(id(CalA11yID.settingsBack), "back", settle: 1.2)
        }
        guard tap(id(CalA11yID.settingsRow("deleteAccount")), "delete account", settle: 1.2, swipes: 6) else { return }
        let hold = id(CalA11yID.deleteAccountHold)
        guard reach(hold, "hold", swipes: 4) else { return }
        hold.press(forDuration: 2.8)
        guard reach(id(CalA11yID.onboardingSkip), "onboarding", timeout: 8) else { return }
        settle(4.0)
        let field = app.textFields.firstMatch
        if field.waitForExistence(timeout: 2) {
            field.tap(); settle(0.5); closeKeyboardIntro(); field.typeText("Noor"); settle(1.0)
            shot("21b-onboarding-keyboard")
            dismissKeyboard()
        }
        shot("21-onboarding-1")
        if tap(id(CalA11yID.onboardingContinue), "continue", settle: 1.5) { shot("22-onboarding-2") }
    }

    /// First launch on the live store: the welcome screen with the keyboard up (name field focused).
    /// System prompts (location for the weather) are answered "Don't Allow" first.
    func test6OnboardingLive() {
        let app = XCUIApplication(bundleIdentifier: "com.laflabs.cal")
        app.launchArguments = ["-settings.hasOnboarded", "NO", "-uiAppearance", env["SIZE_APPEARANCE"] ?? "dark",
                               "-AppleLanguages", ko ? "(ko)" : "(en)", "-AppleLocale", ko ? "ko_KR" : "en_US"]
            + (env["SIZE_ARGS"].map { $0.split(separator: " ").map(String.init) } ?? [])
        app.terminate(); app.launch(); self.app = app
        settle(3)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            let alert = springboard.alerts.firstMatch
            guard alert.waitForExistence(timeout: 2) else { break }
            let no = alert.buttons.matching(NSPredicate(format: "label IN {'허용 안 함', \"Don’t Allow\", \"Don't Allow\"}")).firstMatch
            (no.exists ? no : alert.buttons.element(boundBy: alert.buttons.count - 1)).tap(); settle(1)
        }
        closeKeyboardIntro(); settle(1)
        shot("27-onboarding-live")
        reach(id(CalA11yID.onboardingSkip), "live onboarding skip")
    }

    /// ✓ on the keyboard with an empty title: the field should still show its placeholder.
    func test7ReturnOnEmptyTitle() {
        launch()
        guard openNew(keepKeyboard: true) else { return }
        let field = app.textFields.firstMatch
        if keyboardUp {
            let ret = app.keyboards.buttons.element(boundBy: app.keyboards.buttons.count - 1)
            ret.tap(); settle(1.0)
        }
        note("title value after return: '\(field.value as? String ?? "nil")' placeholder: '\(field.placeholderValue ?? "nil")'")
        shot("28-return-empty-title")
    }
}
