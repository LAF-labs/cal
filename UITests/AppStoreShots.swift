import XCTest

/// App Store screenshots. Driven by tools/appstore-shots/capture.sh; skipped in normal test runs.
///
/// Environment (xcodebuild forwards `TEST_RUNNER_<NAME>` as `<NAME>`):
/// - `SHOT_DIR`   output folder for the PNGs (required, else the test skips)
/// - `SHOT_APPLE_LANG`, `SHOT_APPLE_LOCALE`  the app's language and region, e.g. `de` + `de_DE`
///   (tools/appstore-shots/locales.py). Region sets week start and date/time formats.
/// - `SHOT_LABELS`  JSON of the button labels tapped below, by String Catalog key, in that language
///   (`{"Time": "Uhrzeit", …}`); a missing key falls back to the English key, which is what the app shows
///   for an untranslated string. Older runs pass only `SHOT_LANG` (`en` | `ko`).
/// - `SHOT_NOW`   pinned app time, e.g. `2027-03-12T09:41` (App/ScreenshotMode.swift)
///
/// Shots: 01 Today, 02 Calendar, 03 Tasks, 04 editor with the time picker, 05 icon sheet (all dark),
/// 06 Today (light).
@MainActor
final class AppStoreShots: XCTestCase {
    private var app: XCUIApplication!
    private let env = ProcessInfo.processInfo.environment
    private var ko: Bool { env["SHOT_LANG"] == "ko" }
    private var appleLang: String { env["SHOT_APPLE_LANG"] ?? (ko ? "ko" : "en") }
    private var appleLocale: String { env["SHOT_APPLE_LOCALE"] ?? (ko ? "ko_KR" : "en_US") }
    private lazy var labels: [String: String] = {
        guard let json = env["SHOT_LABELS"]?.data(using: .utf8),
              let map = try? JSONDecoder().decode([String: String].self, from: json) else { return [:] }
        return map
    }()
    /// The visible label for a String Catalog key in the run's language.
    private func L(_ en: String, _ ko: String) -> String { labels[en] ?? (self.ko ? ko : en) }

    override func setUp() async throws {
        guard env["SHOT_DIR"] != nil else { throw XCTSkip("Run through tools/appstore-shots/capture.sh") }
        continueAfterFailure = false
    }

    func testCaptureAll() throws {
        launch(appearance: "dark")
        settle()
        try shot("01-today")

        tab("calendar").tap()
        settle()
        try shot("02-calendar")

        tab("tasks").tap()
        settle()
        try shot("03-tasks")

        // Editor on an existing event (no keyboard), time wheel open.
        tab("today").tap()
        // The sample day's events depend on the date, so take the last timeline row ("Title, 10:00 – 11:30 …").
        let events = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " – "))
        require(events.firstMatch, "An event on Today")
        events.element(boundBy: events.count - 1).tap()
        let time = button(L("Time", "시간"))
        require(time, "Time chip in the editor")
        time.tap()
        settle()
        try shot("04-editor-time")

        // Icon sheet, from the same editor.
        let cap = button(L("Category and icon", "카테고리와 아이콘"))
        if !cap.exists { button(L("Category", "카테고리")).tap() } else { cap.tap() }
        let icon = button(L("Icon", "아이콘"))
        require(icon, "Icon row in the category panel")
        icon.tap()
        settle(1.2)
        try shot("05-icons")
        app.terminate()

        launch(appearance: "light")
        settle()
        try shot("06-today-light")
        app.terminate()
    }

    // MARK: Helpers

    private func launch(appearance: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-useSampleData", "-uiAppearance", appearance,
                               "-AppleLanguages", "(\(appleLang))", "-AppleLocale", appleLocale]
            + (env["SHOT_NOW"].map { ["-screenshotNow", $0] } ?? [])
        app.launch()
        self.app = app
        require(tab("today"), "Today tab after launch", timeout: 15)
    }

    private func tab(_ name: String) -> XCUIElement { app.buttons[CalA11yID.tab(name)].firstMatch }
    private func button(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }
    private func button(beginningWith text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    private func require(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 6) {
        if !element.waitForExistence(timeout: timeout) {
            XCTFail("\(what) not found\n\(app.debugDescription)")
        }
    }

    /// Lets transitions, glass and fonts finish before a capture.
    private func settle(_ seconds: TimeInterval = 0.8) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// Home-screen icon check (tools/icon): sets the Home Screen icon style named by SHOT_ICON_STYLE through
    /// SpringBoard's Customize sheet and saves a home-screen shot. Skipped unless SHOT_ICON_STYLE is set.
    func testHomeIconStyle() throws {
        guard let style = env["SHOT_ICON_STYLE"] else { throw XCTSkip("SHOT_ICON_STYLE not set") }
        // iOS 26+ Customize sheet: 기본 / 다크 / 투명 / 틴트 (Default / Dark / Clear / Tinted).
        let names: [String: [String]] = ["light": ["기본", "Default"], "dark": ["다크", "Dark"],
                                         "tinted": ["틴트", "Tinted"], "clear": ["투명", "Clear"]]
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        sleep(1)
        func dump(_ step: String) {
            let dir = URL(fileURLWithPath: env["SHOT_DIR"]!, isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? sb.debugDescription.write(to: dir.appendingPathComponent("tree-\(step).txt"), atomically: true, encoding: .utf8)
        }
        func tapAny(_ labels: [String], _ step: String) -> Bool {
            for l in labels {
                for q in [sb.buttons[l], sb.staticTexts[l], sb.otherElements[l]] where q.waitForExistence(timeout: 2) {
                    q.tap(); sleep(1); return true
                }
            }
            dump(step); return false
        }
        sb.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).press(forDuration: 1.6)
        sleep(1)
        guard tapAny(["편집", "Edit"], "1-edit") else { XCTFail("no Edit button"); return }
        guard tapAny(["사용자화", "Customize"], "2-customize") else { XCTFail("no Customize"); return }
        guard tapAny(names[style] ?? [style], "3-style") else { XCTFail("no style \(style)"); return }
        if style == "tinted" { _ = tapAny(["배경화면 색상 사용", "Use Wallpaper Color"], "3b-tint") }   // a visible tint
        sleep(2)
        dump("4-after")
        sb.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        sleep(1)
        XCUIDevice.shared.press(.home)
        sleep(2)
        for _ in 0..<5 where !(sb.icons["Cal"].exists && sb.icons["Cal"].isHittable) {
            sb.swipeLeft(); sleep(1)
        }
        sleep(1)
        try shot("home-\(style)")
    }

    private func shot(_ name: String) throws {
        let dir = URL(fileURLWithPath: env["SHOT_DIR"]!, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: dir.appendingPathComponent("\(name).png"))
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
