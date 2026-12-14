import XCTest

/// Captures for the canvas page "변경안 (승인 대기)": the same states as Screens, from the working tree.
/// Run: TEST_RUNNER_SHOT_DIR=<out> [TEST_RUNNER_SHOT_LANG=en] [TEST_RUNNER_SHOT_ARGS="..."] … -only-testing:Shots/Proposal/<test>
final class Proposal: ShotBase {
    func dismissKeyboard() {
        if app.keyboards.count > 0 && app.keyboards.element.frame.minY < app.frame.maxY - 10 {
            let done = app.keyboards.buttons["Done"]
            if done.exists { done.tap() } else { app.keyboards.buttons.element(boundBy: app.keyboards.buttons.count - 1).tap() }
            settle(0.9)
        }
    }
    var tag: String { env["SHOT_TAG"] ?? "" }

    /// Today only (any language / weather args).
    func testToday() {
        launch()
        settle(1.0)
        shot("P-today\(tag)")
    }

    func testTabs() {
        launch()
        shot("P-01-today")
        tap(tab("calendar"), "calendar tab", settle: 1.2)
        shot("P-03-calendar")
        tap(tab("tasks"), "tasks tab", settle: 1.2)
        shot("P-06-tasks")
    }

    func testEditor() {
        launch()
        tap(id(CalA11yID.add), "add", settle: 1.2)
        dismissKeyboard(); settle(0.6)
        shot("P-08-sheet-new-event")
        launch()
        tap(button(begins: "집중 작업"), "focus event", settle: 1.4)
        dismissKeyboard()
        shot("P-14-edit-event")
    }

    func testToastThenSheet() {
        launch()
        app.swipeUp(velocity: .slow); settle(1.2)
        tap(button(begins: "리스본 항공권 예매"), "lisbon", settle: 1.4)
        dismissKeyboard()
        tap(button("할 일 삭제"), "delete task", settle: 1.0)
        let confirm = app.buttons.matching(NSPredicate(format: "label == '삭제' OR label == '할 일 삭제'")).firstMatch
        if confirm.waitForExistence(timeout: 1.0) && app.sheets.count + app.alerts.count > 0 { confirm.tap(); settle(1.0) }
        settle(0.4)
        shot("P-17-toast-deleted")
        tap(id(CalA11yID.add), "add", settle: 1.4)
        dismissKeyboard(); settle(0.6)
        shot("P-17b-sheet-over-toast")
    }

    func testSettings() {
        launch()
        tap(button("설정"), "settings", settle: 1.4)
        app.swipeUp(velocity: .slow); app.swipeUp(velocity: .slow); app.swipeUp(velocity: .slow); settle(1.2)
        shot("P-19-settings-bottom")
        let row = id(CalA11yID.settingsRow("licences"))
        var n = 0
        while !(row.exists && row.isHittable) && n < 5 { app.swipeUp(velocity: .slow); n += 1 }
        tap(row, "licences", settle: 1.4)
        shot("P-licences")
        app.swipeUp(velocity: .slow); app.swipeUp(velocity: .slow); settle(1.2)
        shot("P-licences-bottom")
    }
    /// Week strip: first tap selects tomorrow (headline = tomorrow's weather), second tap opens Calendar;
    /// then a later day (+4, sample week = snow).
    func testWeekStrip() {
        launch()
        tap(button(begins: "12월 9일"), "Dec 9", settle: 1.4)
        shot("P-w-tomorrow")
        tap(button(begins: "12월 9일"), "Dec 9 again", settle: 1.6)
        shot("P-w-second-tap")
        launch()
        tap(button(begins: "12월 12일"), "Dec 12", settle: 1.4)
        shot("P-w-later")
    }
}
