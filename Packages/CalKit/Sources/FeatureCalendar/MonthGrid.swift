import SwiftUI
import CalCore
import CalDesign

/// Weekday initials in display order (week start from prefs/locale). Hidden from VoiceOver:
/// every day button already says its weekday.
struct WeekdayHeader: View {
    var scale: CGFloat
    @Environment(\.clock) private var clock

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(clock.orderedWeekdaySymbols(.veryShort).enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(CalFont.font(.text, size: (13 * scale).rounded(), weight: .medium))
                    .frame(height: (18 * scale).rounded())
                    .foregroundStyle(CalColor.text3)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The month grid: whole weeks (5–6 rows), mini beads per day, out-of-month days dimmed and
/// hidden from VoiceOver, the sun ring on today, and one selection disc that slides between days.
///
/// Reads nothing from the store itself: `MonthData.dayCells` (CalEngine) gives each day's values, and
/// each cell gets plain values (`DayCell.Model`), so selecting a day re-renders only the two cells
/// whose `isSelected` changed.
struct MonthGrid: View {
    var data: MonthData
    var selection: Date
    /// Dynamic Type factor, already capped so seven 40 pt discs still fit at 375 pt.
    var scale: CGFloat
    var onSelect: (Date) -> Void

    @Environment(\.clock) private var clock
    @Environment(\.calendarStore) private var store
    @Namespace private var rotor

    private var rowHeight: CGFloat { (58 * scale).rounded() }
    private var disc: CGFloat { (40 * scale).rounded() }

    var body: some View {
        let cells = data.dayCells(selection: selection, clock: clock)
        let selectedIndex = cells.firstIndex(where: \.isSelected)
        let categories = Dictionary(store.categories.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let fallback = store.categories.first ?? .personal

        VStack(spacing: 0) {
            ForEach(0..<(cells.count / 7), id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach((row * 7)..<(row * 7 + 7), id: \.self) { i in
                        let cell = cells[i]
                        let beads = DayCell.miniMarks(cell.events, width: disc + 4) { categories[$0] ?? fallback }
                        DayCell(model: DayCell.Model(
                            day: cell.day,
                            number: cell.number,
                            isInMonth: cell.isInMonth,
                            isToday: cell.isToday,
                            isPast: cell.isPast,
                            isSelected: cell.isSelected,
                            disc: disc,
                            fontSize: (16 * scale).rounded(),
                            beads: beads.map(\.key),
                            spokenLabel: cell.spokenLabel,
                            spokenValue: cell.spokenValue
                        ), marks: beads.map(\.mark), onSelect: onSelect)
                        .equatable()
                        .frame(maxWidth: .infinity)
                        .frame(height: rowHeight, alignment: .top)
                        .accessibilityRotorEntry(id: cell.day, in: rotor)
                    }
                }
            }
        }
        .background(alignment: .topLeading) {
            GeometryReader { proxy in
                if let i = selectedIndex {
                    let column = proxy.size.width / 7
                    SelectionDisc()
                        .frame(width: disc, height: disc)
                        .offset(x: (CGFloat(i % 7) + 0.5) * column - disc / 2,
                                y: CGFloat(i / 7) * rowHeight)
                }
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(monthLabel))
        .accessibilityRotor(Text(verbatim: CalendarCopy(locale: clock.locale).daysWithPlans)) {
            ForEach(data.busyDays, id: \.self) { day in
                AccessibilityRotorEntry(Text(clock.spokenDate(day)), id: day, in: rotor)
            }
        }
    }

    private var monthLabel: String { clock.monthTitle(data.month).spoken }
}

/// The raised disc behind the selected day, with the card's top edge: `bg2` in dark (the
/// prototype's); `bg4` in light, where `bg2` on the ground was too faint to read as a selection.
struct SelectionDisc: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Circle()
            .fill(colorScheme == .dark ? CalColor.bg2 : CalColor.bg4)
            .overlay {
                // inset 0 1px 0 rgba(255,255,255,.06) in dark; a hairline top in light.
                Circle()
                    .strokeBorder(
                        LinearGradient(colors: [CalColor.cardEdge, .clear],
                                       startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.12)),
                        lineWidth: 1
                    )
            }
    }
}

/// One day of the grid. In-month days are buttons with full date labels; padding days are inert.
/// Plain values in, `Equatable`: SwiftUI skips cells whose model didn't change.
struct DayCell: View, Equatable {
    nonisolated struct Model: Equatable {
        var day: Date
        var number: String
        var isInMonth: Bool
        var isToday: Bool
        var isPast: Bool
        var isSelected: Bool
        var disc: CGFloat
        var fontSize: CGFloat
        /// What the beads show, as plain values (the drawn `BeadMark`s are main-actor types).
        var beads: [BeadKey]
        var spokenLabel: String
        var spokenValue: String
    }

    /// One mini bead: which event, how long, which colour.
    nonisolated struct BeadKey: Hashable {
        var id: UUID
        var start: Date
        var length: CGFloat
        var color: CategoryColor
    }

    var model: Model
    var marks: [BeadMark]
    var onSelect: (Date) -> Void

    nonisolated static func == (a: DayCell, b: DayCell) -> Bool { a.model == b.model }

    var body: some View {
        if model.isInMonth {
            Button { onSelect(model.day) } label: {
                label(marks: marks)
            }
            .buttonStyle(DayPressStyle())
            .accessibilityLabel(Text(verbatim: model.spokenLabel))
            .accessibilityValue(Text(verbatim: model.spokenValue))
            .accessibilityAddTraits(model.isSelected ? [.isSelected] : [])
        } else {
            label(marks: [])
                .accessibilityHidden(true)
        }
    }

    private func label(marks: [BeadMark]) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: model.number)
                .font(CalFont.font(.text, size: model.fontSize, weight: .semibold).monospacedDigit())
                .foregroundStyle(numberColor)
                .frame(width: model.disc, height: model.disc)
                .overlay {
                    if model.isToday && model.isInMonth {
                        Circle().strokeBorder(CalColor.sun, lineWidth: 1.5)
                    }
                }
            BeadRow(marks, scale: .mini)
                .frame(height: 5)
                .opacity(model.isPast ? 0.5 : 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
    }

    private var numberColor: Color {
        if !model.isInMonth { return CalColor.text3 }
        if model.isToday || model.isSelected { return CalColor.text }
        return model.isPast ? CalColor.text2 : CalColor.text
    }

    /// Event beads that fit under the number (about the disc's width).
    static func miniMarks(_ events: [CalEvent], width limit: CGFloat,
                          category: (CalCategory.ID) -> CalCategory) -> [(mark: BeadMark, key: BeadKey)] {
        var out: [(mark: BeadMark, key: BeadKey)] = []
        var width: CGFloat = 0
        for event in events {
            let c = category(event.categoryID)
            let mark = BeadMark.event(event, color: c.color, scale: .mini)
            guard case .bar(let length) = mark.kind else { continue }
            let next = width + (out.isEmpty ? 0 : BeadScale.mini.spacing) + length
            if next > limit { break }
            out.append((mark, BeadKey(id: event.id, start: event.start, length: length, color: c.colorToken)))
            width = next
        }
        return out
    }
}

/// Day press: a faint white wash on the number, as the prototype's hover.
private struct DayPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
