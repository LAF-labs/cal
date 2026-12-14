import SwiftUI
import UIKit
import CalCore
import CalDesign

/// The seven days of this week (honouring the week-start pref) with mini beads per day.
/// Each day is drawn like a Calendar month-grid cell: the weekday initial above a 40 pt circle
/// with the number, today in the 1.5 pt sun ring, past days dimmer, beads under the circle.
/// Only numbers in circles: no pill or capsule around the week or a day. Tapping a day picks it
/// for the headline (its weather, or its schedule line) and puts a disc behind it; tapping the
/// picked day again shows it in Calendar (`TodayModel.tapDay`).
struct WeekStrip: View {
    let days: [TodayWeekDay]
    let copy: TodayCopy
    let colorFor: (CalCategory.ID) -> Color

    /// VoiceOver name of a day (CalEngine `TodayWeekDay.dayLabel`).
    static func dayLabel(_ day: Date, isToday: Bool, events: Int, clock: Clock, copy: TodayCopy) -> String {
        TodayWeekDay.dayLabel(day, isToday: isToday, events: events, clock: clock, copy: copy)
    }
    let onSelect: (Date) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme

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

    var body: some View {
        let disc = (40 * scale).rounded()
        HStack(spacing: 0) {
            ForEach(days) { day in
                dayButton(day, disc: disc)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, -3)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(copy.thisWeek)
    }

    private func dayButton(_ day: TodayWeekDay, disc: CGFloat) -> some View {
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
        .accessibilityHint(day.isSelected ? copy.showInCalendarHint : copy.selectDayHint)
        .accessibilityAddTraits(day.isSelected ? .isSelected : [])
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
