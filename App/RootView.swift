import SwiftUI
import CalCore
import CalDesign
import FeatureCalendar
import FeatureToday
import FeatureEditor
import FeatureTasks
import CalData
import FeatureSettings

enum AppTab: Hashable, CaseIterable {
    case today, calendar, tasks

    var icon: String {
        switch self {
        case .today: "sun"
        case .calendar: "cal"
        case .tasks: "tasks"
        }
    }

    var title: String {
        switch self {
        case .today: String(localized: "Today")
        case .calendar: String(localized: "Calendar")
        case .tasks: String(localized: "Tasks")
        }
    }

    /// Kind of item the + button creates on this tab (prototype: Tasks → task, else event).
    var newKind: ItemKind { self == .tasks ? .task : .event }
}

/// The app shell: three tabs under the glass island, the + button, the Settings corner button
/// on Today, the toast host and the editor sheet. Features plug in where the placeholders are.
struct RootView: View {
    /// The live data layer (nil when running on sample data).
    var data: CalDataStack?
    /// True while the store is still opening at launch: the launch background stays up (pages
    /// would be empty), and if that takes long the dock appears, without content or taps.
    var isLoading = false
    var notifications: NotificationRouter

    @State private var tab: AppTab = .today
    @State private var editor: EditorRequest?
    @State private var settingsOpen = false
    @State private var scrollToTop: [AppTab: Int] = [:]
    /// Calendar's selected day. Shared with FeatureCalendar (binding) so `showDay` and the
    /// + button agree with what Calendar shows.
    @State private var selectedDay: Date?
    /// Set when loading takes longer than a glance (150 ms): then the dock shows meanwhile.
    @State private var showShellWhileLoading = false
    /// Shown once when the store had to be rebuilt or can't save (RL-2).
    @State private var storeNotice: StoreNotice?
    @Namespace private var editorZoom
    @Environment(\.clock) private var clock

    var body: some View {
        GeometryReader { proxy in
            let safeBottom = proxy.safeAreaInsets.bottom
            ZStack {
                Self.background
                StoreErrorBridge(data: data)

                Group {
                    if isLoading {
                        Color.clear
                    } else if settingsOpen {
                        SettingsView(onClose: closeSettings)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    } else {
                        page
                            .safeAreaPadding(.bottom, max(0, CalMetrics.scrollBottomInset - safeBottom))
                            .transition(.opacity)
                            .onAppear { LaunchMetrics.contentFrame() }
                    }
                }

                if !settingsOpen, !isLoading || showShellWhileLoading {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        ZStack(alignment: .bottom) {
                            BottomFade()
                            GlassDock(
                                selection: $tab,
                                items: AppTab.allCases.map { .init(id: $0, icon: $0.icon, title: $0.title, identifier: CalA11yID.tab("\($0)")) },
                                addLabel: String(localized: "New"),
                                onAdd: { editor = .new(kind: tab.newKind, day: newItemDay, time: nil) },
                                onReselect: { scrollToTop[$0, default: 0] += 1 }
                            )
                            .padding(.bottom, CalMetrics.islandBottom)
                        }
                    }
                    .ignoresSafeArea(.container, edges: .bottom)
                    .ignoresSafeArea(.keyboard)
                    .allowsHitTesting(!isLoading)
                    .transition(.opacity)
                }
            }
        }
        .animation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.23), value: tab)
        .animation(.easeOut(duration: 0.2), value: isLoading)
        .animation(.easeOut(duration: 0.2), value: showShellWhileLoading)
        .task(id: isLoading) {
            guard isLoading else { return }
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled { showShellWhileLoading = true }
        }
        // Inside the toast host so the editor's Undo / "Added to …" toasts reach it.
        .itemEditorSheet($editor, transition: editorZoom)
        .toastHost(bottom: settingsOpen ? 30 : CalMetrics.toastBottom)
        .environment(\.editorTransitionNamespace, editorZoom)
        .environment(\.openEditor, OpenEditorAction { request in editor = request })
        .environment(\.openSettings, OpenSettingsAction { openSettings() })
        // A notification tap that launched the app waits for the store. onAppear covers a request
        // that was already set before the first frame (onChange never sees an initial value).
        .onAppear { openRequestedItem() }
        .onChange(of: notifications.request) { openRequestedItem() }
        .onChange(of: isLoading) { openRequestedItem() }
        // A tap that came in while a sheet was open waits for it to close (RL-3). The delay lets
        // the dismissal finish: presenting during it can fail and lose the request.
        .onChange(of: editor == nil) { _, closed in
            guard closed, notifications.request != nil else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                openRequestedItem()
            }
        }
        .task(id: data.map(ObjectIdentifier.init)) {
            guard let data else { return }
            storeNotice = StoreNotice(data.recovery)
            if let storeNotice { Diagnostics.logger(.diagnostics).error("store notice shown: \(String(describing: storeNotice), privacy: .public)") }
        }
        .alert(storeNotice?.title(locale: clock.locale) ?? "", isPresented: Binding(
            get: { storeNotice != nil }, set: { if !$0 { storeNotice = nil } }
        ), presenting: storeNotice) { _ in
            Button(Localizer(locale: clock.locale, bundle: .main)("OK")) { storeNotice = nil }
        } message: { notice in
            Text(notice.message(locale: clock.locale))
        }
        .environment(\.showDay, ShowDayAction { day in
            selectedDay = clock.startOfDay(day)
            settingsOpen = false
            tab = .calendar
        })
    }


    /// One plain background on every tab and in Settings. Today's sun glow was removed by the
    /// owner (2026-12-14, "배경 그라데이션 삭제").
    static let background = ScreenBackground()

    /// Opens a tapped notification's item. While the store opens, or while an editor sheet is up
    /// (possibly with a draft, or with the icon sheet on top), the request stays pending.
    private func openRequestedItem() {
        guard let request = notifications.request,
              EditorRequestRoute.route(isLoading: isLoading, sheetOpen: editor != nil) == .openNow else { return }
        notifications.request = nil
        settingsOpen = false
        editor = request
    }

    /// New items land on Calendar's selected day there, else today.
    private var newItemDay: Date {
        tab == .calendar ? (selectedDay ?? clock.today) : clock.today
    }

    private var calendarSelection: Binding<Date> {
        Binding(get: { selectedDay ?? clock.today }, set: { selectedDay = clock.startOfDay($0) })
    }

    @ViewBuilder
    private var page: some View {
        switch tab {
        case .today: TodayView(scrollToTop: scrollToTop[.today, default: 0])
        case .calendar: CalendarView(selection: calendarSelection, scrollToTop: scrollToTop[.calendar, default: 0])
        case .tasks: TasksView(scrollToTop: scrollToTop[.tasks, default: 0])
        }
    }

    private func closeSettings() {
        withAnimation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.32)) { settingsOpen = false }
    }

    private func openSettings() {
        withAnimation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.32)) { settingsOpen = true }
    }
}

/// Routes the data layer's write failures (already rolled back) into a toast.
private struct StoreErrorBridge: View {
    var data: CalDataStack?
    @Environment(\.showToast) private var showToast
    @Environment(\.clock) private var clock

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            // Again when the store attaches after launch.
            .task(id: data.map(ObjectIdentifier.init)) {
                let locale = clock.locale
                let show = showToast
                data?.store.onError = { error in show(Toast(error.message(locale: locale))) }
            }
    }
}

#Preview {
    RootView(notifications: NotificationRouter())
        .environment(\.calendarStore, InMemoryStore.preview())
        .environment(\.clock, .preview)
}
