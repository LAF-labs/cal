import SwiftUI
import CalCore
import CalDesign

/// The Today tab: the selected day's weather sentence, this week, the schedule timeline and
/// today's tasks.
///
/// Reads `\.calendarStore`, `\.clock`, `\.prefsStore`, `\.todayWeather`; talks out through
/// `\.openEditor`, `\.showToast`. The app shell supplies the plain background (no glow
/// since 2026-12-14) and the bottom inset for the tab island.
public struct TodayView: View {
    /// Bumped by the app when the Today tab is re-selected: scrolls back to the top, and the week
    /// strip back to this week with today picked.
    public var scrollToTop: Int

    public init(scrollToTop: Int = 0) {
        self.scrollToTop = scrollToTop
    }

    @Environment(\.clock) private var clock
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position = ScrollPosition(edge: .top)
    @State private var offset: CGFloat = 0
    @State private var expandOrigin: CGFloat = 0
    @State private var moreBottom: CGFloat = 0
    @State private var screenBottom: CGFloat = 0
    /// Bumped by every Show more/less tap: a delayed scroll from an earlier tap stands down.
    @State private var moreTaps = 0

    public var body: some View {
        // The scroll view is laid out from the screen top (the status-bar inset becomes content
        // padding) so the fade mask below is in screen coordinates and covers what scrolls up
        // under the status bar. The system's soft top edge effect is off: one fade, the prototype's.
        GeometryReader { proxy in
            let safeTop = proxy.safeAreaInsets.top
            ScrollView {
                // Re-evaluates every minute ("17 min left", the now line) and so rolls over at midnight.
                TimelineView(.everyMinute) { _ in
                    TodayContent(now: clock.now(), reselected: scrollToTop, onToggleMore: toggledMore)
                }
                .padding(.top, safeTop + TodaySpacing.top)
                .padding(.horizontal, CalMetrics.gutter)
                .padding(.bottom, TodaySpacing.bottom)
                .onPreferenceChange(MoreButtonBottomKey.self) { moreBottom = $0 }
            }
            .scrollIndicators(.hidden)
            .scrollPosition($position)
            .scrollEdgeEffectHidden(true, for: .top)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in
                offset = y
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY + $0.safeAreaInsets.bottom } action: {
                screenBottom = $0
            }
            .mask(alignment: .top) { Self.topFade(safeTop: safeTop).ignoresSafeArea(edges: .bottom) }
            .ignoresSafeArea(.container, edges: .top)
        }
        .environment(\.todayScale, TodayScale(typeSize))
        .onChange(of: scrollToTop) {
            withAnimation(reduceMotion ? nil : TodayMotion.ease) { position.scrollTo(edge: .top) }
        }
    }

    /// Content fades out under the status bar. The prototype (no real status bar) faded 30→56 pt,
    /// which on a phone lands on the clock's row; here nothing shows down to 10 pt above the content
    /// top (below the status bar) and content is opaque from 2 pt below it; the resting headline
    /// starts `TodaySpacing.top` lower, clear of the fade.
    static func topFade(safeTop: CGFloat) -> some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: max(0, safeTop - 10))
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 12)
            Color.black
        }
    }

    /// Opening: once the rows have grown, scroll so "Show less" clears the + button by 12 pt.
    /// Closing: go back to where the list was opened from.
    private func toggledMore(_ open: Bool) {
        moreTaps += 1
        if open {
            expandOrigin = offset
            let tap = moreTaps
            Task {
                try? await Task.sleep(for: .milliseconds(320))
                guard tap == moreTaps else { return } // closed (or reopened) meanwhile
                let addButtonTop = screenBottom - CalMetrics.islandBottom - CalMetrics.islandHeight
                let gap = moreBottom - addButtonTop + 12
                if gap > 1 {
                    withAnimation(reduceMotion ? nil : TodayMotion.ease) { position.scrollTo(y: offset + gap) }
                }
            }
        } else {
            withAnimation(reduceMotion ? nil : TodayMotion.ease) { position.scrollTo(y: expandOrigin) }
        }
    }
}

/// When Today asks `TodayWeather` to refresh: each hour, on return to the app, and once onboarding ends.
private struct WeatherRefreshKey: Equatable {
    var hour: Int
    var active: Bool
    var onboarded: Bool
    var showWeather: Bool
}

/// Global bottom edge of the "Show more" button.
struct MoreButtonBottomKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// The screen's content without the scroll view (rendered directly in snapshot tests).
/// Renders `TodayModel.screen(…)` and sends taps to the model.
struct TodayContent: View {
    let now: Date
    /// `TodayView.scrollToTop`: a change brings the week strip back to this week and today.
    var reselected: Int
    var onToggleMore: (Bool) -> Void

    init(now: Date, expanded: Bool = false, reselected: Int = 0, onToggleMore: @escaping (Bool) -> Void = { _ in }) {
        self.now = now
        self.reselected = reselected
        self.onToggleMore = onToggleMore
        _model = State(initialValue: TodayModel(expanded: expanded))
    }

    @Environment(\.calendarStore) private var store
    @Environment(\.clock) private var clock
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.openEditor) private var openEditor
    @Environment(\.showToast) private var showToast
    @Environment(\.openSettings) private var openSettings
    @Environment(\.todayScale) private var scale
    @Environment(\.todayWeather) private var weather
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(OnboardingStore.self) private var onboarding: OnboardingStore?

    @State private var model: TodayModel

    var body: some View {
        let screen = model.screen(now: now, store: store, clock: clock, prefs: prefsStore.prefs, weather: weather)
        let today = screen.today
        let copy = screen.copy

        VStack(alignment: .leading, spacing: 0) {
            TodayHeadlineView(headline: screen.headline, colorFor: color)
            // The Settings gear scrolls with the page, in line with the greeting (which keeps
            // 52 pt clear for it). An overlay from outside so VoiceOver keeps it as its own button.
            .overlay(alignment: .topTrailing) {
                CornerGlassButton("gear", label: copy.settings) { openSettings() }
                    .padding(.top, -4)
            }

            if screen.asksForLocation {
                LocationPromptButton(copy: copy) {
                    guard let weather else { return }
                    Task { await weather.requestLocation(now: clock.now(), clock: clock) }
                }
                .padding(.top, 16)
                .transition(.opacity)
            }

            WeekStrip(
                shownWeek: screen.weekOffset, pages: screen.weeks, copy: copy, colorFor: color,
                onSelect: { day in withAnimation(TodayMotion.ease) { model.tapDay(day, today: today, calendar: clock.calendar) } },
                onShowWeek: { model.showWeek($0) })
                .padding(.top, TodaySpacing.headlineToWeek)

            ScheduleCard(schedule: screen.schedule, nowMinute: screen.nowMinute, copy: copy,
                         colorFor: color, onOpen: { openEditor(.edit($0.itemID, occurrenceStart: $0.start)) })
                .padding(.top, TodaySpacing.weekToSchedule)

            if let card = screen.tasks {
                TasksCard(
                    card: card, copy: copy,
                    colorFor: color,
                    onToggle: { model.toggle($0, today: today, store: store, clock: clock, effects: effects) },
                    onOpen: { openEditor(.edit($0.itemID)) },
                    onMoveLate: { model.moveLateToToday(today: today, store: store, clock: clock, effects: effects) },
                    onToggleMore: {
                        let open = withAnimation(TodayMotion.ease) { model.toggleExpanded() }
                        onToggleMore(open)
                    }
                )
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: MoreButtonBottomKey.self, value: proxy.frame(in: .global).maxY - 6)
                    }
                }
                .padding(.top, TodaySpacing.scheduleToTasks)
                .transition(.opacity)
            }

            if let credit = screen.weatherCredit {
                WeatherCreditView(credit: credit, copy: copy)
                    .padding(.top, TodaySpacing.credit)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(TodayMotion.toggle, value: screen.headline.openTasks.map(\.id))
        .animation(TodayMotion.ease, value: screen.asksForLocation)
        .onAppear { model.startSession(day: today, now: now, calendar: clock.calendar) }
        .onChange(of: today) { model.startSession(day: today, now: now, calendar: clock.calendar) }
        .onChange(of: reselected) {
            withAnimation(reduceMotion ? nil : TodayMotion.ease) { model.backToToday() }
        }
        // Background refresh, never before the first frame: on appear, each hour, on return to the
        // app. `TodayWeather` decides whether a fetch is due (new day, older than an hour).
        // A fetch never asks for location (only the "See weather here" button does); not while
        // onboarding is up either. No onboarding store in the environment (previews, tests) counts as done.
        .task(id: WeatherRefreshKey(hour: Int(now.timeIntervalSince1970 / 3600), active: scenePhase == .active,
                                    onboarded: onboarding?.hasOnboarded ?? true, showWeather: prefsStore.prefs.showWeather)) {
            guard let weather, scenePhase == .active, onboarding?.hasOnboarded ?? true,
                  prefsStore.prefs.showWeather else { return }
            // Out of the launch window: the saved forecast (or the schedule line) shows meanwhile.
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await weather.refresh(now: clock.now(), clock: clock)
        }
    }

    private func color(_ id: CalCategory.ID) -> Color { store.category(for: id).color }

    private var effects: EngineEffects {
        let haptics = prefsStore.prefs.haptics
        return EngineEffects(
            animate: { motion, body in withAnimation(motion == .toggle ? TodayMotion.toggle : TodayMotion.ease, body) },
            haptic: { _ in CalHaptics.tap(enabled: haptics) },
            showToast: showToast)
    }
}

#Preview("Today") {
    TodayView()
        .background(ScreenBackground())
        .environment(\.calendarStore, InMemoryStore.preview())
        .environment(\.clock, .preview)
        .environment(\.prefsStore, PrefsStore(.preview))
        .environment(\.todayWeather, TodayWeather(source: FixedForecastSource.sampleWeek(from: Clock.preview.today, clock: .preview)))
        .toastHost()
        .preferredColorScheme(.dark)
}

#Preview("Today · Korean") {
    TodayView()
        .background(ScreenBackground())
        .environment(\.calendarStore, InMemoryStore.preview())
        .environment(\.clock, .previewKorean)
        .environment(\.prefsStore, PrefsStore(.preview))
        .environment(\.todayWeather, TodayWeather(source: FixedForecastSource.sampleWeek(from: Clock.preview.today, clock: .preview)))
        .toastHost()
        .preferredColorScheme(.dark)
}

#Preview("Today · Light") {
    TodayView()
        .background(ScreenBackground())
        .environment(\.calendarStore, InMemoryStore.preview())
        .environment(\.clock, .preview)
        .environment(\.prefsStore, PrefsStore(.preview))
        .environment(\.todayWeather, TodayWeather(source: FixedForecastSource.sampleWeek(from: Clock.preview.today, clock: .preview)))
        .toastHost()
        .preferredColorScheme(.light)
}

/// The one-time "See weather here" button under the headline (canvas board 13): the only place,
/// with Settings › Weather, that asks for location. Gone once the prompt is answered.
struct LocationPromptButton: View {
    let copy: TodayCopy
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: action) {
                HStack(spacing: 8) {
                    Image(systemName: "location.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(CalColor.blue)
                    Text(copy.seeWeatherHere)
                        .calFont(.bodyStrong)
                        .foregroundStyle(CalColor.text)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Capsule().fill(CalColor.bg3))
                .overlay(Capsule().strokeBorder(CalColor.cardEdge))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("today.seeWeather")
            Text(copy.seeWeatherNote)
                .calFont(.meta)
                .foregroundStyle(CalColor.text3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
