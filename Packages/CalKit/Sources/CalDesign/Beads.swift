import SwiftUI
import CalCore

/// A coloured capsule standing for one event (length ∝ duration).
public struct Bead: View {
    public var color: Color
    public var length: CGFloat
    public var thickness: CGFloat

    public init(color: Color, length: CGFloat = 5, thickness: CGFloat = 5) {
        self.color = color
        self.length = length
        self.thickness = thickness
    }

    public var body: some View {
        Capsule().fill(color).frame(width: max(length, thickness), height: thickness)
    }
}

/// A small ring standing for one task; filled when done.
public struct RingBead: View {
    public var color: Color
    public var isFilled: Bool
    public var diameter: CGFloat
    public var lineWidth: CGFloat

    public init(color: Color, isFilled: Bool = false, diameter: CGFloat = 11, lineWidth: CGFloat = 2) {
        self.color = color
        self.isFilled = isFilled
        self.diameter = diameter
        self.lineWidth = lineWidth
    }

    public var body: some View {
        Circle()
            .fill(isFilled ? color : .clear)
            .strokeBorder(color, lineWidth: lineWidth)
            .frame(width: diameter, height: diameter)
            .animation(.easeOut(duration: 0.25), value: isFilled)
    }
}

/// Bead sizes used across the app. Event length buckets: ≤30 min, ≤60 min, longer.
public enum BeadScale: Sendable {
    /// Under week days and month cells: 5 pt tall, 5/9/14 long, 3 pt apart.
    case mini
    /// Today headline: 10 pt tall, 10/15/26 long, 4 pt apart.
    case headline
    /// Calendar headline: 10 pt tall, 10/18/28 long, 4 pt apart.
    case agenda

    public var thickness: CGFloat { self == .mini ? 5 : 10 }
    public var spacing: CGFloat { self == .mini ? 3 : 4 }

    public func length(minutes: Double) -> CGFloat {
        let bucket = minutes <= 30 ? 0 : minutes <= 60 ? 1 : 2
        switch self {
        case .mini: return [5, 9, 14][bucket]
        case .headline: return [10, 15, 26][bucket]
        case .agenda: return [10, 18, 28][bucket]
        }
    }

    /// All-day events count as one hour.
    public func length(for event: CalEvent) -> CGFloat {
        length(minutes: event.isAllDay ? 60 : event.duration / 60)
    }
}

/// One mark in a `BeadRow`: an event bar or a task ring.
public struct BeadMark: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case bar(length: CGFloat)
        case ring(filled: Bool)
    }

    public var id: String
    public var color: Color
    public var kind: Kind

    public init(id: String, color: Color, kind: Kind) {
        self.id = id
        self.color = color
        self.kind = kind
    }

    public static func event(_ event: CalEvent, color: Color, scale: BeadScale) -> BeadMark {
        BeadMark(id: event.id.uuidString + "\(event.start.timeIntervalSince1970)", color: color,
                 kind: .bar(length: scale.length(for: event)))
    }

    public static func task(_ task: CalTask, color: Color) -> BeadMark {
        BeadMark(id: task.id.uuidString, color: color, kind: .ring(filled: task.isDone))
    }
}

/// A row of beads and rings. Marks keep identity, so inserts/removals animate.
public struct BeadRow: View {
    public var marks: [BeadMark]
    public var scale: BeadScale

    public init(_ marks: [BeadMark], scale: BeadScale = .mini) {
        self.marks = marks
        self.scale = scale
    }

    public var body: some View {
        HStack(spacing: scale.spacing) {
            // A function reference, not a closure: SwiftUI's async renderer may build these items
            // off the main thread during an animation, and a main-actor closure traps there.
            ForEach(marks.map { BeadCell.Model(mark: $0, scale: scale) }, content: BeadCell.make)
        }
        .frame(minWidth: scale.thickness, minHeight: scale.thickness)
        .animation(.spring(duration: 0.36, bounce: 0.15), value: marks)
        .accessibilityHidden(true)
    }
}

/// One bead or ring of a `BeadRow`. `nonisolated` with a plain-data model, so `make` can run on
/// SwiftUI's async renderer (see `SentenceCell`).
nonisolated struct BeadCell: View {
    nonisolated struct Model: Identifiable {
        let mark: BeadMark
        let scale: BeadScale
        var id: String { mark.id }
    }

    let model: Model

    static func make(_ model: Model) -> BeadCell { BeadCell(model: model) }

    @MainActor var body: some View {
        let scale = model.scale
        Group {
            switch model.mark.kind {
            case .bar(let length):
                Bead(color: model.mark.color, length: length, thickness: scale.thickness)
            case .ring(let filled):
                RingBead(color: model.mark.color, isFilled: filled, diameter: scale == .mini ? 6 : 11,
                         lineWidth: scale == .mini ? 1.5 : 2)
            }
        }
        .transition(.scale(scale: 0.6).combined(with: .opacity))
    }
}

#Preview("Beads") {
    VStack(alignment: .leading, spacing: 20) {
        BeadRow([
            BeadMark(id: "a", color: CalColor.coral, kind: .bar(length: 5)),
            BeadMark(id: "b", color: CalColor.blue, kind: .bar(length: 9)),
            BeadMark(id: "c", color: CalColor.blue, kind: .bar(length: 14)),
        ])
        BeadRow([
            BeadMark(id: "a", color: CalColor.coral, kind: .bar(length: 10)),
            BeadMark(id: "b", color: CalColor.blue, kind: .bar(length: 15)),
            BeadMark(id: "c", color: CalColor.blue, kind: .bar(length: 26)),
        ], scale: .headline)
        BeadRow([
            BeadMark(id: "a", color: CalColor.blue, kind: .ring(filled: false)),
            BeadMark(id: "b", color: CalColor.coral, kind: .ring(filled: true)),
            BeadMark(id: "c", color: CalColor.lilac, kind: .ring(filled: false)),
            BeadMark(id: "d", color: CalColor.green, kind: .ring(filled: true)),
        ], scale: .headline)
    }
    .padding(20)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(CalColor.bg)
}
