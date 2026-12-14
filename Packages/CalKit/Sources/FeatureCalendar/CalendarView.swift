import SwiftUI
import UIKit
import CalCore
import CalDesign

/// The Calendar tab: glass top bar with the month picker, weekday header, month grid with beads,
/// the day sentence and the agenda card.
///
/// The App owns the selected day (`selection`) so `\.showDay` (Today's week strip) and the + button
/// agree with what Calendar shows. Setting the binding from outside pages to that month and selects
/// the day. `scrollToTop` bumps (tab re-tap) scroll back to the top.
public struct CalendarView: View {
    @Binding private var selection: Date
    private let scrollToTop: Int
    /// False renders the content without a ScrollView (ImageRenderer snapshots can't draw one).
    private let scrolls: Bool

    /// Month on screen, picker and the day drawn as today (CalEngine).
    @State private var model: CalendarModel
    /// Month slide: the new grid starts at ±24 pt / 30 % and eases in.
    @State private var slideX: CGFloat = 0
    @State private var slideOpacity: Double = 1
    /// Day change: the sentence and card start dimmed (and the card 6 pt low) and ease in.
    @State private var dayEntering = false
    @State private var dragX: CGFloat = 0
    @State private var scrollTick = 0

    @Environment(\.clock) private var clock
    @Environment(\.calendarStore) private var store
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(selection: Binding<Date>, scrollToTop: Int = 0) {
        self.init(selection: selection, scrollToTop: scrollToTop, scrolls: true)
    }

    init(selection: Binding<Date>, scrollToTop: Int = 0, scrolls: Bool, pickerOpen: Bool = false) {
        self._selection = selection
        self.scrollToTop = scrollToTop
        self.scrolls = scrolls
        self._model = State(initialValue: CalendarModel(pickerOpen: pickerOpen))
    }

    private var month: Date { model.month(selection: selection, clock: clock) }
    private var isTodaySelected: Bool { model.isTodaySelected(selection, clock: clock) }
    /// Dynamic Type factor for the grid: capped so seven discs fit at 375 pt.
    private var gridScale: CGFloat { min(max(dynamicTypeSize.calScale, 0.88), 1.2) }

    public var body: some View {
        // Re-drawn when the day changes (midnight, time zone, clock): the today ring and pill follow.
        let _ = model.drawnToday
        // Two store reads for the whole month (see `MonthData`), shared by the grid and the agenda.
        let data = MonthData(month: month, clock: clock, store: store)
        ZStack(alignment: .top) {
            if scrolls {
                ScrollViewReader { reader in
                    ScrollView {
                        content(data, barInset: 0)
                    }
                    .scrollIndicators(.hidden)
                    // The bar is a real safe-area bar, so iOS draws its scroll edge under it (hard ≈ the
                    // prototype's solid fade; an overlaid bar got the blurred edge drawn on top of it).
                    .scrollEdgeEffectStyle(.hard, for: .top)
                    .safeAreaBar(edge: .top) { bar }
                    .onChange(of: scrollToTop) { scrollTop(reader) }
                    .onChange(of: scrollTick) { scrollTop(reader) }
                }
            } else {
                content(data, barInset: 44).fixedSize(horizontal: false, vertical: true)
                TopFade()
                bar
            }

            if model.isPickerOpen {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { setPicker(false) }
                    .accessibilityHidden(true)

                MonthPicker(shownMonth: month, year: $model.pickerYear,
                            onPick: pick(year:month:), onClose: { setPicker(false) })
                    .padding(.horizontal, CalMetrics.gutter)
                    .padding(.top, 44 + 8)
                    .transition(
                        .asymmetric(
                            insertion: .opacity
                                .combined(with: .offset(y: -6))
                                .combined(with: .scale(scale: 0.98, anchor: .top)),
                            removal: .opacity.combined(with: .scale(scale: 0.98, anchor: .top))
                        )
                    )
            }
        }
        .background(CalColor.bg)
        .onChange(of: selection) { _, new in
            // Set from outside (Today's week strip): page to that month.
            if let move = model.selectionChanged(to: new, clock: clock) { apply(move) }
            replayDayEntrance()
        }
        .sensoryFeedback(trigger: selection) { _, _ in prefsStore.prefs.haptics ? .selection : nil }
        .task {
            _ = model.dayMayHaveChanged(selection: selection, clock: clock)
            // Midnight, a time-zone change, DST or a clock change (also delivered on resume).
            for await _ in NotificationCenter.default.notifications(named: UIApplication.significantTimeChangeNotification) {
                dayMayHaveChanged()
            }
        }
    }

    /// After midnight (or a time-zone change) the ring moves to the new today; if the old today
    /// was selected, the new today is selected (paging when it's in the next month).
    private func dayMayHaveChanged() {
        if let move = model.dayMayHaveChanged(selection: selection, clock: clock) { apply(move) }
    }

    // MARK: Content

    private var bar: some View {
        CalendarBar(
            month: month,
            isPickerOpen: model.isPickerOpen,
            isTodaySelected: isTodaySelected,
            onMonths: { setPicker(!model.isPickerOpen) },
            onToday: goToday
        )
        .padding(.horizontal, CalMetrics.gutter)
    }

    /// `barInset`: room for the bar when it isn't a safe-area bar (snapshots).
    private func content(_ data: MonthData, barInset: CGFloat) -> some View {
        // The selected day is on the grid except for a moment while paging from outside.
        let agenda = data.agenda(for: selection) ?? DayAgenda(day: selection, store: store)
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 0).id(ScrollAnchor.top)

            WeekdayHeader(scale: gridScale)
                .padding(.horizontal, -3)
                .padding(.top, barInset + 22)

            grid(data)
                .padding(.horizontal, -3)
                .padding(.top, 8)

            DaySentence(agenda: agenda)
                .padding(.top, 22)
                .opacity(dayEntering ? 0.45 : 1)

            if !agenda.isEmpty {
                AgendaCard(agenda: agenda)
                    .padding(.top, 18)
                    .opacity(dayEntering ? 0.55 : 1)
                    .offset(y: dayEntering ? 6 : 0)
            }
        }
        .padding(.horizontal, CalMetrics.gutter)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func grid(_ data: MonthData) -> some View {
        MonthGrid(data: data, selection: selection, scale: gridScale, onSelect: select)
            .offset(x: reduceMotion ? 0 : dragX * 0.35)
            .opacity(1 - min(abs(dragX) / 500, 0.35))
            .offset(x: slideX)
            .opacity(slideOpacity)
            .contentShape(Rectangle())
            .simultaneousGesture(swipe)
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .pageUp, .pageDown]) { press in
                switch press.key {
                case .leftArrow: step(-1)
                case .rightArrow: step(1)
                case .upArrow: step(-7)
                case .downArrow: step(7)
                case .pageUp: page(-1)
                default: page(1)
                }
                return .handled
            }
            .accessibilityScrollAction { edge in
                switch edge {
                case .trailing, .bottom: page(1, announce: true)
                case .leading, .top: page(-1, announce: true)
                }
            }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { value in
                let dx = value.translation.width, dy = value.translation.height
                guard abs(dx) > abs(dy) * 1.2 else { return }
                dragX = dx
            }
            .onEnded { value in
                let dx = value.translation.width, dy = value.translation.height
                if abs(dx) > 50, abs(dx) > abs(dy) * 1.5 {
                    page(dx < 0 ? 1 : -1)
                } else if dragX != 0 {
                    withAnimation(.spring(duration: 0.3, bounce: 0.2)) { dragX = 0 }
                }
            }
    }

    // MARK: Actions

    /// Selects a day. In this month the disc slides; another month pages there first.
    private func select(_ day: Date) {
        if let move = model.select(day, selection: selection, clock: clock) { apply(move) }
    }

    private func step(_ days: Int) {
        if let move = model.step(days: days, selection: selection, clock: clock) { apply(move) }
    }

    /// Next/previous month. Selects today when it's in that month, else the 1st (as the prototype).
    private func page(_ direction: Int, announce: Bool = false) {
        guard model.canPage(direction, selection: selection, clock: clock) else { return }
        let move = model.page(direction, selection: selection, clock: clock)
        apply(move)
        if announce, let text = model.announcement(for: move, clock: clock) {
            AccessibilityNotification.Announcement(text).post()
        }
    }

    /// Runs a move: the disc slides within the month; a page swaps the grid with the gentle slide,
    /// selecting the day without the disc flight.
    private func apply(_ move: CalendarMove) {
        switch move {
        case .select(let day):
            if reduceMotion {
                selection = day
            } else {
                withAnimation(CalendarMotion.select) { selection = day }
            }
        case .page(_, let day, let direction):
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                model.apply(move)
                selection = day
                dragX = 0
            }
            guard !reduceMotion else { return }
            withTransaction(transaction) {
                slideX = CGFloat(direction) * CalendarMotion.slideDistance
                slideOpacity = 0.3
            }
            Task { @MainActor in
                withAnimation(.timingCurve(0.22, 0.78, 0.19, 1, duration: CalendarMotion.slideDuration)) {
                    slideX = 0
                    slideOpacity = 1
                }
            }
        }
    }

    /// The prototype's day-change motion: sentence .45 → 1 (0.2 s), card .55 / +6 pt → rest (0.275 s).
    /// Plain state animation; keyframe animators drew above the bar while scrolled.
    private func replayDayEntrance() {
        guard !reduceMotion else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { dayEntering = true }
        Task { @MainActor in
            withAnimation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.25)) { dayEntering = false }
        }
    }

    private func goToday() {
        let wasOpen = model.isPickerOpen
        let move = withAnimation(reduceMotion || !wasOpen ? nil : CalendarMotion.picker) {
            model.goToday(selection: selection, clock: clock)
        }
        if let move { apply(move) }
        scrollTick += 1
    }

    private func setPicker(_ open: Bool) {
        withAnimation(reduceMotion ? nil : CalendarMotion.picker) { _ = model.setPicker(open, selection: selection, clock: clock) }
    }

    private func pick(year: Int, month monthNumber: Int) {
        let move = withAnimation(reduceMotion ? nil : CalendarMotion.picker) {
            model.pick(year: year, month: monthNumber, selection: selection, clock: clock)
        }
        if let move { apply(move) }
    }

    private func scrollTop(_ reader: ScrollViewProxy) {
        if reduceMotion {
            reader.scrollTo(ScrollAnchor.top, anchor: .top)
        } else {
            withAnimation(.smooth(duration: 0.35)) { reader.scrollTo(ScrollAnchor.top, anchor: .top) }
        }
    }
}

private enum ScrollAnchor: Hashable { case top }

/// Content fades out under the bar, as the prototype's `.stage::after`: bg → bg 64 % at 65 % → clear,
/// from the screen top to 64 pt below the safe-area top (126 pt on a 62 pt inset).
struct TopFade: View {
    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                LinearGradient(stops: [
                    .init(color: CalColor.bg, location: 0),
                    .init(color: CalColor.bg.opacity(0.64), location: 0.65),
                    .init(color: CalColor.bg.opacity(0), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                .frame(height: proxy.safeAreaInsets.top + 64)
                Spacer(minLength: 0)
            }
            .ignoresSafeArea(edges: .top)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Previews

#Preview("Calendar") {
    @Previewable @State var day = SampleData.previewNow
    CalendarView(selection: $day)
        .environment(\.calendarStore, InMemoryStore.preview())
        .environment(\.clock, .preview)
        .preferredColorScheme(.dark)
}

#Preview("Calendar · Korean") {
    @Previewable @State var day = SampleData.previewNow
    CalendarView(selection: $day)
        .environment(\.calendarStore, InMemoryStore(clock: .previewKorean))
        .environment(\.clock, .previewKorean)
        .environment(\.locale, Locale(identifier: "ko_KR"))
        .preferredColorScheme(.dark)
}

#Preview("Calendar · Light") {
    @Previewable @State var day = SampleData.previewNow
    CalendarView(selection: $day)
        .environment(\.calendarStore, InMemoryStore.preview())
        .environment(\.clock, .preview)
        .preferredColorScheme(.light)
}
