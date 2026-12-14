import SwiftUI
import UIKit
import CalCore

/// Colour of the words in a sentence headline.
public enum SentenceTone: Hashable, Sendable {
    /// #F4F3EF.
    case primary
    /// #7C7C83, the grey connective words ("You have", "and", "today.").
    case muted
    /// #9D9DA4, the sheet's when-line.
    case secondary

    public var color: Color {
        switch self {
        case .primary: CalColor.text
        case .muted: CalColor.textMuted
        case .secondary: CalColor.text2
        }
    }
}

/// Building blocks of a sentence headline. Text wraps word by word; beads sit inline.
public enum SentenceToken: Hashable {
    /// Words, split on spaces so they wrap like text.
    case words(String, SentenceTone = .primary)
    /// Beads/rings inline (2 pt before, 9 pt after, as in the prototype).
    case beads([BeadMark], BeadScale = .headline)
    /// An inline icon (e.g. the Today sun, 27 pt, 9 pt after).
    case icon(String, Color, size: CGFloat = 27)
    /// Any custom inline view, identified by `id` (keep it stable across updates).
    case custom(id: String)
    /// Forced line break.
    case lineBreak
    /// Tokens kept together on one line ("●● 2 events").
    case phrase([SentenceToken])
}

/// The app's signature headline: Display 28/36 sentences with coloured beads inline.
///
///     SentenceHeadline([
///         .icon("sunf", CalColor.sun), .words("Good morning, Noor."), .lineBreak,
///         .words("You have", .muted), .beads(eventMarks), .words("3 events"), .lineBreak,
///         .words("and", .muted), .beads(taskRings), .words("5 tasks"), .words("today.", .muted),
///     ])
///
/// For `.custom(id:)` tokens pass a view builder: `SentenceHeadline(tokens) { id in ... }`.
public struct SentenceHeadline<Custom: View>: View {
    public var tokens: [SentenceToken]
    public var style: CalTextStyle
    private let custom: (String) -> Custom
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `style` at the current Dynamic Type size.
    private var scaled: CalTextStyle { style.scaled(for: typeSize) }

    public init(_ tokens: [SentenceToken], style: CalTextStyle = .headline,
                @ViewBuilder custom: @escaping (String) -> Custom) {
        self.tokens = tokens
        self.style = style
        self.custom = custom
    }

    public var body: some View {
        let scaled = scaled
        let space = Self.spaceWidth(scaled)
        let customViews = SentenceCustomViews(Self.customIDs(tokens).reduce(into: [:]) { $0[$1] = AnyView(custom($1)) })
        let cells = SentenceCell.models(SentenceUnit.flatten(tokens), style: scaled, space: space,
                                        custom: customViews, inLayout: true)
        SentenceFlowLayout(lineHeight: scaled.lineHeight) {
            // A function reference, not a closure: SwiftUI's async renderer may build these items
            // off the main thread during an animation, and a main-actor closure traps there.
            ForEach(cells, content: SentenceCell.make)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SentenceUnit.plainText(tokens))
        .accessibilityAddTraits(.isHeader)
    }

    private static func spaceWidth(_ s: CalTextStyle) -> CGFloat {
        let font = CalFont.uiFont(s.family, size: s.size, weight: s.weight)
        return (" " as NSString).size(withAttributes: [.font: font]).width + s.tracking
    }

    /// Every `.custom` id, phrases included.
    private static func customIDs(_ tokens: [SentenceToken]) -> [String] {
        tokens.flatMap { token -> [String] in
            switch token {
            case .custom(let id): [id]
            case .phrase(let inner): customIDs(inner)
            default: []
            }
        }
    }
}

extension SentenceHeadline where Custom == EmptyView {
    public init(_ tokens: [SentenceToken], style: CalTextStyle = .headline) {
        self.init(tokens, style: style) { _ in EmptyView() }
    }
}

/// The custom inline views, built on the main actor in `SentenceHeadline.body`.
nonisolated final class SentenceCustomViews: @unchecked Sendable {
    let views: [String: AnyView]
    init(_ views: [String: AnyView]) { self.views = views }
}

/// One word, bead row, icon, custom view or phrase of a sentence headline. `nonisolated` with a
/// plain-data model, so `make` can run on SwiftUI's async renderer (see `SentenceHeadline.body`).
nonisolated struct SentenceCell: View, Identifiable {
    nonisolated struct Model: Identifiable {
        let id: String
        let unit: SentenceUnit
        let style: CalTextStyle
        /// Space after this unit.
        let gap: CGFloat
        let space: CGFloat
        let custom: SentenceCustomViews
        /// A direct child of the flow layout (carries the layout values) or part of a phrase.
        let inLayout: Bool
        /// Written without a space before the next unit; the flow never breaks between them.
        var gluedToNext = false
    }

    let model: Model
    var id: String { model.id }

    static func make(_ model: Model) -> SentenceCell { SentenceCell(model: model) }

    static func models(_ units: [SentenceUnit], style: CalTextStyle, space: CGFloat,
                       custom: SentenceCustomViews, inLayout: Bool) -> [Model] {
        units.indices.map { i in
            let unit = units[i]
            let touches = i + 1 < units.count && touchesNext(unit, units[i + 1])
            return Model(id: unit.id, unit: unit, style: style, gap: touches ? 0 : gap(after: unit.token, space: space),
                         space: space, custom: custom, inLayout: inLayout, gluedToNext: touches)
        }
    }

    /// Two word units from different tokens that are written without a space ("今日は" + "晴れ",
    /// "sonnig" + "."): no gap, and the flow keeps them on one line.
    static func touchesNext(_ unit: SentenceUnit, _ next: SentenceUnit) -> Bool {
        guard unit.isLastWordOfToken, case .words(let a, _) = unit.token, case .words(let b, _) = next.token else { return false }
        return SentenceTemplate.joinsWithoutSpace(a, b)
    }

    static func gap(after token: SentenceToken, space: CGFloat) -> CGFloat {
        switch token {
        case .words: space
        case .beads(let marks, _): marks.isEmpty ? 0 : 9
        case .icon: 9
        case .custom: space
        case .lineBreak: 0
        case .phrase: space
        }
    }

    var body: some View {
        if model.inLayout {
            content
                .layoutValue(key: SentenceGapKey.self, value: model.gap)
                .layoutValue(key: SentenceBreakKey.self, value: model.unit.isBreak)
                .layoutValue(key: SentenceGlueKey.self, value: model.gluedToNext)
        } else {
            content.padding(.trailing, model.unit.isLast ? 0 : model.gap)
        }
    }

    @MainActor @ViewBuilder
    private var content: some View {
        let scaled = model.style
        switch model.unit.token {
        case .words(let word, let tone):
            Text(word)
                .font(scaled.font)
                .tracking(scaled.tracking)
                .foregroundStyle(tone.color)
                // One line per word; a word wider than the whole line (a long name with no
                // spaces) shrinks, then truncates, instead of running off the screen.
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        case .beads(let marks, let scale):
            BeadRow(marks, scale: scale)
                .padding(.leading, 2)
                .offset(y: -1)
                .opacity(marks.isEmpty ? 0 : 1)
        case .icon(let name, let color, let size):
            CalIcon(name, size: size, stroke: 1.45 * size / 24)
                .foregroundStyle(color)
                .padding(.leading, -1)
                .offset(y: -2)
        case .custom(let id):
            (model.custom.views[id] ?? AnyView(EmptyView())).fixedSize()
        case .lineBreak:
            Color.clear.frame(width: 0, height: 0)
        case .phrase(let inner):
            HStack(spacing: 0) {
                ForEach(SentenceCell.models(SentenceUnit.flatten(inner), style: scaled, space: model.space,
                                            custom: model.custom, inLayout: false),
                        content: SentenceCell.make)
            }
            .fixedSize()
        }
    }
}

// MARK: - Units

nonisolated struct SentenceUnit: Identifiable {
    let id: String
    let token: SentenceToken
    var isLastWordOfToken = true
    var isLast = false

    var isBreak: Bool { if case .lineBreak = token { true } else { false } }

    /// Splits word tokens into one unit per word; ids are positional so updates animate in place.
    static func flatten(_ tokens: [SentenceToken]) -> [SentenceUnit] {
        var out: [SentenceUnit] = []
        for (i, token) in tokens.enumerated() {
            switch token {
            case .words(let text, let tone):
                let words = text.split(separator: " ", omittingEmptySubsequences: true)
                for (j, w) in words.enumerated() {
                    out.append(SentenceUnit(id: "\(i).\(j)", token: .words(String(w), tone),
                                            isLastWordOfToken: j == words.count - 1))
                }
            case .beads:
                out.append(SentenceUnit(id: "\(i).beads", token: token))
            case .custom(let id):
                out.append(SentenceUnit(id: "\(i).\(id)", token: token))
            default:
                out.append(SentenceUnit(id: "\(i)", token: token))
            }
        }
        if !out.isEmpty { out[out.count - 1].isLast = true }
        return out
    }

    static func plainText(_ tokens: [SentenceToken]) -> String {
        SentenceTemplate.join(tokens.compactMap { token -> String? in
            switch token {
            case .words(let t, _): t
            case .phrase(let inner): plainText(inner)
            default: nil
            }
        })
    }
}

nonisolated private struct SentenceGapKey: LayoutValueKey { static let defaultValue: CGFloat = 0 }
nonisolated private struct SentenceBreakKey: LayoutValueKey { static let defaultValue = false }
nonisolated private struct SentenceGlueKey: LayoutValueKey { static let defaultValue = false }

/// Inline flow: left to right, wraps when the next unit doesn't fit, fixed line height,
/// each unit centred vertically in its line.
struct SentenceFlowLayout: Layout {
    var lineHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let placed = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? placed.maxX, height: placed.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let placed = arrange(width: bounds.width, subviews: subviews)
        for (i, frame) in placed.frames.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                              proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], height: CGFloat, maxX: CGFloat) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, line = 0, maxX: CGFloat = 0
        var lineHasContent = false
        for sub in subviews {
            if sub[SentenceBreakKey.self] {
                frames.append(CGRect(x: x, y: CGFloat(line) * lineHeight, width: 0, height: 0))
                line += 1; x = 0; lineHasContent = false
                continue
            }
            var size = sub.sizeThatFits(.unspecified)
            if size.width > width + 0.5 {
                size = sub.sizeThatFits(ProposedViewSize(width: width, height: nil))
            }
            if lineHasContent, x + size.width > width + 0.5 {
                line += 1; x = 0
                // Units written without a space between them ("晴れ" + "です。", "sonnig" + ".")
                // move to the new line together, so no line starts with closing punctuation.
                let previous = frames.count - 1
                if previous >= 0, subviews[previous][SentenceGlueKey.self] {
                    var start = previous
                    while start > 0, subviews[start - 1][SentenceGlueKey.self], abs(frames[start - 1].midY - frames[start].midY) < 0.5 {
                        start -= 1
                    }
                    if frames[start].minX > 0 {
                        for j in start...previous {
                            let h = frames[j].height
                            frames[j] = CGRect(x: x, y: CGFloat(line) * lineHeight + (lineHeight - h) / 2, width: frames[j].width, height: h)
                            x += frames[j].width + subviews[j][SentenceGapKey.self]
                        }
                    }
                }
            }
            let y = CGFloat(line) * lineHeight + (lineHeight - size.height) / 2
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            maxX = max(maxX, x + size.width)
            x += size.width + sub[SentenceGapKey.self]
            lineHasContent = true
        }
        let lines = lineHasContent ? line + 1 : line
        return (frames, CGFloat(max(lines, 1)) * lineHeight, maxX)
    }
}

#Preview("Sentence headline") {
    let blue = CalColor.blue, coral = CalColor.coral, lilac = CalColor.lilac, green = CalColor.green
    ScrollView {
        VStack(alignment: .leading, spacing: 32) {
            SentenceHeadline([
                .icon("sunf", CalColor.sun), .words("Good morning, Noor."), .lineBreak,
                .words("You have", .muted),
                .beads([
                    BeadMark(id: "1", color: coral, kind: .bar(length: 10)),
                    BeadMark(id: "2", color: blue, kind: .bar(length: 15)),
                    BeadMark(id: "3", color: blue, kind: .bar(length: 26)),
                ]),
                .words("3 events"), .lineBreak,
                .words("and", .muted),
                .beads([
                    BeadMark(id: "a", color: blue, kind: .ring(filled: false)),
                    BeadMark(id: "b", color: coral, kind: .ring(filled: false)),
                    BeadMark(id: "c", color: lilac, kind: .ring(filled: false)),
                    BeadMark(id: "d", color: blue, kind: .ring(filled: false)),
                    BeadMark(id: "e", color: coral, kind: .ring(filled: false)),
                ]),
                .words("5 tasks"), .words("today.", .muted),
            ])
            SentenceHeadline([
                .words("Tuesday looks easy."), .lineBreak,
                .phrase([.beads([BeadMark(id: "x", color: blue, kind: .bar(length: 18)),
                                 BeadMark(id: "y", color: green, kind: .bar(length: 18))], .agenda),
                         .words("2 events")]),
                .words("and", .muted),
                .phrase([.beads([BeadMark(id: "z", color: lilac, kind: .ring(filled: false))]), .words("1 task.")]),
            ])
            SentenceHeadline([
                .icon("sunf", CalColor.sun), .words("좋은 아침이에요, Noor님."), .lineBreak,
                .words("오늘", .muted), .beads([BeadMark(id: "k", color: blue, kind: .bar(length: 15))]),
                .words("일정 3개,"),
                .beads([BeadMark(id: "r", color: coral, kind: .ring(filled: true))]), .words("할 일 5개", .primary),
            ])
        }
        .padding(20)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(CalColor.bg)
}
