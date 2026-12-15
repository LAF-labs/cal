import SwiftUI
import UIKit
import CalCore
import CalDesign

/// The week strip: seven days per page, honouring the week-start pref, with mini beads per day.
/// Each day is drawn like a Calendar month-grid cell: the weekday initial above a 40 pt circle
/// with the number, today in the 1.5 pt sun ring, past days dimmer, beads under the circle.
/// Only numbers in circles: no pill or capsule around the week or a day. Tapping a day picks it
/// for the headline (its weather, or its schedule line) and puts a disc behind it; tapping it again
/// changes nothing (it never opens Calendar; owner, 2026-12-15).
///
/// The strip pages like a carousel, one week per page and edge to edge (owner, 2026-12-15): swipe
/// left for next week, right for the week before (mirrored in right-to-left languages). It follows
/// the finger and can be caught mid-flight (a paging `ScrollView`). Only three weeks are laid out,
/// the shown one and its neighbours (`TodayScreen.weeks`, one store read); once a swipe comes to
/// rest the model moves to that week and the window follows it (the scroll position is kept by
/// id, so nothing jumps). VoiceOver pages with the days' "Next week" / "Previous week" actions or
/// a three-finger swipe; the Today tab re-selected comes back to this week (`TodayModel.backToToday`).
struct WeekStrip: View {
    /// The week the model shows, in weeks from this week (`TodayModel.weekOffset`).
    let shownWeek: Int
    /// The shown week and its neighbours (`TodayScreen.weeks`).
    let pages: [TodayWeekPage]
    let copy: TodayCopy
    let colorFor: (CalCategory.ID) -> Color
    let onSelect: (Date) -> Void
    /// The strip settled on another week (`TodayModel.showWeek`).
    let onShowWeek: (Int) -> Void

    init(shownWeek: Int, pages: [TodayWeekPage], copy: TodayCopy, colorFor: @escaping (CalCategory.ID) -> Color,
         onSelect: @escaping (Date) -> Void, onShowWeek: @escaping (Int) -> Void) {
        self.shownWeek = shownWeek
        self.pages = pages
        self.copy = copy
        self.colorFor = colorFor
        self.onSelect = onSelect
        self.onShowWeek = onShowWeek
        _page = State(initialValue: shownWeek)
    }

    /// VoiceOver name of a day (CalEngine `TodayWeekDay.dayLabel`).
    static func dayLabel(_ day: Date, isToday: Bool, events: Int, clock: Clock, copy: TodayCopy) -> String {
        TodayWeekDay.dayLabel(day, isToday: isToday, events: events, clock: clock, copy: copy)
    }

    /// The page the scroll view is on (nil mid-swipe on some frames). Told to the model only once
    /// the scroll is idle, so the window of pages never changes under a finger.
    @State private var page: Int?
    /// Where VoiceOver focus goes after a "Next week" / "Previous week" action.
    @AccessibilityFocusState private var focusedDay: Date?

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The picked day's disc, as Calendar's selection: bg2 in dark, bg4 in light (flat, no edge).
    private var selectionFill: Color { colorScheme == .dark ? CalColor.bg2 : CalColor.bg4 }

    /// The Calendar grid's factor: body growth, kept between 0.88 and 1.2 so seven circles fit at 375 pt.
    private var scale: CGFloat { Self.scale(for: typeSize) }

    static func scale(for size: DynamicTypeSize) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        let body = UIFontMetrics(forTextStyle: .body).scaledValue(for: 100, compatibleWith: traits) / 100
        return min(max(body, 0.88), 1.2)
    }

    /// Weekday initial → circle.
    static let labelGap: CGFloat = 4
    /// Circle → beads (the grid's VStack spacing).
    static let beadGap: CGFloat = 4
    /// A page's inset from the screen edge: the gutter, less the 3 pt the days always reached past it.
    static let pageInset: CGFloat = CalMetrics.gutter - 3

    var body: some View {
        let disc = (40 * scale).rounded()
        // Pages are screen-wide (the scroll view reaches past the gutters), so a week slides in
        // from the screen edge rather than appearing at the gutter.
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(pages) { page in
                    weekPage(page, disc: disc)
                        .padding(.horizontal, Self.pageInset)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $page)
        // The window is centred on the shown week: open on it even before the position applies.
        .defaultScrollAnchor(.center, for: .initialOffset)
        .padding(.horizontal, -CalMetrics.gutter)
        .onScrollPhaseChange { _, phase in
            if phase == .idle, let page, page != shownWeek { onShowWeek(page) }
        }
        .onChange(of: shownWeek) {
            guard page != shownWeek else { return }
            withAnimation(reduceMotion ? nil : TodayMotion.ease) { page = shownWeek }
        }
    }

    private func weekPage(_ page: TodayWeekPage, disc: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(page.days) { day in
                dayButton(day, offset: page.offset, disc: disc)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(page.label)
    }

    /// VoiceOver's "Next week" / "Previous week": page, say which week, and keep focus on the same
    /// weekday there.
    private func page(by weeks: Int, from day: Date, offset: Int) {
        let target = offset + weeks
        guard let next = pages.first(where: { $0.offset == target }),
              let column = pages.first(where: { $0.offset == offset })?.days.firstIndex(where: { $0.day == day })
        else { return }
        withAnimation(reduceMotion ? nil : TodayMotion.ease) { page = target }
        onShowWeek(target)
        AccessibilityNotification.PageScrolled(AttributedString(next.label)).post()
        let targetDay = next.days[column].day
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 100 : 350))
            focusedDay = targetDay
        }
    }

    private func dayButton(_ day: TodayWeekDay, offset: Int, disc: CGFloat) -> some View {
        let isPast = day.isPast
        return Button { onSelect(day.day) } label: {
            VStack(spacing: 0) {
                Text(day.weekdayShort)
                    .font(CalFont.font(.text, size: (13 * scale).rounded(), weight: .medium))
                    .foregroundStyle(CalColor.text3)
                    .frame(height: (18 * scale).rounded())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(verbatim: day.number)
                    .font(CalFont.font(.text, size: (16 * scale).rounded(), weight: .semibold).monospacedDigit())
                    .foregroundStyle(isPast ? CalColor.text2 : CalColor.text)
                    .frame(width: disc, height: disc)
                    .background {
                        if day.isSelected && !day.isToday {
                            Circle().fill(selectionFill)
                        }
                    }
                    .overlay {
                        if day.isToday {
                            Circle().strokeBorder(CalColor.sun, lineWidth: 1.5)
                        }
                    }
                    .padding(.top, Self.labelGap)
                BeadRow(Self.marks(day.events, colorFor: colorFor, fitting: disc + 4), scale: .mini)
                    .frame(height: 5)
                    .opacity(isPast ? 0.5 : 1)
                    .padding(.top, Self.beadGap)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(CalPressStyle(scale: 0.94))
        .accessibilityLabel(day.spokenLabel)
        .accessibilityHint(day.isSelected ? "" : copy.selectDayHint)
        .accessibilityAddTraits(day.isSelected ? .isSelected : [])
        .accessibilityFocused($focusedDay, equals: day.day)
        .accessibilityAction(named: copy.nextWeek) { page(by: 1, from: day.day, offset: offset) }
        .accessibilityAction(named: copy.previousWeek) { page(by: -1, from: day.day, offset: offset) }
    }

    /// Mini beads (5/9/14 by length) that fit under the circle, as in the Calendar grid:
    /// marks are added in order while the row stays within `width`.
    static func marks(_ events: [CalEvent], colorFor: (CalCategory.ID) -> Color, fitting width: CGFloat = 44) -> [BeadMark] {
        var marks: [BeadMark] = []
        var used: CGFloat = 0
        for event in events {
            let mark = BeadMark.event(event, color: colorFor(event.categoryID), scale: .mini)
            guard case .bar(let length) = mark.kind else { continue }
            let next = used + (marks.isEmpty ? 0 : BeadScale.mini.spacing) + length
            if next > width { break }
            marks.append(mark)
            used = next
        }
        return marks
    }
}
