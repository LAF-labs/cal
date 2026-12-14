import XCTest

/// "다국어 점검" canvas page (2026-12-14): Today, Calendar, Tasks, the editor and Settings in each of
/// the 10 languages. Language-independent: only accessibility ids and positions, no labels.
/// `SHOT_L10N=ja:ja_JP,de:de_DE,…` (language:locale pairs), files `<lang>-<n>-<screen>.png`.
final class L10nShots: ShotBase {
    func launch(language: String, locale: String) {
        let app = XCUIApplication(bundleIdentifier: "com.laflabs.cal")
        app.launchArguments = ["-useSampleData", "-uiAppearance", appearance,
                               "-AppleLanguages", "(\(language))", "-AppleLocale", locale,
                               "-screenshotNow", env["SHOT_NOW"] ?? "2026-12-08T15:20"]
        app.terminate()
        app.launch()
        self.app = app
        require(tab("today"), "Today tab", timeout: 20)
        settle(1.4)
    }

    func testAllLanguages() {
        let pairs = (env["SHOT_L10N"] ?? "en:en_US").split(separator: ",").map { $0.split(separator: ":").map(String.init) }
        for pair in pairs {
            let (language, locale) = (pair[0], pair[1])
            launch(language: language, locale: locale)
            shot("\(language)-1-today")
            tap(tab("calendar"), "calendar tab", settle: 1.4)
            shot("\(language)-2-calendar")
            tap(tab("tasks"), "tasks tab", settle: 1.4)
            shot("\(language)-3-tasks")
            tap(tab("today"), "today tab", settle: 1.2)
            tap(id(CalA11yID.add), "add", settle: 1.6)
            shot("\(language)-4-editor")
            launch(language: language, locale: locale)
            // The Today header's gear carries no identifier: the top-right button, on any screen size.
            let width = app.frame.width
            let gear = app.buttons.allElementsBoundByIndex.first { $0.frame.minX > width - 90 && $0.frame.minY < 160 && $0.frame.width < 60 }
            XCTAssertNotNil(gear, "settings gear")
            gear?.tap(); settle(1.6)
            shot("\(language)-5-settings")
        }
    }
}
