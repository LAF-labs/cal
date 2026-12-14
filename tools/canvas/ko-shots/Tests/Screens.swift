import XCTest

final class Screens: ShotBase {
    func dismissKeyboard() {
        if app.keyboards.count > 0 && app.keyboards.element.frame.minY < app.frame.maxY - 10 {
            let done = app.keyboards.buttons["Done"]
            if done.exists { done.tap() } else { app.keyboards.buttons.element(boundBy: app.keyboards.buttons.count - 1).tap() }
            settle(0.9)
        }
    }
    func segment(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ AND identifier == ''", label)).firstMatch
    }
    func drag(_ row: XCUIElement, by fraction: CGFloat) {
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: fraction < 0 ? 0.85 : 0.15, dy: 0.5))
        let end = start.withOffset(CGVector(dx: row.frame.width * fraction, dy: 0))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
    }
    func openNew() {
        tap(id(CalA11yID.add), "add", settle: 1.2)
        dismissKeyboard()
        settle(0.6)
    }

    func test1Tabs() {
        launch()
        shot("01-today")
        tap(button(contains: "개 더 보기"), "more")
        app.swipeUp(velocity: .slow); settle(0.5); app.swipeUp(velocity: .slow); settle(1.2)
        shot("02-today-tasks-open")
        tap(tab("calendar"), "calendar tab", settle: 1.2)
        shot("03-calendar")
        tap(button(begins: "2026년 12월"), "month header", settle: 1.2)
        shot("04-calendar-months")
        let nov = app.buttons.matching(NSPredicate(format: "label == '11월' OR label BEGINSWITH '2026년 11월' OR label BEGINSWITH '11월,'")).firstMatch
        tap(nov, "November", settle: 1.2)
        tap(button(begins: "11월 5일"), "Nov 5", settle: 1.2)
        shot("05-calendar-other-month")
        tap(tab("tasks"), "tasks tab", settle: 1.2)
        shot("06-tasks")
        tap(segment("업무"), "work filter", settle: 1.0)
        tap(button("완료로 표시: 마테오 메일 답장"), "mateo ring", settle: 1.0)
        shot("07-tasks-filter-done")
    }

    func test2Gestures() {
        launch()
        tap(tab("tasks"), "tasks tab", settle: 1.2)
        let row = require(button(begins: "세탁물 찾기"), "laundry row")
        drag(row, by: -0.4); settle(1.0)
        shot("23-swipe-actions")
        launch()
        tap(tab("tasks"), "tasks tab", settle: 1.2)
        require(button(begins: "리스본 항공권 예매"), "lisbon row").press(forDuration: 1.0)
        settle(1.2)
        shot("24-context-menu")
    }

    func test3Sheet() {
        launch()
        openNew()
        shot("08-sheet-new-event")
        tap(button("날짜"), "date chip", settle: 1.2); shot("09-sheet-date")
        tap(button("시간"), "time chip", settle: 1.2); shot("10-sheet-time")
        tap(button("카테고리"), "category chip", settle: 1.2); shot("11-sheet-category-icon")
        tap(button("아이콘"), "icon row", settle: 1.5); shot("11b-icon-sheet")
        launch()
        openNew()
        tap(button("알림"), "alert chip", settle: 1.2); shot("12-sheet-alert")
        tap(button("반복"), "repeat chip", settle: 1.2)
        tap(button("매주"), "weekly", settle: 0.8)
        tap(button("횟수 지정"), "count", settle: 1.2)
        shot("12b-sheet-repeat")
        launch()
        openNew()
        tap(segment("할 일"), "task segment", settle: 1.0)
        dismissKeyboard()
        tap(button("날짜"), "date chip", settle: 1.0)
        tap(button("날짜 없음"), "no date", settle: 1.2)
        dismissKeyboard()
        shot("13-sheet-new-task-nodate")
    }

    func test4Edit() {
        launch()
        tap(button(begins: "집중 작업, 오전 10:00"), "focus event", settle: 1.4)
        dismissKeyboard()
        shot("14-edit-event")
        tap(button("알림"), "alert chip", settle: 1.0)
        tap(button(begins: "30분"), "30 min", settle: 0.8)
        tap(button("닫기"), "close", settle: 1.4)
        shot("15-edit-discard")
        launch()
        app.swipeUp(velocity: .slow); settle(1.2)
        tap(button("리스본 항공권 예매"), "lisbon", settle: 1.4)
        dismissKeyboard()
        shot("16-edit-task")
        tap(button("할 일 삭제"), "delete task", settle: 1.0)
        let confirm = app.buttons.matching(NSPredicate(format: "label == '삭제' OR label == '할 일 삭제'")).firstMatch
        if confirm.waitForExistence(timeout: 1.0) && app.sheets.count + app.alerts.count > 0 { confirm.tap(); settle(1.0) }
        settle(0.4)
        shot("17-toast-deleted")
    }

    func test5Settings() {
        launch()
        tap(button("설정"), "settings", settle: 1.4)
        shot("18-settings")
        app.swipeUp(velocity: .slow); app.swipeUp(velocity: .slow); app.swipeUp(velocity: .slow); settle(1.2)
        shot("19-settings-bottom")
        app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); app.swipeDown(velocity: .fast); settle(1.0)
        tap(id(CalA11yID.settingsRow("categories")), "categories", settle: 1.4)
        shot("20-categories-manager")
        tap(id(CalA11yID.settingsBack), "back", settle: 1.2)
        let row = id(CalA11yID.settingsRow("deleteAccount"))
        var n = 0
        while !(row.exists && row.isHittable) && n < 5 { app.swipeUp(velocity: .slow); n += 1 }
        tap(row, "delete account", settle: 1.2)
        let hold = id(CalA11yID.deleteAccountHold)
        n = 0
        while !(hold.exists && hold.isHittable) && n < 4 { app.swipeUp(velocity: .slow); n += 1 }
        require(hold, "hold").press(forDuration: 2.8)
        require(id(CalA11yID.onboardingSkip), "onboarding", timeout: 8)
        settle(6.0)
        // Wait for the operator to type the name with the hardware keyboard (flag file).
        let flag = dir.appendingPathComponent("typed.flag")
        try? FileManager.default.removeItem(at: flag)
        let field = app.textFields.firstMatch
        field.tap(); settle(0.5); field.typeText("Noor"); settle(1.0)
        let ready = dir.appendingPathComponent("onboarding.ready")
        FileManager.default.createFile(atPath: ready.path, contents: Data())
        var waited = 0.0
        while !FileManager.default.fileExists(atPath: flag.path) && waited < 300 { settle(1.0); waited += 1 }
        try? FileManager.default.removeItem(at: ready)
        settle(1.0)
        shot("21-onboarding-1")
        tap(id(CalA11yID.onboardingContinue), "continue", settle: 1.5)
        shot("22-onboarding-2")
    }
}
