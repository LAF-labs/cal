import SwiftUI
import UserNotifications
import CalCore
import CalDesign
import CalData
import CalWeather
import FeatureSettings
import FeatureToday

@main
struct CalApp: App {
    @State private var prefsStore: PrefsStore
    /// The real data layer (SwiftData + iCloud, EventKit, notifications). Nil with `-useSampleData`,
    /// and for the first moments of launch while `CalDataStack.make` opens the store off the main actor.
    @State private var live: LiveData
    /// Prototype sample data around today, for screenshots (`-useSampleData` launch argument).
    @State private var sampleStore: InMemoryStore?
    @State private var notifications: NotificationRouter
    /// The onboarding flag. Sample-data runs use an onboarded stand-in (`-showOnboarding`: not onboarded).
    @State private var onboarding: OnboardingStore
    /// The Today headline's forecast: WeatherKit + coarse location live, a fixed sample week with
    /// `-useSampleData` (UI tests and screenshots never see the location prompt). Starts from the
    /// saved forecast; fetching waits for Today to appear.
    @State private var weather: TodayWeather
    @Environment(\.scenePhase) private var scenePhase

    static let usesSampleData = LaunchOptions.usesSampleData

    init() {
        // Debug only: push the CloudKit schema and quit, before the real store opens (never returns).
        #if DEBUG
        if LaunchOptions.initCloudKitSchema { CloudKitSchemaRun.runAndExit() }
        #endif
        LaunchMetrics.mark("init")
        LaunchMetrics.beginLaunch()
        CalFonts.register()
        LaunchMetrics.mark("fonts")
        if Self.usesSampleData {
            LaunchMetrics.store = "sample"
            let prefs = PrefsStore(Prefs(name: "Noor"))
            _prefsStore = State(initialValue: prefs)
            _sampleStore = State(initialValue: ScreenshotMode.sampleStore(clock: ScreenshotMode.clock(prefs: prefs.prefs)))
            _live = State(initialValue: LiveData())
            _onboarding = State(initialValue: .preview(onboarded: !LaunchOptions.showsOnboarding))
            let clock = ScreenshotMode.clock(prefs: prefs.prefs)
            _weather = State(initialValue: TodayWeather(source: ScreenshotMode.weatherSource(clock: clock)))
        } else {
            let prefs = PrefsStore(Prefs())
            _prefsStore = State(initialValue: prefs)
            // Prefs now (appearance and language are needed for the first frame); the store opens
            // on a background thread meanwhile and attaches as soon as it's ready.
            let live = LiveData()
            live.open(prefs: CalDataStack.startPrefs(prefs), opening: CalDataStack.beginOpening())
            _live = State(initialValue: live)
            _sampleStore = State(initialValue: nil)
            _onboarding = State(initialValue: OnboardingStore())
            _weather = State(initialValue: TodayWeather(source: LiveForecastSource()))
        }
        // Before launch finishes, so a tap on a notification that launches the app is delivered.
        let router = NotificationRouter()
        _notifications = State(initialValue: router)
        UNUserNotificationCenter.current().delegate = router
        LaunchMetrics.mark("initEnd")
    }

    private var data: CalDataStack? { live.stack }
    private var store: any CalendarStore { data?.store ?? sampleStore ?? InMemoryStore.placeholder }
    /// True until the live store is attached (never with sample data).
    private var isLoading: Bool { data == nil && sampleStore == nil }
    private var clock: Clock { data?.store.clock ?? ScreenshotMode.clock(prefs: prefsStore.prefs) }
    private var settingsServices: SettingsServices {
        var services: SettingsServices = data.map { .live($0) } ?? .preview(locale: clock.locale)
        // Settings › Weather reads and asks through the shared forecast.
        let weather = weather, clock = clock
        services.locationPermission = { weather.permission }
        services.requestLocation = {
            await weather.requestLocation(now: clock.now(), clock: clock)
            return weather.permission
        }
        services.weatherLegalURL = { weather.credit.legalPageURL }
        return services
    }
    /// Settings › Appearance, or the run's `-uiAppearance` override (Debug only), which is applied
    /// here and never written into the saved prefs (RL-11).
    private var appearance: Appearance { LaunchOptions.appearance(saved: prefsStore.prefs.appearance) }

    var body: some Scene {
        WindowGroup {
            RootView(data: data, isLoading: isLoading, notifications: notifications)
                .environment(onboarding)
                .onboarding(onboarding, ready: !isLoading)
                // Outside the onboarding overlay too: its calendar and notification steps go
                // through the live services.
                .environment(\.settingsServices, settingsServices)
                .environment(\.calendarStore, store)
                .environment(\.prefsStore, prefsStore)
                .environment(\.clock, clock)
                .environment(\.todayWeather, weather)
                // Settings › Display › Appearance (System / Light / Dark), per device.
                .preferredColorScheme(appearance.colorScheme)
                .background(WindowAppearance(appearance: appearance))
                .tint(CalColor.sun)
                .environment(\.exportDiagnostics, ExportDiagnosticsAction { await Diagnostics.shared.exportReport() })
                .onAppear { LaunchMetrics.firstFrame() }
                // MetricKit after the first frame, off the main thread (reads past payloads from disk).
                .task { Task.detached(priority: .utility) { Diagnostics.shared.start() } }
        }
        .onChange(of: scenePhase) { _, phase in
            switch ScenePhaseWork(phase) {
            case .becameActive:
                data?.becameActive()
                // Location may have changed in iOS Settings (Settings › Weather, the Today button).
                weather.checkPermission()
            case .wentToBackground:
                // The debounced snapshot write may be suspended with the app: write it now (RL-13).
                data?.store.writeSnapshotNow()
            case nil:
                break
            }
        }
    }
}

/// The live data layer, attached when `CalDataStack.make` finishes (nil until then, and always
/// with sample data). A class so the attach can start in `CalApp.init`, before any view exists.
@MainActor
@Observable
final class LiveData {
    private(set) var stack: CalDataStack?

    func open(prefs: PrefsPersistence, opening: CalDataStack.Opening) {
        Task {
            let signpost = LaunchMetrics.signposter.beginInterval("dataOpen")
            let stack = await CalDataStack.make(prefs: prefs, opening: opening)
            LaunchMetrics.signposter.endInterval("dataOpen", signpost)
            LaunchMetrics.mark("dataReady")
            self.stack = stack
        }
    }
}

/// What the app does when the scene phase changes.
enum ScenePhaseWork: Equatable {
    case becameActive, wentToBackground

    init?(_ phase: ScenePhase) {
        switch phase {
        case .active: self = .becameActive
        case .background: self = .wentToBackground
        default: return nil
        }
    }
}

/// Shows notifications while the app is open and turns taps into editor requests.
/// CalData puts `userInfo["item"]` on every notification it schedules:
/// `"event:<uuid>@<epoch seconds of the occurrence's start>"` or `"task:<uuid>"`. Reminders scheduled
/// by older builds may still say `"event:<uuid>"`; those open the event as stored.
@MainActor
@Observable
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    /// Set when the user taps a notification; RootView opens the editor and clears it.
    var request: EditorRequest?

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let item = response.notification.request.content.userInfo["item"] as? String
        guard let request = Self.request(for: item) else {
            Diagnostics.logger(.notifications).notice("notification tap without a known item")
            return
        }
        Diagnostics.logger(.notifications).notice("opening the item of a tapped notification")
        await MainActor.run { self.request = request }
    }

    nonisolated static func request(for item: String?) -> EditorRequest? {
        guard let parts = item?.split(separator: ":", maxSplits: 1), parts.count == 2 else { return nil }
        // "<uuid>" or "<uuid>@<epoch>": the occurrence, so a repeating event opens on the day the
        // reminder was for and "This event" applies to that day (RL-1).
        let rest = parts[1].split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
        guard let id = UUID(uuidString: String(rest[0])) else { return nil }
        var occurrence: Date?
        if rest.count == 2 {
            guard let epoch = TimeInterval(rest[1]) else { return nil }
            occurrence = Date(timeIntervalSince1970: epoch)
        }
        switch parts[0] {
        case "event": return .edit(.event(id), occurrenceStart: occurrence)
        case "task" where occurrence == nil: return .edit(.task(id))
        default: return nil
        }
    }
}

/// Mirrors the appearance pref onto the hosting window. `preferredColorScheme(nil)` doesn't hand a
/// window back to the system once it was forced light or dark, so "System" is set here explicitly;
/// this also covers sheets, menus and alerts presented from the window.
private struct WindowAppearance: UIViewRepresentable {
    var appearance: Appearance

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) {
        view.style = switch appearance {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }

    final class Probe: UIView {
        var style: UIUserInterfaceStyle = .unspecified { didSet { apply() } }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isHidden = true
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            guard let window, window.overrideUserInterfaceStyle != style else { return }
            window.overrideUserInterfaceStyle = style
        }
    }
}
