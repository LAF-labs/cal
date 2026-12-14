import SwiftUI
import CalCore

/// One of the app's line icons (ported from the prototype's SVG sprite), stroked with round
/// caps and joins in the current foreground style.
///
/// Stroke rule from the prototype: one optical stroke (~1.6 pt) at every size. Pass `stroke`
/// to override in points (e.g. 2.0 for the + button, 1.5 for the task-ring check).
///
///     CalIcon("people")                         // 22 pt, 1.6 pt stroke
///     CalIcon(event.resolvedIconName, size: 20)
///     CalIcon(.gear, size: 22).foregroundStyle(CalColor.text)
public struct CalIcon: View {
    public let name: String
    public var size: CGFloat
    public var stroke: CGFloat

    public init(_ name: String, size: CGFloat = 22, stroke: CGFloat = CalIcon.opticalStroke) {
        self.name = name
        self.size = size
        self.stroke = stroke
    }

    public init(_ name: Name, size: CGFloat = 22, stroke: CGFloat = CalIcon.opticalStroke) {
        self.init(name.rawValue, size: size, stroke: stroke)
    }

    /// The prototype's optical stroke width in points.
    public static let opticalStroke: CGFloat = 1.6

    public var body: some View {
        let geometry = IconGeometry.named(name)
        ZStack {
            IconPathShape(path: geometry.stroked)
                .stroke(.foreground, style: StrokeStyle(lineWidth: stroke, lineCap: .round, lineJoin: .round))
            if !geometry.filled.isEmpty {
                IconPathShape(path: geometry.filled).fill(.foreground)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Whether the set has an icon with this name.
    public nonisolated static func exists(_ name: String) -> Bool { source[name] != nil }

    /// Names used by the app chrome. Item icons are plain strings from `IconGuesser`.
    public enum Name: String, CaseIterable, Sendable {
        case sun, sunf, cal, tasks, plus, chev, check, x, clock, bell, gear, back, fwd, trash
        case apple, palette, cloud, shield, chat, moon, people, pulse
    }
}

// MARK: - Geometry

nonisolated enum IconElement: Sendable {
    case path(String)
    case circle(CGFloat, CGFloat, CGFloat, filled: Bool = false)
    case rect(CGFloat, CGFloat, CGFloat, CGFloat, rx: CGFloat)
}

/// Parsed icon in its 24×24 design space.
nonisolated struct IconGeometry: Sendable {
    var stroked = Path()
    var filled = Path()

    static let designSize: CGFloat = 24

    /// Parsed once for the whole set (thread-safe lazy static).
    private static let all: [String: IconGeometry] = CalIcon.source.mapValues(IconGeometry.init)

    static func named(_ name: String) -> IconGeometry {
        all[name] ?? all[IconGuesser.fallbackIcon] ?? IconGeometry()
    }

    init() {}

    init(_ elements: [IconElement]) {
        for element in elements {
            switch element {
            case .path(let d):
                stroked.addPath(SVGPathParser.path(d))
            case let .circle(cx, cy, r, filled):
                let rect = CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)
                if filled { self.filled.addEllipse(in: rect) } else { stroked.addEllipse(in: rect) }
            case let .rect(x, y, w, h, rx):
                stroked.addRoundedRect(in: CGRect(x: x, y: y, width: w, height: h), cornerSize: CGSize(width: rx, height: rx))
            }
        }
    }
}

/// Scales a 24×24 design-space path into the frame.
nonisolated private struct IconPathShape: Shape {
    let path: Path

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / IconGeometry.designSize
        let t = CGAffineTransform(translationX: rect.midX - 12 * s, y: rect.midY - 12 * s).scaledBy(x: s, y: s)
        return path.applying(t)
    }
}

// MARK: - SVG path data

/// Minimal SVG path-data parser (M L H V C S Q T A Z, absolute and relative).
nonisolated enum SVGPathParser {
    static func path(_ d: String) -> Path {
        var tokens = Tokenizer(Array(d.utf8))
        var path = Path()
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var lastControl: CGPoint?
        var lastCommand: UInt8 = 0
        var command: UInt8 = 0

        while let next = tokens.nextCommandOrNumber() {
            if case .command(let c) = next { command = c } else { tokens.pushBack() }
            if command == 0 { break }
            if case .number = next, command | 0x20 == UInt8(ascii: "z") { break }
            let relative = command >= 97 // lower-case
            let base = relative ? current : .zero
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: base.x + x, y: base.y + y) }

            switch command | 0x20 { // lower-case for matching
            case UInt8(ascii: "m"):
                guard let x = tokens.number(), let y = tokens.number() else { return path }
                current = pt(x, y); subpathStart = current
                path.move(to: current)
                command = relative ? UInt8(ascii: "l") : UInt8(ascii: "L") // implicit lineto
                lastControl = nil
            case UInt8(ascii: "l"):
                guard let x = tokens.number(), let y = tokens.number() else { return path }
                current = pt(x, y); path.addLine(to: current); lastControl = nil
            case UInt8(ascii: "h"):
                guard let x = tokens.number() else { return path }
                current = CGPoint(x: (relative ? current.x : 0) + x, y: current.y); path.addLine(to: current); lastControl = nil
            case UInt8(ascii: "v"):
                guard let y = tokens.number() else { return path }
                current = CGPoint(x: current.x, y: (relative ? current.y : 0) + y); path.addLine(to: current); lastControl = nil
            case UInt8(ascii: "c"):
                guard let x1 = tokens.number(), let y1 = tokens.number(), let x2 = tokens.number(),
                      let y2 = tokens.number(), let x = tokens.number(), let y = tokens.number() else { return path }
                let c2 = pt(x2, y2)
                current = pt(x, y)
                path.addCurve(to: current, control1: pt(x1, y1), control2: c2)
                lastControl = c2
            case UInt8(ascii: "s"):
                guard let x2 = tokens.number(), let y2 = tokens.number(), let x = tokens.number(), let y = tokens.number() else { return path }
                let wasCurve = [UInt8(ascii: "c"), UInt8(ascii: "s")].contains(lastCommand | 0x20)
                let c1 = wasCurve && lastControl != nil
                    ? CGPoint(x: 2 * current.x - lastControl!.x, y: 2 * current.y - lastControl!.y) : current
                let c2 = pt(x2, y2)
                current = pt(x, y)
                path.addCurve(to: current, control1: c1, control2: c2)
                lastControl = c2
            case UInt8(ascii: "q"):
                guard let x1 = tokens.number(), let y1 = tokens.number(), let x = tokens.number(), let y = tokens.number() else { return path }
                let c = pt(x1, y1)
                current = pt(x, y)
                path.addQuadCurve(to: current, control: c)
                lastControl = c
            case UInt8(ascii: "t"):
                guard let x = tokens.number(), let y = tokens.number() else { return path }
                let wasQuad = [UInt8(ascii: "q"), UInt8(ascii: "t")].contains(lastCommand | 0x20)
                let c = wasQuad && lastControl != nil
                    ? CGPoint(x: 2 * current.x - lastControl!.x, y: 2 * current.y - lastControl!.y) : current
                current = pt(x, y)
                path.addQuadCurve(to: current, control: c)
                lastControl = c
            case UInt8(ascii: "a"):
                guard let rx = tokens.number(), let ry = tokens.number(), let rot = tokens.number(),
                      let large = tokens.flag(), let sweep = tokens.flag(),
                      let x = tokens.number(), let y = tokens.number() else { return path }
                let end = pt(x, y)
                addArc(to: &path, from: current, to: end, rx: rx, ry: ry, rotation: rot, largeArc: large, sweep: sweep)
                current = end
                lastControl = nil
            case UInt8(ascii: "z"):
                path.closeSubpath()
                current = subpathStart
                lastControl = nil
            default:
                return path
            }
            lastCommand = command
        }
        return path
    }

    /// SVG endpoint arc → cubic Béziers (SVG spec F.6).
    static func addArc(to path: inout Path, from p0: CGPoint, to p1: CGPoint, rx: CGFloat, ry: CGFloat,
                       rotation: CGFloat, largeArc: Bool, sweep: Bool) {
        var rx = abs(rx), ry = abs(ry)
        if rx == 0 || ry == 0 || p0 == p1 { path.addLine(to: p1); return }
        let phi = rotation * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1p = cosPhi * dx + sinPhi * dy
        let y1p = -sinPhi * dx + cosPhi * dy
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 { rx *= sqrt(lambda); ry *= sqrt(lambda) }
        let num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
        let den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
        var coef = sqrt(max(0, num / den))
        if largeArc == sweep { coef = -coef }
        let cxp = coef * rx * y1p / ry
        let cyp = -coef * ry * x1p / rx
        let cx = cosPhi * cxp - sinPhi * cyp + (p0.x + p1.x) / 2
        let cy = sinPhi * cxp + cosPhi * cyp + (p0.y + p1.y) / 2

        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let a = atan2(ux * vy - uy * vx, ux * vx + uy * vy)
            return a
        }
        let theta1 = angle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
        var delta = angle((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
        if !sweep && delta > 0 { delta -= 2 * .pi }
        if sweep && delta < 0 { delta += 2 * .pi }

        let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / CGFloat(segments)
        let k = 4.0 / 3.0 * tan(step / 4)
        var t = theta1
        func point(_ a: CGFloat) -> CGPoint {
            CGPoint(x: cx + rx * cos(a) * cosPhi - ry * sin(a) * sinPhi,
                    y: cy + rx * cos(a) * sinPhi + ry * sin(a) * cosPhi)
        }
        func derivative(_ a: CGFloat) -> CGPoint {
            CGPoint(x: -rx * sin(a) * cosPhi - ry * cos(a) * sinPhi,
                    y: -rx * sin(a) * sinPhi + ry * cos(a) * cosPhi)
        }
        for i in 0..<segments {
            let t2 = t + step
            let a = point(t), b = i == segments - 1 ? p1 : point(t2)
            let da = derivative(t), db = derivative(t2)
            path.addCurve(to: b,
                          control1: CGPoint(x: a.x + k * da.x, y: a.y + k * da.y),
                          control2: CGPoint(x: b.x - k * db.x, y: b.y - k * db.y))
            t = t2
        }
    }

    enum Token { case command(UInt8), number(CGFloat) }

    struct Tokenizer {
        let bytes: [UInt8]
        var i = 0
        var previous = 0

        init(_ bytes: [UInt8]) { self.bytes = bytes }

        mutating func skipSeparators() {
            while i < bytes.count, bytes[i] == 32 || bytes[i] == 44 || bytes[i] == 9 || bytes[i] == 10 || bytes[i] == 13 { i += 1 }
        }

        mutating func pushBack() { i = previous }

        mutating func nextCommandOrNumber() -> Token? {
            skipSeparators()
            previous = i
            guard i < bytes.count else { return nil }
            let b = bytes[i]
            if (b >= 65 && b <= 90) || (b >= 97 && b <= 122), b != UInt8(ascii: "e"), b != UInt8(ascii: "E") {
                i += 1
                return .command(b)
            }
            guard let n = number() else { return nil }
            return .number(n)
        }

        /// Arc flags are single characters and may be packed ("a1 1 0 012 2").
        mutating func flag() -> Bool? {
            skipSeparators()
            guard i < bytes.count else { return nil }
            let b = bytes[i]
            guard b == 48 || b == 49 else { return nil }
            i += 1
            return b == 49
        }

        mutating func number() -> CGFloat? {
            skipSeparators()
            let start = i
            if i < bytes.count, bytes[i] == 43 || bytes[i] == 45 { i += 1 }
            var sawDot = false, sawDigit = false
            while i < bytes.count {
                let b = bytes[i]
                if b >= 48 && b <= 57 { sawDigit = true; i += 1 }
                else if b == 46 && !sawDot { sawDot = true; i += 1 }
                else if (b == 101 || b == 69) && sawDigit {
                    i += 1
                    if i < bytes.count, bytes[i] == 43 || bytes[i] == 45 { i += 1 }
                } else { break }
            }
            guard sawDigit, let s = String(bytes: bytes[start..<i], encoding: .ascii), let v = Double(s) else {
                i = start
                return nil
            }
            return CGFloat(v)
        }
    }
}

#Preview("Icon set") {
    ScrollView {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 18) {
            ForEach(CalIcon.allNames, id: \.self) { name in
                VStack(spacing: 6) {
                    CalIcon(name, size: 24)
                    Text(name).font(.system(size: 9)).foregroundStyle(CalColor.text3)
                }
            }
        }
        .padding(20)
    }
    .foregroundStyle(CalColor.text)
    .background(CalColor.bg)
}
