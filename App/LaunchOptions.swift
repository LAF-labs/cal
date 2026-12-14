import Foundation
import CalCore

/// Launch arguments for UI tests and screenshots. They exist in Debug builds only: in Release the
/// literals aren't compiled in, so a shipped app can't be switched to sample data, a pinned clock or
/// a forced appearance (RL-12; `tools/ci.sh` checks the archived binary for them).
/// `-measureLaunch` (App/LaunchMetrics.swift) stays in Release: the launch gate measures Release.
enum LaunchOptions {
    #if DEBUG
    /// `-useSampleData`: the prototype's sample data in memory instead of the live store.
    static let usesSampleData = ProcessInfo.processInfo.arguments.contains("-useSampleData")
    /// `-uiAppearance light|dark`: forces the appearance for this run. Never saved (RL-11).
    static let appearanceOverride = UserDefaults.standard.string(forKey: "uiAppearance").flatMap(Appearance.init(rawValue:))
    /// `-screenshotNow 2027-03-12T09:41` or `09:41`: pins the app's clock (ScreenshotMode).
    static let screenshotNow = UserDefaults.standard.string(forKey: "screenshotNow")
    /// `-mockWeather clear,cold,rain,cloudy,snow,hot,clear` (one word per day from today) or `none`
    /// (no forecast: the schedule line). With `-useSampleData` only; default = the sample week.
    static let mockWeather = UserDefaults.standard.string(forKey: "mockWeather")
    #else
    static let usesSampleData = false
    static let appearanceOverride: Appearance? = nil
    static let screenshotNow: String? = nil
    static let mockWeather: String? = nil
    #endif

    /// The appearance the window uses: the run's override, else the saved Settings › Appearance.
    static func appearance(saved: Appearance, override: Appearance? = appearanceOverride) -> Appearance {
        override ?? saved
    }
}
