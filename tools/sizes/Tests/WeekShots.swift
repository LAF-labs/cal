import XCTest

/// The Today week strip, step by step: pick tomorrow, tap it again, swipe to next week, pick a day
/// there, swipe back past this week, re-select the Today tab. Writes `w<N>-<step>.png` into SIZE_DIR.
/// Drives the INSTALLED Debug app (KO, sample data, clock pinned to Tue 8 Dec 2026 15:20).
/// Run by `tools/sizes/week.sh`, which also records the simulator screen while this runs.
@MainActor
final class WeekShots: XCTestCase {
    var app: XCUIApplication!
    let env = ProcessInfo.processInfo.environment
    var dir: URL { URL(fileURLWithPath: env["SIZE_DIR"] ?? "/tmp/week-shots", isDirectory: true) }

    override func setUp() async throws { continueAfterFailure = true }

    func settle(_ s: TimeInterval = 0.9) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }
    func shot(_ name: String) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
        try? app.debugDescription.write(to: dir.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
    }
    /// A week-strip day: "12월 9일" in its VoiceOver label ("12월 9일 수요일, 일정 2개").
    func day(_ d: Int, month: Int = 12) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "\(month)월 \(d)일 ")).allElementsBoundByIndex
            .first { $0.isHittable } ?? app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "\(month)월 \(d)일 ")).firstMatch
    }
    /// A slow finger drag across the strip (a real swipe, visible in the recording).
    func drag(on e: XCUIElement, by dx: CGFloat) {
        let y = e.frame.midY
        let w = app.windows.firstMatch.frame.width
        let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: dx < 0 ? w * 0.8 : w * 0.2, dy: y))
        let to = from.withOffset(CGVector(dx: dx, dy: 0))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.02)
    }

    func testWeekStrip() {
        let app = XCUIApplication(bundleIdentifier: "com.laflabs.cal")
        app.launchArguments = ["-useSampleData", "-uiAppearance", env["SIZE_APPEARANCE"] ?? "dark",
                               "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-screenshotNow", "2026-12-08T15:20"]
            + (env["SIZE_ARGS"].map { $0.split(separator: " ").map(String.init) } ?? [])
        app.terminate()
        app.launch()
        self.app = app
        let todayTab = app.buttons[CalA11yID.tab("today")].firstMatch
        _ = todayTab.waitForExistence(timeout: 20)
        settle(1.5)
        shot("w1-today")

        let w = app.windows.firstMatch.frame.width
        day(9).tap(); settle()
        shot("w2-tap-tomorrow")
        day(9).tap(); settle(1.4)
        shot("w3-tap-again")
        // Before the change the second tap opened Calendar: come back to Today for the rest.
        if !day(9).isHittable { todayTab.tap(); settle(1.2) }

        drag(on: day(8), by: -w * 0.6); settle(1.2)
        shot("w4-swipe-next")
        guard day(16).exists else { return }   // the strip doesn't page (before 2026-12-15)
        day(16).tap(); settle()
        shot("w5-pick-next-week")
        drag(on: day(16), by: w * 0.6); settle(1.0)
        drag(on: day(8), by: w * 0.6); settle(1.2)
        shot("w6-swipe-back")
        todayTab.tap(); settle(1.2)
        shot("w7-today-tab")
    }
}
