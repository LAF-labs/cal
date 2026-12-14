import SwiftUI
import CalCore
import CalDesign

/// All day / Set a time switch, the centred Starts – duration – Ends fields and the 5-minute wheel.
struct TimePanel: View {
    @Bindable var model: EditorModel

    private var d: EditorDraft { model.form }
    private var f: CalFormatter { model.clock.format }
    private var showsFields: Bool { d.isTask ? d.taskTime != nil : !d.isAllDay }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(d.isTask ? L.setATime : L.allDay)
                    .editorFont(.title)
                    .foregroundStyle(CalColor.text)
                Spacer()
                EditorSwitch(title: d.isTask ? L.setATime : L.allDay, isOn: Binding(
                    get: { d.isTask ? d.taskTime != nil : d.isAllDay },
                    set: { on in
                        withAnimation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.26)) {
                            if model.draft.isTask { model.draft.setHasTime(on, clock: model.clock) }
                            else { model.draft.setAllDay(on, prefs: model.prefs) }
                        }
                    }))
            }
            .padding(.leading, 2)
            .frame(minHeight: 44)
            .padding(.top, 20)

            if showsFields {
                fields.padding(.top, 16)
                TimeWheel(minutes: wheelValue, hour24: model.clock.hour24,
                          amSymbol: model.clock.calendar.amSymbol, pmSymbol: model.clock.calendar.pmSymbol,
                          ampmFirst: TimeWheel.ampmFirst(model.clock.locale))
                    .padding(.top, 12)
                    .id(model.timeField)
            }
        }
    }

    // MARK: Fields

    @ViewBuilder private var fields: some View {
        if d.isTask {
            TimeField(caption: L.at, value: f.time(minutes: d.taskTime ?? 0), isOn: true, nextDay: false) {}
        } else {
            HStack(spacing: 10) {
                TimeField(caption: L.starts, value: f.time(minutes: d.start), isOn: model.timeField == .start, nextDay: false) {
                    model.timeField = .start
                }
                DurationMark(text: f.durationShort(TimeInterval(d.length * 60)))
                TimeField(caption: L.ends, value: f.time(minutes: d.end), isOn: model.timeField == .end, nextDay: d.endsNextDay) {
                    model.timeField = .end
                }
            }
        }
    }

    private var wheelValue: Binding<Int> {
        Binding(
            get: {
                if model.form.isTask { return model.form.taskTime ?? 0 }
                return EditorDraft.wrap(model.timeField == .end ? model.form.end : model.form.start)
            },
            set: { v in
                if model.draft.isTask { model.draft.taskTime = v }
                else if model.timeField == .end { model.draft.setEnd(v) }
                else { model.draft.setStart(v) }
            })
    }
}

/// One 72 pt time field: caption over a big tabular time. The active one has a sun ring.
struct TimeField: View {
    var caption: String
    var value: String
    var isOn: Bool
    var nextDay: Bool
    var action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(caption)
                    .editorFont(CalTextStyle(.text, size: 13, weight: .medium, lineHeight: 17), maxScale: 1.4)
                    .foregroundStyle(CalColor.text3)
                Text(value)
                    .editorFont(.timeField, maxScale: 1.3)
                    .foregroundStyle(CalColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .contentTransition(.numericText())
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(EditorFill.raised))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(CalColor.sun, lineWidth: 1.5)
                    .opacity(isOn ? 1 : 0)
            }
            .overlay(alignment: .topTrailing) {
                if nextDay {
                    Text(L.plusOneDay)
                        .editorFont(.badge, maxScale: 1.3)
                        .foregroundStyle(CalColor.late)
                        .padding(.horizontal, 7)
                        .background(Capsule().fill(CalColor.mix(CalColor.coral, 0.18, over: CalColor.bg)))
                        .offset(x: -12, y: -9)
                        .transition(EditorMotion.badge(reduceMotion))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(EditorPressStyle(scale: 0.98))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
        .accessibilityValue(nextDay ? "\(value), \(L.plusOneDay)" : value)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// Tick · "1h" · tick between Starts and Ends.
struct DurationMark: View {
    var text: String
    var body: some View {
        VStack(spacing: 4) {
            Capsule().fill(CalColor.bg4).frame(width: 1.5, height: 12)
            Text(text)
                .editorFont(.duration, maxScale: 1.3)
                .foregroundStyle(CalColor.text3)
                .fixedSize()
                .contentTransition(.numericText())
            Capsule().fill(CalColor.bg4).frame(width: 1.5, height: 12)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Wheel

/// Hours : minutes (5-minute steps) [AM/PM], 210 pt tall, 42 pt rows, a #2C2C30 band behind
/// the current row, fading at the top and bottom. Drawn by hand (not UIPickerView) so the
/// numbers can be big; drags snap with momentum; VoiceOver adjusts each column.
struct TimeWheel: View {
    @Binding var minutes: Int
    var hour24: Bool
    var amSymbol: String
    var pmSymbol: String
    /// 오전/오후 before the hour, as Korean (and Japanese, Chinese) write it.
    var ampmFirst = false

    static let row: CGFloat = 42

    private static var ampmFirstByLocale: [String: Bool] = [:]

    static func ampmFirst(_ locale: Locale) -> Bool {
        if let known = ampmFirstByLocale[locale.identifier] { return known }
        let pattern = DateFormatter.dateFormat(fromTemplate: "hmma", options: 0, locale: locale) ?? "h:mm a"
        let first = pattern.trimmingCharacters(in: .whitespaces).hasPrefix("a")
        ampmFirstByLocale[locale.identifier] = first
        return first
    }
    static let height: CGFloat = 210

    private var hour: Int { minutes / 60 }
    private var minute: Int { minutes % 60 }

    var body: some View {
        GeometryReader { g in
            // Columns as in the prototype: hours 1fr · colon 28 · minutes 1fr · [AM/PM 0.8fr], 10 apart.
            let gaps: CGFloat = hour24 ? 20 : 30
            let unit = (g.size.width - 28 - gaps) / (hour24 ? 2 : 2.8)
            if !hour24 && ampmFirst {
                // 오후 2 : 30 — one centred group, read left to right.
                let w = unit * 0.7
                HStack(spacing: 10) {
                    ampmColumn.frame(width: w)
                    WheelColumn(values: hourLabels, index: hourIndex, alignment: .trailing, label: L.hour)
                        .frame(width: w)
                    colon
                    WheelColumn(values: minuteLabels, index: minuteIndex, alignment: .leading, label: L.minute)
                        .frame(width: w)
                }
                .frame(maxWidth: .infinity)
            } else {
                HStack(spacing: 10) {
                    WheelColumn(values: hourLabels, index: hourIndex, alignment: .trailing, label: L.hour)
                        .frame(width: unit)
                    colon
                    WheelColumn(values: minuteLabels, index: minuteIndex, alignment: .leading, label: L.minute)
                        .frame(width: unit)
                    if !hour24 { ampmColumn.frame(width: unit * 0.8) }
                }
            }
        }
        .frame(height: Self.height)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(EditorFill.raised)
                .frame(height: Self.row)
        }
        .mask {
            LinearGradient(stops: [
                .init(color: .clear, location: 0), .init(color: .black, location: 0.3),
                .init(color: .black, location: 0.7), .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
    }

    private var colon: some View {
        Text(verbatim: ":")
            .editorFont(.wheel, maxScale: 1.2)
            .foregroundStyle(CalColor.text)
            .frame(width: 28)
            .accessibilityHidden(true)
    }

    private static let hourLabels24: [String] = (0..<24).map(String.init)
    private static let hourLabels12: [String] = (0..<12).map { String($0 == 0 ? 12 : $0) }
    /// The 5-minute rows, plus the real minute when it is off the grid (an EventKit event at 9:58),
    /// so the wheel agrees with the field. The extra row goes once the wheel moves to a grid minute.
    static func minuteValues(for minute: Int) -> [Int] { EditorTimeWheel.minuteValues(for: minute) }
    private var minuteValues: [Int] { Self.minuteValues(for: minute) }
    private var minuteLabels: [String] { minuteValues.map { String(format: "%02d", $0) } }

    private var ampmColumn: some View {
        WheelColumn(values: [amSymbol, pmSymbol], index: ampmIndex, alignment: ampmFirst ? .trailing : .leading,
                    label: L.amPM, style: CalTextStyle(.text, size: 20, weight: .semibold, lineHeight: 42))
    }

    private var hourLabels: [String] {
        hour24 ? Self.hourLabels24 : Self.hourLabels12
    }

    private var hourIndex: Binding<Int> {
        Binding(get: { hour24 ? hour : hour % 12 },
                set: { i in minutes = (hour24 ? i : i + (hour >= 12 ? 12 : 0)) * 60 + minute })
    }

    private var minuteIndex: Binding<Int> {
        let values = minuteValues
        return Binding(get: { values.firstIndex(of: minute) ?? 0 },
                       set: { i in minutes = hour * 60 + values[min(max(0, i), values.count - 1)] })
    }

    private var ampmIndex: Binding<Int> {
        Binding(get: { hour >= 12 ? 1 : 0 },
                set: { i in minutes = (hour % 12 + (i == 1 ? 12 : 0)) * 60 + minute })
    }
}

/// One wheel column. Tap a row to jump to it; drag with momentum; snaps to rows.
struct WheelColumn: View {
    var values: [String]
    @Binding var index: Int
    var alignment: Alignment
    var label: String
    var style: CalTextStyle = .wheel

    @State private var drag: CGFloat = 0
    @State private var dragging = false
    @Environment(\.prefsStore) private var prefsStore

    private let row = TimeWheel.row
    private var top: CGFloat { (TimeWheel.height - row) / 2 }

    /// Row under the band while dragging (for colour and haptics).
    private var liveIndex: Int {
        min(values.count - 1, max(0, index - Int((drag / row).rounded())))
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(values.indices, id: \.self) { i in
                Text(values[i])
                    .foregroundStyle(i == liveIndex ? CalColor.text : CalColor.text3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: alignment)
                    .frame(height: row)
                    .contentShape(Rectangle())
                    .onTapGesture { settle(i) }
            }
        }
        // One font for the column (not one modifier per row: the column re-renders on every drag frame).
        .editorFont(style, maxScale: 1.2, padded: false)
        .offset(y: top - CGFloat(index) * row + drag)
        .frame(height: TimeWheel.height, alignment: .top)
        .clipped()
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 3)
                .onChanged { v in
                    dragging = true
                    drag = rubberBand(v.translation.height)
                }
                .onEnded { v in
                    dragging = false
                    let projected = v.translation.height + (v.predictedEndTranslation.height - v.translation.height) * 0.6
                    settle(index - Int((projected / row).rounded()))
                }
        )
        .sensoryFeedback(.selection, trigger: liveIndex) { _, _ in prefsStore.prefs.haptics }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(values[min(max(0, index), values.count - 1)])
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: settle(index + 1)
            case .decrement: settle(index - 1)
            @unknown default: break
            }
        }
    }

    private func settle(_ target: Int) {
        let t = min(values.count - 1, max(0, target))
        let travelled = drag + CGFloat(index - t) * row
        var jump = Transaction()
        jump.disablesAnimations = true
        withTransaction(jump) {
            index = t
            drag = travelled
        }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { drag = 0 }
    }

    /// Past the first / last row the column resists like a scroll view.
    private func rubberBand(_ y: CGFloat) -> CGFloat {
        let minY = -CGFloat(values.count - 1 - index) * row
        let maxY = CGFloat(index) * row
        if y > maxY { return maxY + (y - maxY) * 0.3 }
        if y < minY { return minY + (y - minY) * 0.3 }
        return y
    }
}
