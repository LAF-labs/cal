import Foundation
import CoreGraphics
import CalCore

/// Vertical layout of today's timed events on the schedule card (prototype `timeline()`).
///
/// Capsules are sized by duration at 80 pt per hour. Gaps between events are compressed:
/// up to an hour keeps its true length, anything longer becomes 40 pt + 12 % of the rest.
/// Time covered by events is compressed past three hours (180 min + 12 % of the rest), so an
/// overnight or all-morning event doesn't run to thousands of points. Events that last a day or
/// more, or cover the whole day, aren't on the timeline at all: the card shows them as chips
/// (`spansDay`). Overlapping events move to lanes 1 and 2 (42 pt steps); a cluster that needs
/// more than three lanes keeps two capsule lanes and shows "+N" in the third. Values are unscaled:
/// the view multiplies them by the time scale (0.875 in the prototype, more for large Dynamic Type).
public struct TimelineLayout: Equatable {
    public struct Item: Identifiable, Equatable {
        public let id: String
        public let event: CalEvent
        /// Minutes since the start of the day, clamped to the day.
        public let start: Double
        public let end: Double
        public let top: CGFloat
        public let height: CGFloat
        /// 0, 1 or 2.
        public var lane: Int
        /// In a cluster wider than three lanes: no capsule of its own, counted in the "+N" marker.
        public var isCollapsed = false
        /// Events that overlap each other (directly or through a chain) share a cluster.
        public let cluster: Int
        /// Lanes used by this event's cluster (1…3); the text column starts after them.
        public var clusterLanes: Int
    }

    public static let pointsPerMinute: CGFloat = 80.0 / 60.0
    public static let minimumHeight: CGFloat = 40
    public static let laneStep: CGFloat = 42
    /// The prototype's `--time-scale`.
    public static let baseScale: CGFloat = 0.875

    /// The "+N" marker of a cluster wider than three lanes, in lane 2 at the first collapsed event.
    public struct Overflow: Equatable, Identifiable {
        public let cluster: Int
        public let top: CGFloat
        public let count: Int

        public init(cluster: Int, top: CGFloat, count: Int) {
            self.cluster = cluster
            self.top = top
            self.count = count
        }

        /// A cluster can have more than one "+N" (crowded at 9:00 and again at 14:00).
        public var id: String { "\(cluster)@\(top)" }
    }

    public static let maxLanes = 3
    /// Covered time keeps its true length up to this many minutes.
    public static let fullLengthMinutes: Double = 180

    public let items: [Item]
    public let overflows: [Overflow]
    /// Bottom of the lowest capsule (unscaled).
    public let height: CGFloat
    private let points: [(minute: Double, y: CGFloat)]

    public static func == (a: TimelineLayout, b: TimelineLayout) -> Bool {
        a.items == b.items && a.overflows == b.overflows && a.height == b.height
    }

    /// Nil when there are no timed events. `dayMinutes` is the day's real length (1380 or 1500 on
    /// DST change days), so the last hour of a 25-hour day isn't squashed against midnight.
    public init?(events: [CalEvent], dayStart: Date, dayMinutes: Double = 1440) {
        let clamp = { (m: Double) in min(dayMinutes, max(0, m)) }
        let timed = events.filter { !$0.isAllDay && !Self.spansDay($0, dayStart: dayStart, dayMinutes: dayMinutes) }.map { e -> (CalEvent, Double, Double) in
            let s = clamp(e.start.timeIntervalSince(dayStart) / 60)
            let f = clamp(e.end.timeIntervalSince(dayStart) / 60)
            return (e, s, max(s, f))
        }
        .sorted { ($0.1, $0.2) < ($1.1, $1.2) }
        guard let first = timed.first else { return nil }

        let px = Self.pointsPerMinute
        var pts: [(Double, CGFloat)] = [(first.1, 0)]
        var y: CGFloat = 0
        // The prototype starts from the hour before the first event, which stretches a first
        // event that starts at :30 by half an hour; start from the event itself instead.
        var prevEnd = first.1
        for (_, start, end) in timed {
            if start > prevEnd {
                let gap = start - prevEnd
                y += CGFloat(gap > 60 ? 40 + (gap - 60) * 0.12 : gap) * px
                pts.append((start, y))
                prevEnd = start
            }
            let to = max(end, prevEnd)
            if to > prevEnd {
                let covered = to - prevEnd
                let full = Self.fullLengthMinutes
                y += CGFloat(covered > full ? full + (covered - full) * 0.12 : covered) * px
                pts.append((to, y))
                prevEnd = to
            }
        }
        self.points = pts

        // Lanes and clusters follow the drawn capsules (a short event still occupies its
        // 40 pt minimum), so capsules never cover each other.
        var lanes: [CGFloat] = []
        var items: [Item] = []
        var bottom: CGFloat = 0
        var cluster = -1, clusterBottom = -CGFloat.infinity
        var seenKeys: [String: Int] = [:]
        for (event, start, end) in timed {
            let top = Self.y(at: start, points: pts)
            let height = max(Self.minimumHeight, Self.y(at: end, points: pts) - top)
            if top >= clusterBottom - 0.5 { cluster += 1 }
            clusterBottom = max(clusterBottom, top + height)
            var lane = 0
            while lane < lanes.count, lanes[lane] > top + 0.5 { lane += 1 }
            if lane == lanes.count { lanes.append(top + height) } else { lanes[lane] = top + height }
            // Per occurrence, not per position, so adding an earlier event doesn't re-identify
            // every later capsule (EL-9, TC-2). A repeat of the same occurrence gets a suffix.
            let key = event.occurrenceKey
            let seen = seenKeys[key, default: 0]
            seenKeys[key] = seen + 1
            items.append(Item(id: seen == 0 ? key : "\(key)#\(seen)", event: event, start: start, end: end,
                              top: top, height: height, lane: lane, cluster: cluster, clusterLanes: 1))
            bottom = max(bottom, top + height)
        }
        // Lanes past the third have no capsule. A third-lane event collapses into the "+N" only
        // while a fourth lane is in use beside it: one crowded hour doesn't hide a later event
        // that has the third lane to itself (EL-8).
        var widest: [Int: Int] = [:]
        for item in items { widest[item.cluster] = max(widest[item.cluster] ?? 0, item.lane + 1) }
        let last = Self.maxLanes - 1
        let crowded = items.filter { $0.lane > last }
        func overlaps(_ a: Item, _ b: Item) -> Bool { a.top < b.top + b.height - 0.5 && b.top < a.top + a.height - 0.5 }
        for i in items.indices {
            items[i].clusterLanes = min(widest[items[i].cluster] ?? 1, Self.maxLanes)
            let item = items[i]
            if item.lane > last || (item.lane == last && crowded.contains { $0.cluster == item.cluster && overlaps($0, item) }) {
                items[i].lane = last
                items[i].isCollapsed = true
            }
        }
        // One "+N" per run of collapsed events that overlap each other (in drawn space).
        var overflows: [Overflow] = []
        let collapsed = items.filter(\.isCollapsed).sorted { ($0.cluster, $0.top) < ($1.cluster, $1.top) }
        var run: [Item] = []
        func flush() {
            guard let first = run.first else { return }
            overflows.append(Overflow(cluster: first.cluster, top: run.map(\.top).min() ?? 0, count: run.count))
            run = []
        }
        for item in collapsed {
            if let first = run.first, first.cluster != item.cluster
                || item.top >= run.map({ $0.top + $0.height }).max()! - 0.5 { flush() }
            run.append(item)
        }
        flush()
        self.items = items
        self.overflows = overflows
        self.height = max(bottom, Self.minimumHeight)
    }

    /// A timed event that lasts 24 hours or more, or covers the whole day: shown with the
    /// all-day chips instead of as a day-tall capsule.
    public static func spansDay(_ event: CalEvent, dayStart: Date, dayMinutes: Double = 1440) -> Bool {
        guard !event.isAllDay else { return false }
        let dayEnd = dayStart.addingTimeInterval(dayMinutes * 60)
        return event.duration >= 24 * 3600 || (event.start <= dayStart && event.end >= dayEnd)
    }

    /// Unscaled y of a minute of the day.
    public func y(at minute: Double) -> CGFloat { Self.y(at: minute, points: points) }

    public var firstStart: Double { items.first?.start ?? 0 }
    public var lastEnd: Double { items.map(\.end).max() ?? 0 }

    /// The now line shows only while the day's events are under way.
    public func showsNowLine(at minute: Double) -> Bool { minute > firstStart && minute < lastEnd }

    private static func y(at minute: Double, points: [(minute: Double, y: CGFloat)]) -> CGFloat {
        guard let first = points.first, minute > first.minute else { return 0 }
        for i in 1..<points.count where minute <= points[i].minute {
            let a = points[i - 1], b = points[i]
            return a.y + (b.y - a.y) * CGFloat((minute - a.minute) / max(1, b.minute - a.minute))
        }
        return points.last!.y
    }
}

/// Where an event stands relative to now.
public enum EventPhase: Equatable {
    case done
    /// In progress; `progress` 0…1, `minutesLeft` rounded up.
    case now(progress: Double, minutesLeft: Int)
    case upcoming

    public init(start: Double, end: Double, now: Double) {
        if end <= now {
            self = .done
        } else if start <= now {
            let length = max(1, end - start)
            self = .now(progress: min(1, max(0, (now - start) / length)),
                        minutesLeft: max(1, Int((end - now).rounded(.up))))
        } else {
            self = .upcoming
        }
    }
}
