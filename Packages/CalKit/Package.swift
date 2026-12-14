// swift-tools-version: 6.2
// Owner: engine session (CalEngine + features). Other sessions ask the orchestrator for changes.
import PackageDescription

/// Approachable concurrency, as in new Xcode 26 app targets.
let approachable: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

/// UI targets: everything is main-actor unless marked otherwise.
let uiTarget: [SwiftSetting] = approachable + [.defaultIsolation(MainActor.self)]

/// View targets (CalDesign, Feature*): no runtime actor-isolation checks. On iOS 26 SwiftUI's
/// async renderer may build ForEach items and layouts off the main thread during animations, and
/// Swift 6's dynamic check traps a main-actor closure there (the App target sets the same flag in
/// project.yml). CalCore, CalData and CalEngine keep the checks; test targets don't take the flag.
let viewTarget: [SwiftSetting] = uiTarget + [.unsafeFlags(["-Xfrontend", "-disable-dynamic-actor-isolation"])]

let features = ["FeatureToday", "FeatureCalendar", "FeatureTasks", "FeatureEditor", "FeatureSettings"]

let package = Package(
    name: "CalKit",
    defaultLocalization: "en",
    // macOS only so `swift test --filter CalEngineTests` runs the engine's logic tests on the Mac,
    // without a simulator (CalCore + CalEngine import no UIKit). The app itself is iPhone only.
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "CalCore", targets: ["CalCore"]),
        .library(name: "CalDesign", targets: ["CalDesign"]),
        .library(name: "CalData", targets: ["CalData"]),
        .library(name: "CalEngine", targets: ["CalEngine"]),
        .library(name: "CalWeather", targets: ["CalWeather"]),
    ] + features.map { .library(name: $0, targets: [$0]) },
    targets: [
        // Models, store protocol, date math, formatting, sample data, environment actions.
        // Not main-actor by default: models are Sendable values; the store protocol is @MainActor.
        // Resources: the formatter's words, sample titles and built-in category names, in every
        // language Cal ships (String Catalogs; see docs/l10n/README.md).
        .target(name: "CalCore", resources: [.process("Resources")], swiftSettings: approachable),
        .testTarget(name: "CalCoreTests", dependencies: ["CalCore"], swiftSettings: approachable),

        // Tokens, fonts, icons, primitives, glass tab island, toast.
        .target(
            name: "CalDesign",
            dependencies: ["CalCore"],
            resources: [.process("Resources")],
            swiftSettings: viewTarget
        ),
        .testTarget(name: "CalDesignTests", dependencies: ["CalDesign"], swiftSettings: uiTarget),

        // SwiftData + CloudKit store, EventKit bridge, notifications, prefs persistence.
        .target(name: "CalData", dependencies: ["CalCore"], resources: [.process("Resources")], swiftSettings: approachable),
        .testTarget(name: "CalDataTests", dependencies: ["CalData"], swiftSettings: approachable),

        // Presentation-agnostic screen models, copy and layout math (no SwiftUI): what every
        // Feature view renders and the intents it sends. See docs/engine-api.md.
        .target(
            name: "CalEngine",
            dependencies: ["CalCore"],
            resources: [.process("Resources")],
            swiftSettings: uiTarget
        ),
        .testTarget(name: "CalEngineTests", dependencies: ["CalEngine"], swiftSettings: uiTarget),
        // The editor's writes through the real store into a fake EventKit (span-aware): what the
        // engine sends is what lands in the user's calendars (engine QA EL-1, EL-2, EL-3).
        .testTarget(name: "EngineIntegrationTests", dependencies: ["CalEngine", "CalData"], swiftSettings: uiTarget),

        // The Today headline's weather: WeatherKit daily forecast for a coarse CoreLocation fix
        // (When-In-Use), behind CalEngine's `ForecastSource`. Only App/ imports it.
        .target(name: "CalWeather", dependencies: ["CalCore", "CalEngine"], swiftSettings: approachable),
        .testTarget(name: "CalWeatherTests", dependencies: ["CalWeather"], swiftSettings: approachable),
    ] + features.flatMap { name -> [Target] in
        [
            .target(
                name: name,
                dependencies: ["CalCore", "CalDesign", "CalEngine"],
                resources: name == "FeatureEditor" ? [] : [.process("Resources")],
                swiftSettings: viewTarget
            ),
            .testTarget(name: "\(name)Tests", dependencies: [.target(name: name)], swiftSettings: uiTarget),
        ]
    }
)
