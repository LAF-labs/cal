import SwiftUI
import CalCore
import CalDesign

/// Today's schedule (`TodaySchedule`): all-day chips above a vertical timeline of capsules.
struct ScheduleCard: View {
    let schedule: TodaySchedule
    /// Minutes since the start of the day.
    let nowMinute: Double
    let copy: TodayCopy
    let colorFor: (CalCategory.ID) -> Color
    let onOpen: (CalEvent) -> Void

    @Environment(\.todayScale) private var scale

    var body: some View {
        let layout = schedule.timeline
        VStack(alignment: .leading, spacing: 0) {
            if !schedule.chips.isEmpty {
                ChipFlow(spacing: 8) {
                    ForEach(schedule.chips) { chip in
                        Button { onOpen(chip.event) } label: {
                            Chip(chip.event.title, dot: colorFor(chip.event.categoryID), style: .solid)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.calPress)
                        .accessibilityLabel(chip.spokenLabel)
                        .accessibilityHint(chip.hint)
                    }
                }
                .padding(.top, -4)
                .padding(.bottom, layout == nil ? 4 : 10)
            }
            if let layout {
                TimelineThread(layout: layout, nowMinute: nowMinute, copy: copy, colorFor: colorFor, onOpen: onOpen)
            } else if let empty = schedule.emptyText {
                Text(empty)
                    .calFont(.body)
                    .foregroundStyle(CalColor.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
            }
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }
}

// MARK: - Timeline

struct TimelineThread: View {
    let layout: TimelineLayout
    let nowMinute: Double
    let copy: TodayCopy
    let colorFor: (CalCategory.ID) -> Color
    let onOpen: (CalEvent) -> Void

    @Environment(\.todayScale) private var scale

    /// Capsule column: 2.5 pt margin + 35 pt capsule + 16 pt gap before the text.
    static let textLeading: CGFloat = 53.5

    var body: some View {
        let k = scale.time
        let nowY = layout.y(at: nowMinute) * k
        let height = layout.height * k
        ZStack(alignment: .topLeading) {
            rail(height: height, nowY: nowY)
            ForEach(layout.items.filter { !$0.isCollapsed }) { item in
                let phase = EventPhase(start: item.start, end: item.end, now: nowMinute)
                Button { onOpen(item.event) } label: {
                    CategoryCap(icon: item.event.resolvedIconName, color: colorFor(item.event.categoryID),
                                width: 35, height: item.height * k, state: phase.capState)
                        .contentShape(Rectangle())
                }
                .buttonStyle(CalPressStyle(scale: 0.97))
                .accessibilityHidden(true) // the text beside it is the accessible element
                .padding(.leading, 2.5 + CGFloat(item.lane) * TimelineLayout.laneStep)
                .offset(y: item.top * k)
            }
            // A cluster wider than three lanes: "+N" in the third lane for the capsules not drawn
            // (their text, beside, is still there and tappable).
            ForEach(layout.overflows) { overflow in
                Text(verbatim: "+\(overflow.count)")
                    .calFont(.metaStrong)
                    .foregroundStyle(CalColor.text2)
                    .frame(width: 35, height: 35)
                    .background(Capsule().fill(CalColor.bg4))
                    .padding(.leading, 2.5 + CGFloat(TimelineLayout.maxLanes - 1) * TimelineLayout.laneStep)
                    .offset(y: overflow.top * k)
                    .accessibilityHidden(true)
            }
            TimelineTextLayout {
                ForEach(layout.items) { item in
                    EventText(item: item, nowMinute: nowMinute, capHeight: item.height * k, copy: copy) {
                        onOpen(item.event)
                    }
                    .layoutValue(key: EventTopKey.self, value: item.top * k)
                    .layoutValue(key: EventClusterKey.self, value: item.cluster)
                    .layoutValue(key: EventLeadingKey.self,
                                 value: Self.textLeading + CGFloat(item.clusterLanes - 1) * TimelineLayout.laneStep)
                }
            }
            if layout.showsNowLine(at: nowMinute) {
                NowLine()
                    .offset(x: -10, y: nowY - 1)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
    }

    /// Rail above now: text3 over the card, ≈ #4A4A50 in dark (the prototype's), a mid grey in light.
    static let railPast = CalColor.mix(CalColor.text3, 0.41)
    /// Rail below now: ≈ #303034 in dark, a faint grey on the white card in light.
    static let railAhead = CalColor.mix(CalColor.text3, 0.16)

    /// The 2 pt thread behind the capsules: lighter above now, darker below.
    private func rail(height: CGFloat, nowY: CGFloat) -> some View {
        let inset: CGFloat = 17.5 * scale.time / TimelineLayout.baseScale
        let length = max(0, height - inset * 2)
        let split = min(1, max(0, (nowY - inset) / max(1, length)))
        return RoundedRectangle(cornerRadius: 1)
            .fill(LinearGradient(stops: [
                .init(color: Self.railPast, location: 0),
                .init(color: Self.railPast, location: split),
                .init(color: Self.railAhead, location: split),
                .init(color: Self.railAhead, location: 1),
            ], startPoint: .top, endPoint: .bottom))
            .frame(width: 2, height: length)
            .offset(x: 19, y: inset)
            .accessibilityHidden(true)
    }
}

extension EventPhase {
    var capState: CategoryCap.State {
        switch self {
        case .done: .done
        case .now(let progress, _): .now(progress: (progress * 100).rounded() / 100)
        case .upcoming: .idle
        }
    }
}

// MARK: - Text column

nonisolated private struct EventTopKey: LayoutValueKey { static let defaultValue: CGFloat = 0 }
nonisolated private struct EventLeadingKey: LayoutValueKey { static let defaultValue: CGFloat = 0 }
nonisolated private struct EventClusterKey: LayoutValueKey { static let defaultValue = 0 }

/// Places each event's text beside its capsule (at the capsule's top). Text of overlapping
/// events starts after the cluster's last lane and stacks downwards instead of colliding;
/// text that outgrows its capsule (large Dynamic Type) pushes the following text down.
struct TimelineTextLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: arrange(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, frame) in arrange(width: bounds.width, subviews: subviews).frames.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                              proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], height: CGFloat) {
        var frames: [CGRect] = []
        var bottom: CGFloat = 0, cluster = -1
        for sub in subviews {
            let leading = sub[EventLeadingKey.self]
            let w = max(0, width - leading)
            let size = sub.sizeThatFits(ProposedViewSize(width: w, height: nil))
            let sameCluster = sub[EventClusterKey.self] == cluster
            let y = max(sub[EventTopKey.self], frames.isEmpty ? 0 : bottom + (sameCluster ? 4 : 0))
            frames.append(CGRect(x: leading, y: y, width: w, height: size.height))
            bottom = y + size.height
            cluster = sub[EventClusterKey.self]
        }
        return (frames, frames.map(\.maxY).max() ?? 0)
    }
}

/// An event's title and time (and the Do not disturb chip) on the timeline (`TodayEventText`).
struct EventText: View {
    let item: TimelineLayout.Item
    let nowMinute: Double
    let capHeight: CGFloat
    let copy: TodayCopy
    let action: () -> Void

    @Environment(\.todayScale) private var scale

    var body: some View {
        let text = TodayEventText(item: item, nowMinute: nowMinute, copy: copy)
        let phase = text.phase
        let isShort = text.isShort && scale.body <= 1.05
        Button(action: action) {
            Group {
                if isShort {
                    // Short events put the time beside the title, unless the line is too narrow.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            title(phase).fixedSize()
                            meta(phase, text.meta)
                        }
                        .padding(.top, 7)
                        stacked(phase, text.meta)
                    }
                } else {
                    stacked(phase, text.meta)
                }
            }
            .padding(.trailing, 4)
            .frame(maxWidth: .infinity, minHeight: min(capHeight, 44), alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(EventPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text.spoken)
        .accessibilityHint(text.hint)
        .accessibilityAddTraits(.isButton)
    }

    /// Title over time. (No "Do not disturb" chip: removed by the owner, 2026-12-14.)
    private func stacked(_ phase: EventPhase, _ metaText: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            title(phase)
            meta(phase, metaText)
        }
        .padding(.top, 9)
    }

    private func title(_ phase: EventPhase) -> some View {
        Text(item.event.title)
            .calFont(.bodyStrong)
            .foregroundStyle(phase == .done ? CalColor.text2 : CalColor.text)
            .lineLimit(scale.titleLines)
            .truncationMode(.tail)
    }

    private func meta(_ phase: EventPhase, _ text: String) -> some View {
        Text(text)
            .calFont(.meta)
            .foregroundStyle(phase == .done ? CalColor.text3 : CalColor.text2)
            .lineLimit(scale.titleLines)
            .fixedSize(horizontal: scale.titleLines == 1, vertical: false)
    }
}

/// `.row:active .tx { opacity: .7 }`: the text dims while pressed, the capsule stays.
private struct EventPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The sun line across the thread at the current time; its dot pulses three times
/// (prototype: 2.6 s ease-out, a 9 pt halo fading from 50 %).
struct NowLine: View {
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1)
                .fill(CalColor.sun)
                .frame(width: 53, height: 2)
            ZStack {
                Circle()
                    .fill(CalColor.sun.opacity(pulse ? 0 : 0.5))
                    .frame(width: pulse ? 26 : 8, height: pulse ? 26 : 8)
                Circle().fill(CalColor.sun).frame(width: 8, height: 8)
            }
            .frame(width: 8, height: 8)
            .offset(x: -3)
        }
        .frame(width: 53, height: 2, alignment: .leading)
        .task {
            guard !reduceMotion else { return }
            for _ in 0..<3 {
                if pulse {
                    pulse = false
                    try? await Task.sleep(for: .milliseconds(30)) // let the reset render first
                }
                withAnimation(.easeOut(duration: 1.82)) { pulse = true }
                try? await Task.sleep(for: .seconds(2.6))
                if Task.isCancelled { return }
            }
        }
    }
}

// MARK: - Chip flow

/// Wraps chips onto as many lines as needed.
struct ChipFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? rows.maxX, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(width: bounds.width, subviews: subviews)
        for (i, frame) in rows.frames.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                              proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], height: CGFloat, maxX: CGFloat) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for sub in subviews {
            var size = sub.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0, x + size.width > width {
                x = 0; y += rowHeight; rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return (frames, y + rowHeight, maxX)
    }
}
