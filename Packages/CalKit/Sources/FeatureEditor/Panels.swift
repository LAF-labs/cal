import SwiftUI
import CalCore
import CalDesign

// MARK: - Date

/// A big month calendar straight on the sheet: 46 pt days, beads under each day, a sun ring on
/// today, the picked day filled. Tasks get "No date". Swipe sideways or use ‹ › for months.
struct DatePanel: View {
    @Bindable var model: EditorModel

    private var clock: Clock { model.clock }

    var body: some View {
        VStack(spacing: 0) {
            header
            weekdays
            grid
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            // One line, shrinking rather than wrapping: at AX sizes on a 375 pt phone, with "No date"
            // and the arrows beside it, "2026년" used to break into "2026 / 년".
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(clock.format.monthName(model.shownMonth)).foregroundStyle(CalColor.text)
                Text(clock.format.year(model.shownMonth)).foregroundStyle(CalColor.text3)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .layoutPriority(1)
            .editorFont(.title)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if model.form.isTask {
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { model.draft.toggleNoDate(clock: clock) }
                } label: {
                    Text(L.noDate)
                        .editorFont(.metaStrong, maxScale: 1.4)
                        .foregroundStyle(model.form.day == nil ? CalColor.sun : CalColor.text2)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.form.day == nil ? .isSelected : [])
            }
            navButton("back", L.previousMonth, -1)
            navButton("fwd", L.nextMonth, 1)
        }
        .padding(.leading, 2)
        .padding(.trailing, -10)
        .frame(minHeight: 44)
        .padding(.top, 20)
    }

    private func navButton(_ icon: String, _ label: String, _ delta: Int) -> some View {
        Button { withAnimation(.snappy(duration: 0.25)) { model.showMonth(delta) } } label: {
            CalIcon(icon, size: 20).foregroundStyle(CalColor.text2)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(CalPressStyle(scale: 0.9))
        .accessibilityLabel(label)
    }

    private var weekdays: some View {
        HStack(spacing: 0) {
            ForEach(Array(clock.orderedWeekdaySymbols(.veryShort).enumerated()), id: \.offset) { _, s in
                Text(s).editorFont(.weekday, maxScale: 1.3).foregroundStyle(CalColor.text3)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
        .padding(.horizontal, -6)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private var grid: some View {
        let cells = clock.monthGrid(model.shownMonth)
        let rows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        let beads = monthBeads(cells.map(\.day))
        let today = clock.today
        let picked = model.form.day
        // Spoken day names in the sheet's locale, calendar and time zone (not the environment's).
        let spoken = Date.FormatStyle(locale: clock.locale, calendar: clock.calendar, timeZone: clock.calendar.timeZone)
            .weekday(.wide).day().month(.wide)
        // Cells keep their place (row, column) from month to month: turning the month updates
        // 42 cells in place instead of building a new grid.
        return VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(rows[r].indices, id: \.self) { c in
                        let cell = rows[r][c]
                        Group {
                            if cell.isInMonth {
                                DayCell(day: cell.day, number: String(clock.calendar.component(.day, from: cell.day)),
                                        label: cell.day.formatted(spoken),
                                        isToday: cell.day == today, isOn: picked == cell.day, isPast: cell.day < today,
                                        beads: beads[cell.day] ?? []) { day in
                                    withAnimation(.easeOut(duration: 0.2)) { model.draft.setDay(day, clock: clock) }
                                }
                                .equatable()
                            } else {
                                Color.clear
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                    }
                }
            }
        }
        .padding(.horizontal, -6)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 24).onEnded { v in
            guard abs(v.translation.width) > abs(v.translation.height) * 1.5, abs(v.translation.width) > 40 else { return }
            withAnimation(.snappy(duration: 0.25)) { model.showMonth(v.translation.width < 0 ? 1 : -1) }
        })
    }

    /// Up to three timed-event beads per shown day, from one store query for the whole grid
    /// (not one per day cell).
    private func monthBeads(_ days: [Date]) -> [Date: [BeadMark]] {
        var colors: [CalCategory.ID: Color] = [:]
        return model.monthEvents(days).mapValues { events in
            events.map { e in
                let color = colors[e.categoryID] ?? model.store.category(for: e.categoryID).color
                colors[e.categoryID] = color
                return .event(e, color: color, scale: .mini)
            }
        }
    }
}

/// One day of the month grid. Plain values in, so picking a day re-renders only the two cells
/// that changed (`.equatable()` skips the rest).
private struct DayCell: View, Equatable {
    var day: Date
    /// Day of the month (Western digits, as in the rest of the app).
    var number: String
    /// VoiceOver name of the day, formatted with the clock.
    var label: String
    var isToday: Bool
    var isOn: Bool
    var isPast: Bool
    var beads: [BeadMark]
    var onPick: (Date) -> Void

    static func == (a: DayCell, b: DayCell) -> Bool {
        a.day == b.day && a.number == b.number && a.label == b.label && a.isToday == b.isToday && a.isOn == b.isOn
            && a.isPast == b.isPast && a.beads == b.beads
    }

    var body: some View {
        Button { onPick(day) } label: {
            VStack(spacing: 2) {
                Text(verbatim: number)
                    .editorFont(.dayNumber, maxScale: 1.25)
                    .contentTransition(.opacity)
                    .foregroundStyle(isPast && !isOn ? CalColor.text3 : CalColor.text)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(isOn ? EditorFill.day : .clear))
                    .overlay { if isToday { Circle().strokeBorder(CalColor.sun, lineWidth: 1.5) } }
                BeadRow(beads, scale: .mini)
                    .opacity(0.6)
                    .frame(height: 5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(CalPressStyle(scale: 0.92))
        .accessibilityLabel(label)
        .accessibilityValue(isToday ? L.today : "")
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Category + icon

/// Four categories 2×2; events also get an Icon row under them that opens the icon sheet
/// (a dedicated large sheet over this one; the draft and this panel stay as they are).
struct CategoryPanel: View {
    @Bindable var model: EditorModel

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(model.categories) { c in categoryButton(c) }
            }
            .padding(.top, 22)
            if !model.form.isTask {
                iconRow.padding(.top, 8)
            }
        }
    }

    private func categoryButton(_ c: CalCategory) -> some View {
        let on = model.form.categoryID == c.id
        return Button {
            withAnimation(.easeOut(duration: 0.2)) { model.draft.setCategory(c.id) }
            if model.draft.isTask { model.closePanelSoon(.category) }
        } label: {
            HStack(spacing: 10) {
                Circle().fill(c.color).frame(width: 10, height: 10)
                Text(c.localizedName(locale: model.clock.locale))
                    .editorFont(.bodyStrong, maxScale: 1.5)
                    .foregroundStyle(CalColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 52)
            .background(Capsule().fill(on ? CalColor.bg4 : EditorFill.raised))
            .overlay { Capsule().strokeBorder(c.color, lineWidth: 1.5).opacity(on ? 1 : 0) }
            .contentShape(Capsule())
        }
        .buttonStyle(CalPressStyle())
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// "(icon) Icon ········ Auto ›": the current icon in its tinted circle; the value is Auto (sun)
    /// or the picked icon's name.
    private var iconRow: some View {
        let color = model.category.color
        let current = model.draft.resolvedIcon
        let isAuto = model.form.iconIsAuto
        return Button {
            model.isIconSheetOpen = true
        } label: {
            HStack(spacing: 12) {
                CalIcon(current, size: 18, stroke: 1.8)
                    .foregroundStyle(color)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(EditorFill.tint(color)))
                    .contentTransition(.opacity)
                Text(L.icon)
                    .editorFont(.bodyStrong, maxScale: 1.5)
                    .foregroundStyle(CalColor.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(isAuto ? L.auto : IconCatalog.name(current))
                    .editorFont(.metaStrong, maxScale: 1.4)
                    .foregroundStyle(isAuto ? CalColor.sun : CalColor.text2)
                    .lineLimit(1)
                CalIcon("fwd", size: 16, stroke: 1.8)
                    .foregroundStyle(CalColor.text3)
            }
            .padding(.leading, 8)
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Capsule().fill(EditorFill.raised))
            .contentShape(Capsule())
        }
        .buttonStyle(CalPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.icon)
        .accessibilityValue(isAuto ? L.autoIcon(IconCatalog.name(current)) : IconCatalog.name(current))
        .accessibilityHint(L.opensIconSheet)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Alert

struct AlertPanel: View {
    @Bindable var model: EditorModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FlowLayout(spacing: 8) {
                ForEach(model.alertOptions, id: \.self) { option in
                    let on = model.form.alert == option
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { model.draft.alert = option }
                        model.closePanelSoon(.alert)
                    } label: {
                        Text(model.alertOptionLabel(option))
                            .editorFont(.option, maxScale: 1.6)
                            .foregroundStyle(on ? CalColor.text : CalColor.text2)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(on ? CalColor.bg4 : EditorFill.raised))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(CalPressStyle())
                    .disabled(model.form.isTask && model.form.taskTime == nil && option != nil)
                    .accessibilityLabel(model.alertLabel(option))
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(.top, 22)
            if model.showsNotificationsOff { NotificationsOffNote() }
            if let note = model.alertNote {
                Text(note)
                    .editorFont(.meta)
                    .foregroundStyle(CalColor.text3)
                    .padding(.top, 12)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Day track well

/// Shown when no panel is open, for timed events: a mini 8:00–20:00 track with the day's other
/// events and this one glowing. No sentence (the owner removed the "Fits nicely after …" hint);
/// the chips above say when it is, so the track is decoration for VoiceOver.
struct DayTrackWell: View {
    @Bindable var model: EditorModel

    var body: some View {
        if let t = model.dayTrack {
            VStack(alignment: .leading, spacing: 0) {
                track(t.bars, t.range)
                axis(t.range).padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: 14, leading: 18, bottom: 14, trailing: 18))
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(EditorFill.well))
            .padding(.top, 22)
            .accessibilityHidden(true)
        }
    }

    private func track(_ bars: [EditorModel.TrackBar], _ range: ClosedRange<Int>) -> some View {
        // Colours resolved here, not in the ForEach items (BUILD_PLAN rule 8: items read only values).
        let colors = Dictionary(bars.map { ($0.categoryID, model.store.category(for: $0.categoryID).color) },
                                uniquingKeysWith: { a, _ in a })
        // Overlapping the day's other events: the new bar drops to a second line (board 15).
        let second = EditorModel.DayTrack(bars: bars, range: range).freshOverlaps
        return GeometryReader { g in
            let w = g.size.width
            let span = CGFloat(range.upperBound - range.lowerBound)
            let x = { (m: Int) -> CGFloat in min(w, max(0, CGFloat(m - range.lowerBound) / span * w)) }
            ZStack(alignment: .topLeading) {
                Capsule().fill(CalColor.bg2).frame(width: w, height: 2).offset(y: 12)
                if second {
                    Capsule().fill(CalColor.bg2).frame(width: w, height: 2).offset(y: 12 + Self.lineGap)
                        .transition(.opacity)
                }
                ForEach(bars) { b in
                    let color = colors[b.categoryID] ?? CalColor.text3
                    let width = max(w * 0.015, x(b.end) - x(b.start))
                    Capsule()
                        .fill(color)
                        .frame(width: width, height: 10)
                        .background {
                            Capsule().fill(CalColor.bg).padding(-3)
                        }
                        .overlay {
                            if b.isFresh {
                                Capsule().strokeBorder(CalColor.mix(color, 0.45, over: CalColor.bg), lineWidth: 2).padding(-5)
                            }
                        }
                        .shadow(color: b.isFresh ? color.opacity(0.55) : .clear, radius: 9)
                        .offset(x: x(b.start), y: 8 + (b.isFresh && second ? Self.lineGap : 0))
                        .zIndex(b.isFresh ? 1 : 0)
                }
            }
        }
        .frame(height: 26 + (second ? Self.lineGap : 0))
        .animation(.timingCurve(0.22, 0.78, 0.19, 1, duration: 0.3), value: bars)
    }

    /// The second line sits this far under the first.
    static let lineGap: CGFloat = 18

    private func axis(_ range: ClosedRange<Int>) -> some View {
        let f = model.clock.format
        let mid = (range.lowerBound + range.upperBound) / 2 / 60 * 60
        return HStack {
            Text(f.time(minutes: range.lowerBound))
            Spacer()
            Text(f.time(minutes: mid))
            Spacer()
            Text(f.time(minutes: range.upperBound == 1440 ? 1439 : range.upperBound))
        }
        .editorFont(.meta, maxScale: 1.3)
        .foregroundStyle(CalColor.text3)
    }
}

// MARK: - Flow layout

/// Left-aligned wrapping row (alert options).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                // Never wider than the row (a long chip at large text truncates instead of spilling).
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].items.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row())
            }
            var r = rows[rows.count - 1]
            r.width = r.items.isEmpty ? size.width : r.width + spacing + size.width
            r.height = max(r.height, size.height)
            r.items.append(i)
            rows[rows.count - 1] = r
        }
        return rows
    }
}

/// Alert panel hint when Cal's notifications are denied: the alert is kept but can't arrive.
struct NotificationsOffNote: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "bell.slash")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(CalColor.danger)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(L.notificationsOff)
                    .editorFont(.meta)
                    .foregroundStyle(CalColor.text2)
                    .fixedSize(horizontal: false, vertical: true)
                Button(L.turnOnInSettings) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .editorFont(.meta)
                .fontWeight(.semibold)
                .foregroundStyle(CalColor.text)
                .buttonStyle(.plain)
                .frame(minHeight: 32, alignment: .leading)
                .contentShape(Rectangle())
            }
        }
        .padding(.top, 12)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Repeat

/// How often an event repeats, then (once it does) how the repeat ends: never, on a last day,
/// or after a number of times. Picks apply at once; the panel stays open for the end rule.
struct RepeatPanel: View {
    @Bindable var model: EditorModel
    @Environment(\.editorStaticRender) private var staticRender

    var body: some View {
        let rule = model.form.recurrence
        VStack(alignment: .leading, spacing: 0) {
            FlowLayout(spacing: 8) {
                ForEach(EditorModel.repeatOptions, id: \.self) { option in
                    OptionPill(title: model.repeatOptionLabel(option), on: rule?.frequency == option) {
                        withAnimation(.easeOut(duration: 0.2)) { model.draft.setRepeat(option) }
                        if option == nil { model.closePanelSoon(.recurrence) }
                    }
                }
            }
            .padding(.top, 22)
            if let rule {
                Text(L.repeatEnds)
                    .editorFont(.meta)
                    .foregroundStyle(CalColor.text3)
                    .padding(.top, 18)
                    .accessibilityAddTraits(.isHeader)
                FlowLayout(spacing: 8) {
                    OptionPill(title: L.repeatNoEnd, on: rule.end == .never) { setEnd(.never) }
                    OptionPill(title: L.repeatOnDate, on: rule.end.isOnDate) {
                        setEnd(.on(model.form.defaultRepeatEndDay(clock: model.clock)))
                    }
                    OptionPill(title: L.repeatAfterCount, on: rule.end.count != nil) {
                        setEnd(.afterOccurrences(EditorDraft.defaultRepeatCount))
                    }
                }
                .padding(.top, 10)
                switch rule.end {
                case .on(let day): lastDayRow(day)
                case .afterOccurrences(let n): countRow(n)
                case .never: EmptyView()
                }
            }
        }
    }

    private func setEnd(_ end: RecurrenceEnd) {
        guard model.form.recurrence?.end.kind != end.kind else { return }
        withAnimation(.easeOut(duration: 0.2)) { model.draft.setRepeatEnd(end, clock: model.clock) }
    }

    private func lastDayRow(_ day: Date) -> some View {
        HStack {
            Text(L.repeatLastDay)
                .editorFont(.option)
                .foregroundStyle(CalColor.text2)
            Spacer(minLength: 8)
            if staticRender {
                Text(model.clock.format.shortDate(day, today: model.clock.today))
                    .editorFont(.option)
                    .foregroundStyle(CalColor.text)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(Capsule().fill(EditorFill.on))
            } else {
                DatePicker(L.repeatLastDay, selection: Binding(
                    get: { day },
                    set: { model.draft.setRepeatEnd(.on($0), clock: model.clock) }
                ), in: (model.form.day ?? model.clock.today)..., displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.locale, model.clock.locale)
                .environment(\.calendar, model.clock.calendar)
                .environment(\.timeZone, model.clock.calendar.timeZone)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(minHeight: 52)
        .background(Capsule().fill(EditorFill.raised))
        .padding(.top, 12)
    }

    private func countRow(_ n: Int) -> some View {
        HStack(spacing: 4) {
            Text(L.repeatCount)
                .editorFont(.option)
                .foregroundStyle(CalColor.text2)
                .accessibilityHidden(true)
            Spacer(minLength: 8)
            stepButton("minus", label: L.fewer, enabled: n > 1) { step(n, -1) }
            Text(L.repeatTimes(n))
                .editorFont(.option)
                .monospacedDigit()
                .foregroundStyle(CalColor.text)
                .frame(minWidth: 64)
                .accessibilityLabel(L.repeatCount)
                .accessibilityValue(L.repeatTimes(n))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: step(n, 1)
                    case .decrement: step(n, -1)
                    @unknown default: break
                    }
                }
            stepButton("plus", label: L.more, enabled: n < EditorDraft.maxRepeatCount) { step(n, 1) }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(minHeight: 52)
        .background(Capsule().fill(EditorFill.raised))
        .padding(.top, 12)
    }

    private func step(_ n: Int, _ delta: Int) {
        model.draft.setRepeatEnd(.afterOccurrences(n + delta), clock: model.clock)
        CalHaptics.tap(enabled: model.prefs.haptics)
    }

    private func stepButton(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(enabled ? CalColor.text : CalColor.text3)
                .frame(width: 40, height: 40)
                .background(Circle().fill(EditorFill.on))
                .contentShape(Circle())
        }
        .buttonStyle(CalPressStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// One choice in a panel's row of options (repeat): filled when picked.
struct OptionPill: View {
    var title: String
    var on: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .editorFont(.option, maxScale: 1.6)
                .lineLimit(1)
                .foregroundStyle(on ? CalColor.text : CalColor.text2)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Capsule().fill(on ? CalColor.bg4 : EditorFill.raised))
                .contentShape(Capsule())
        }
        .buttonStyle(CalPressStyle())
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

extension RecurrenceEnd {
    enum Kind { case never, onDate, count }
    var kind: Kind {
        switch self {
        case .never: .never
        case .on: .onDate
        case .afterOccurrences: .count
        }
    }
    var isOnDate: Bool { kind == .onDate }
    var count: Int? { if case .afterOccurrences(let n) = self { n } else { nil } }
}
