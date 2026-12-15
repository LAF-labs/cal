import XCTest

/// App Store App Preview (docs/appstore/app-preview-plan.md). Driven by tools/appstore-shots/preview.sh, which
/// records each beat as its own clip when this test asks for it (`clip`); skipped otherwise.
///
/// Environment (xcodebuild forwards `TEST_RUNNER_<NAME>` as `<NAME>`):
/// - `SHOT_DIR`  the clip folder preview.sh watches for `req-<clip>.start|stop` (required, else the test skips)
/// - `SHOT_APPLE_LANG`, `SHOT_APPLE_LOCALE`, `SHOT_LABELS`, `SHOT_NOW`  as in AppStoreShots
/// - `PREVIEW_TITLE`  the event title typed in the editor, in the run's language (one the icon guesser knows)
///
/// Beats: onboarding → Today (scroll) → new event (type, icon picks itself, time) → Calendar (tap a day) →
/// Tasks (swipe one to tomorrow, check one off) → Today in light. The app is relaunched between beats, outside
/// the clips, so relaunches never show.
@MainActor
final class AppPreviewFlow: XCTestCase {
    private var app: XCUIApplication!
    private let env = ProcessInfo.processInfo.environment
    private lazy var labels: [String: String] = {
        guard let json = env["SHOT_LABELS"]?.data(using: .utf8),
              let map = try? JSONDecoder().decode([String: String].self, from: json) else { return [:] }
        return map
    }()

    override func setUp() async throws {
        guard env["SHOT_DIR"] != nil else { throw XCTSkip("Run through tools/appstore-shots/preview.sh") }
        continueAfterFailure = false
    }

    func testRecordPreview() throws {
        // 1. The welcome screen's animation.
        launch(extra: ["-showOnboarding"])
        let skip = id(CalA11yID.onboardingSkip)
        require(skip, "Onboarding Skip")
        pause(0.4)
        try clip("1-onboarding") { pause(2.4) }

        // 2. Skip → Today fades in; a gentle scroll down to the to-dos.
        try clip("2-today") {
            pause(0.2)
            skip.tap()
            pause(0.8)
            app.swipeUp(velocity: 260)
            pause(1.0)
        }

        // 3. New event: type the title, the icon picks itself, open the time.
        try clip("3-editor") {
            pause(0.2)
            id(CalA11yID.add).tap()
            let title = app.textFields.firstMatch
            require(title, "Editor title field")
            pause(0.1)
            // Word by word: one typeText per character is slow under XCUITest and reads as hesitant typing.
            let words = (env["PREVIEW_TITLE"] ?? "Dinner with Mina").split(separator: " ", omittingEmptySubsequences: false)
            for (i, word) in words.enumerated() {
                title.typeText(String(word) + (i < words.count - 1 ? " " : ""))
                pause(0.15)
            }
            pause(0.8)
            // Opening the time panel ends editing (the keyboard goes) and shows the wheel in one tap.
            let time = app.buttons.matching(NSPredicate(format: "label == %@", labels["Time"] ?? "Time")).firstMatch
            if time.exists { time.tap() }
            pause(1.3)
        }
        app.terminate()

        // 4. Calendar: the month with its beads, tap a day, its agenda slides in; another day.
        launch()
        tab("calendar").tap()
        pause(1.0)
        try clip("4-calendar") {
            pause(0.6)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.303)).tap()
            pause(1.5)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.36, dy: 0.364)).tap()
            pause(1.5)
        }

        // 5. Tasks: swipe one to tomorrow, check one off.
        tab("tasks").tap()
        pause(1.0)
        let rings = app.descendants(matching: .any).matching(identifier: CalA11yID.taskRing)
        require(rings.firstMatch, "A task ring")
        try clip("5-tasks") {
            pause(0.4)
            if rings.count > 1 {
                let ring = rings.element(boundBy: 1)
                let ringY = ring.frame.midY
                let y = ringY / app.frame.height
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: y))
                start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.42, dy: y)),
                            withVelocity: .slow, thenHoldForDuration: 0.25)
                // The revealed "Tomorrow" on this row (other rows keep theirs in the tree, hidden).
                let actions = app.descendants(matching: .any).matching(identifier: CalA11yID.taskSwipeTomorrow)
                _ = actions.firstMatch.waitForExistence(timeout: 2)
                pause(0.3)
                if let tomorrow = actions.allElementsBoundByIndex.first(where: { abs($0.frame.midY - ringY) < 30 && $0.isHittable }) {
                    tomorrow.tap()
                }
                pause(1.1)
            }
            rings.element(boundBy: 0).tap()
            pause(1.6)
        }
        app.terminate()

        // 6. Today in light.
        launch(appearance: "light")
        pause(1.0)
        try clip("6-light") { pause(2.0) }
        app.terminate()
    }

    // MARK: Helpers

    private func launch(appearance: String = "dark", extra: [String] = []) {
        let app = XCUIApplication()
        app.launchArguments = ["-useSampleData", "-uiAppearance", appearance,
                               "-AppleLanguages", "(\(env["SHOT_APPLE_LANG"] ?? "en"))",
                               "-AppleLocale", env["SHOT_APPLE_LOCALE"] ?? "en_US"]
            + (env["SHOT_NOW"].map { ["-screenshotNow", $0] } ?? []) + extra
        app.launch()
        self.app = app
        if extra.isEmpty { require(tab("today"), "Today tab after launch", timeout: 15) }
    }

    private func id(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier].firstMatch }
    private func tab(_ name: String) -> XCUIElement { app.buttons[CalA11yID.tab(name)].firstMatch }

    private func require(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 8) {
        if !element.waitForExistence(timeout: timeout) {
            XCTFail("\(what) not found\n\(app.debugDescription)")
        }
    }

    private func pause(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }

    /// Records `body` as its own clip: asks preview.sh (which watches SHOT_DIR) to start `simctl io recordVideo`,
    /// waits until it runs, plays the beat, then asks it to stop. Each beat is its own file, so no clock has to
    /// line up between the test and the recording.
    private func clip(_ name: String, _ body: () -> Void) throws {
        try handshake(name, "start")
        body()
        try handshake(name, "stop")
    }

    private func handshake(_ name: String, _ step: String) throws {
        let dir = URL(fileURLWithPath: env["SHOT_DIR"]!, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let ack = dir.appendingPathComponent("ack-\(name).\(step)")
        try Data().write(to: dir.appendingPathComponent("req-\(name).\(step)"))
        let deadline = Date().addingTimeInterval(20)
        while !FileManager.default.fileExists(atPath: ack.path) {
            guard Date() < deadline else { XCTFail("preview.sh didn't \(step) recording \(name)"); return }
            pause(0.05)
        }
    }
}
