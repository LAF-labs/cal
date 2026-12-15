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
    /// `-showOnboarding`: with `-useSampleData`, start on the welcome screens (App Preview recording,
    /// tools/appstore-shots/preview.sh). Nothing is saved.
    static let showsOnboarding = ProcessInfo.processInfo.arguments.contains("-showOnboarding")
    /// `-uiAppearance light|dark`: forces the appearance for this run. Never saved (RL-11).
    static let appearanceOverride = UserDefaults.standard.string(forKey: "uiAppearance").flatMap(Appearance.init(rawValue:))
    /// `-screenshotNow 2027-03-12T09:41` or `09:41`: pins the app's clock (ScreenshotMode).
    static let screenshotNow = UserDefaults.standard.string(forKey: "screenshotNow")
    /// `-mockWeather clear,cold,rain,cloudy,snow,hot,clear` (one word per day from today) or `none`
    /// (no forecast: the schedule line). With `-useSampleData` only; default = the sample week.
    static let mockWeather = UserDefaults.standard.string(forKey: "mockWeather")
    /// `-mockLocation notAsked|denied`: the sample forecast's location permission (default allowed);
    /// `notAsked` shows Today's "See weather here" button, which then grants it.
    static let mockLocation = UserDefaults.standard.string(forKey: "mockLocation")
    /// `-emptyDays 0,1`: with `-useSampleData`, no sample events on these days (offsets from today),
    /// for captures of a free day's headline.
    static let emptyDays: Set<Int> = Set((UserDefaults.standard.string(forKey: "emptyDays") ?? "")
        .split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) })
    /// `-initCloudKitSchema`: creates the CloudKit Development schema and exits (App/CloudKitSchemaRun,
    /// `tools/cloudkit/init-schema.sh`). Needs a signed-in iCloud account on the device.
    static let initCloudKitSchema = ProcessInfo.processInfo.arguments.contains("-initCloudKitSchema")
    #else
    static let usesSampleData = false
    static let showsOnboarding = false
    static let appearanceOverride: Appearance? = nil
    static let screenshotNow: String? = nil
    static let mockWeather: String? = nil
    static let mockLocation: String? = nil
    static let emptyDays: Set<Int> = []
    static let initCloudKitSchema = false
    #endif

    /// The appearance the window uses: the run's override, else the saved Settings › Appearance.
    static func appearance(saved: Appearance, override: Appearance? = appearanceOverride) -> Appearance {
        override ?? saved
    }
}
