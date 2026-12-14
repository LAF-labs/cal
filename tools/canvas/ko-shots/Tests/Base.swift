import XCTest

@MainActor
class ShotBase: XCTestCase {
    var app: XCUIApplication!
    let env = ProcessInfo.processInfo.environment
    var dir: URL { URL(fileURLWithPath: env["SHOT_DIR"] ?? "/tmp/canvas-shots", isDirectory: true) }
    var appearance: String { env["SHOT_APPEARANCE"] ?? "dark" }

    override func setUp() async throws { continueAfterFailure = false }

    func launch() {
        let app = XCUIApplication(bundleIdentifier: "com.laflabs.cal")
        let en = env["SHOT_LANG"] == "en"
        app.launchArguments = ["-useSampleData", "-uiAppearance", appearance,
                               "-AppleLanguages", en ? "(en)" : "(ko)", "-AppleLocale", en ? "en_US" : "ko_KR",
                               "-screenshotNow", env["SHOT_NOW"] ?? "2026-12-08T15:20"]
            + (env["SHOT_ARGS"].map { $0.split(separator: " ").map(String.init) } ?? [])
        app.terminate()
        app.launch()
        self.app = app
        require(tab("today"), "Today tab", timeout: 20)
        settle(1.2)
    }

    func tab(_ name: String) -> XCUIElement { app.buttons[CalA11yID.tab(name)].firstMatch }
    func id(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func button(_ label: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch }
    func button(begins: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", begins)).firstMatch }
    func button(contains: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", contains)).firstMatch }
    func any(contains: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", contains)).firstMatch }

    @discardableResult
    func require(_ e: XCUIElement, _ what: String, timeout: TimeInterval = 6) -> XCUIElement {
        if !e.waitForExistence(timeout: timeout) {
            dump("FAIL-\(what)")
            XCTFail("\(what) not found")
        }
        return e
    }
    func tap(_ e: XCUIElement, _ what: String, settle s: TimeInterval = 0.9) {
        require(e, what).tap(); settle(s)
    }
    func settle(_ s: TimeInterval = 0.9) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    func dump(_ name: String) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? app.debugDescription.write(to: dir.appendingPathComponent("\(name).txt"), atomically: true, encoding: .utf8)
    }
    func shot(_ name: String) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? png.write(to: dir.appendingPathComponent("\(name).png"))
        if env["SHOT_DUMP"] != nil { dump(name) }
    }
    func coord(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }
}
