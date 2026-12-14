import SwiftUI
import CalCore
import CalDesign

/// The Liquid Glass top bar: "January 2026 ⌄" (opens the month picker) and the "Today" pill.
struct CalendarBar: View {
    var month: Date
    var isPickerOpen: Bool
    var isTodaySelected: Bool
    var onMonths: () -> Void
    var onToday: () -> Void

    @Environment(\.clock) private var clock

    var body: some View {
        let title = clock.monthTitle(month)
        let copy = CalendarCopy(locale: clock.locale)
        HStack(spacing: 0) {
            Button(action: onMonths) {
                HStack(spacing: 6) {
                    if title.yearFirst {
                        Text(title.secondary).foregroundStyle(CalColor.text2)
                        Text(title.primary).foregroundStyle(CalColor.text)
                    } else {
                        Text(title.primary).foregroundStyle(CalColor.text)
                        Text(title.secondary).foregroundStyle(CalColor.text2)
                    }
                    CalIcon(.chev, size: 18, stroke: 1.6)
                        .foregroundStyle(CalColor.text2)
                        .rotationEffect(.degrees(isPickerOpen ? 180 : 0))
                        .padding(.trailing, -6)
                }
                .calFont(.bodyStrong)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .contentShape(Capsule())
            }
            .buttonStyle(CalPressStyle(scale: 0.97))
            .accessibilityLabel(Text(verbatim: title.spoken))
            .accessibilityHint(Text(verbatim: copy.monthPickerHint))
            .accessibilityValue(Text(verbatim: isPickerOpen ? copy.expanded : copy.collapsed))

            Spacer(minLength: 8)

            Button(action: onToday) {
                Text(verbatim: copy.today)
                    .calFont(.bodyStrong)
                    .foregroundStyle(isTodaySelected ? CalColor.text2 : CalColor.text)
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(Capsule().fill(CalColor.glassPill))
                    .contentShape(Capsule())
            }
            .buttonStyle(CalPressStyle(scale: 0.95))
            .disabled(isTodaySelected)
        }
        .padding(4)
        .frame(height: 44)
        .modifier(CalendarGlass(shape: Capsule(), glass: .regular.interactive()))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .animation(CalendarMotion.picker, value: isPickerOpen)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: copy.navigation))
    }
}

/// The glass month/year picker under the bar: year with arrows, then a 4 × 3 grid of months.
struct MonthPicker: View {
    /// Month currently shown on the grid.
    var shownMonth: Date
    @Binding var year: Int
    var onPick: (Int, Int) -> Void
    var onClose: () -> Void

    @Environment(\.clock) private var clock
    @Environment(\.colorScheme) private var colorScheme

    /// Years the picker steps through (`MonthPickerModel.years`).
    static let years = MonthPickerModel.years

    /// Month buttons: Text 15 semibold (scales like callout; the picker caps at .xLarge).
    static let monthStyle = CalTextStyle(.text, size: 15, weight: .semibold, lineHeight: 20, relativeTo: .callout)

    var body: some View {
        let picker = MonthPickerModel(shownMonth: shownMonth, year: year, clock: clock)
        let copy = CalendarCopy(locale: clock.locale)

        VStack(spacing: 4) {
            HStack {
                Button { year = MonthPickerModel.step(year, by: -1) } label: {
                    CalIcon(.back, size: 22).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.calPress)
                .disabled(!picker.canGoBack)
                .accessibilityLabel(Text(verbatim: copy.previousYear))
                Spacer()
                Text(verbatim: picker.yearText)
                    .calFont(.bodyStrong)
                    .foregroundStyle(CalColor.text)
                    .contentTransition(.numericText(value: Double(year)))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { year = MonthPickerModel.step(year, by: 1) } label: {
                    CalIcon(.fwd, size: 22).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.calPress)
                .disabled(!picker.canGoForward)
                .accessibilityLabel(Text(verbatim: copy.nextYear))
            }
            .foregroundStyle(CalColor.text2)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(picker.months) { month in
                    let isOn = month.isOn
                    let isNow = month.isNow
                    Button { onPick(year, month.number) } label: {
                        Text(verbatim: month.name)
                            .calFont(Self.monthStyle)
                            .foregroundStyle(isOn ? CalColor.text : CalColor.text2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(isOn ? CalColor.bg4 : .clear))
                            .overlay(alignment: .bottom) {
                                if isNow {
                                    Circle().fill(CalColor.sun).frame(width: 4, height: 4).padding(.bottom, 6)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.calPress)
                    .accessibilityLabel(Text(verbatim: month.spoken))
                    .accessibilityAddTraits(isOn ? [.isSelected] : [])
                }
            }
        }
        .padding(EdgeInsets(top: 8, leading: 12, bottom: 14, trailing: 12))
        .modifier(CalendarGlass(
            shape: RoundedRectangle(cornerRadius: CalRadius.card, style: .continuous),
            glass: .regular.tint(CalendarSurface.glass.opacity(0.72))
        ))
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.45 : 0.14), radius: 20, y: 18)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
        .onKeyPress(.escape) { onClose(); return .handled }
        .animation(.snappy(duration: 0.2), value: year)
    }
}
