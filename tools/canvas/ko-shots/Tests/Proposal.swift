import XCTest

/// Captures for the canvas page "변경안 (승인 대기)": the same states as Screens, from the working tree.
/// Run: TEST_RUNNER_SHOT_DIR=<out> [TEST_RUNNER_SHOT_LANG=en] [TEST_RUNNER_SHOT_ARGS="..."] … -only-testing:Shots/Proposal/<test>
final class Proposal: ShotBase {
    func dismissKeyboard() {
        // First-run keyboard tip ("Speed up your typing…").
        let tip = app.buttons["Continue"]
        if tip.waitForExistence(timeout: 0.6) { tip.tap(); settle(0.8) }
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

    /// Headline states: today, then each later day of the week strip (headline = that day's weather and
    /// events). KO labels "12월 9일…", EN "… December 9…" / "Dec 9".
    func testHeadlineDays() {
        launch()
        settle(1.0)
        shot("P-h-d8\(tag)")
        for d in 9...14 {
            let candidates = [button(begins: "12월 \(d)일"), button(contains: "December \(d)"), button(contains: "Dec \(d)")]
            guard let b = candidates.first(where: { $0.exists }) else { dump("FAIL-day\(d)"); continue }
            tap(b, "Dec \(d)", settle: 1.4)
            shot("P-h-d\(d)\(tag)")
            launch()
        }
    }

    /// Settings › Every day › Notifications (one switch, the morning summary inside).
    func testNotificationsRow() {
        launch()
        tap(button(env["SHOT_LANG"] == "en" ? "Settings" : "설정"), "settings", settle: 1.4)
        let row = id("settings.notifications")
        var n = 0
        while !(row.exists && row.frame.maxY < app.frame.maxY * 0.6) && n < 8 { app.swipeUp(velocity: .slow); n += 1 }
        settle(1.0)
        shot("P-notifications\(tag)")
    }

    // MARK: Approved 2026-12-14 (boards 12–15)

    var en: Bool { env["SHOT_LANG"] == "en" }

    /// Settings › 화면 (온도 단위 + 날씨 rows), the unit menu, Fahrenheit picked, the Weather page, then
    /// Today in °F. Location state from SHOT_ARGS (`-mockLocation notAsked|denied`).
    func testWeatherSettings() {
        launch()
        tap(button(en ? "Settings" : "설정"), "settings", settle: 1.4)
        let row = id("settings.temperature")
        var n = 0
        while !(row.exists && row.frame.maxY < app.frame.maxY * 0.5) && n < 8 { app.swipeUp(velocity: .slow); n += 1 }
        settle(1.0)
        shot("P-display\(tag)")
        tap(row, "temperature", settle: 1.2)
        shot("P-temp-menu\(tag)")
        tap(button(en ? "Fahrenheit (°F)" : "화씨 (°F)"), "fahrenheit", settle: 1.2)
        tap(id(CalA11yID.settingsRow("weather")), "weather row", settle: 1.4)
        shot("P-weather-page\(tag)")
        tap(id(CalA11yID.settingsBack), "back", settle: 1.2)
        tap(id(CalA11yID.settingsClose), "close", settle: 1.6)
        shot("P-today-f\(tag)")
    }

    /// Settings › Weather only (any location state).
    func testWeatherPage() {
        launch()
        tap(button(en ? "Settings" : "설정"), "settings", settle: 1.4)
        let row = id(CalA11yID.settingsRow("weather"))
        var n = 0
        while !(row.exists && row.isHittable && row.frame.maxY < app.frame.maxY * 0.7) && n < 8 { app.swipeUp(velocity: .slow); n += 1 }
        tap(row, "weather row", settle: 1.4)
        shot("P-weather-page\(tag)")
    }

    /// Today's "See weather here" button (run with `-mockLocation notAsked`), tapped: the fixed source
    /// grants, the forecast comes in.
    func testLocationButton() {
        launch()
        settle(1.0)
        shot("P-loc-button\(tag)")
        tap(id("today.seeWeather"), "see weather", settle: 2.4)
        shot("P-loc-after\(tag)")
    }

    /// The new-event sheet at the launch time (SHOT_NOW picks whether the draft overlaps an event).
    func testNewEventTrack() {
        launch()
        tap(id(CalA11yID.add), "add", settle: 1.4)
        dismissKeyboard(); settle(0.8)
        shot("P-track\(tag)")
    }
}
