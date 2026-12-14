import SwiftUI
import CalCore
import CalDesign

/// "Tuesday looks easy. ●● 2 events and ○ 1 task." with beads for events and rings for open tasks.
///
/// The sentence flows (no forced break): when the counts don't fit on the second line, the
/// events part moves up after the day phrase. Each bead group stays on the line of its count and
/// "and" stays with the tasks. It never runs wider than the screen and stays within two lines: if
/// the full look needs a third, it steps down a ladder (shorter beads, then slightly smaller type,
/// then dots, then fewer dots, then words only) and shows the first variant that fits in two lines.
/// Only at accessibility sizes may it take more lines (a phrase alone can be wider than the screen).
struct DaySentence: View {
    var agenda: DayAgenda

    @Environment(\.clock) private var clock
    @Environment(\.calendarStore) private var store
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let color: (CalCategory.ID) -> Color = { store.category(for: $0).color }
        if typeSize.isAccessibilitySize {
            // A phrase can be wider than the screen here: let everything wrap, no line cap.
            SentenceHeadline(Self.tokens(for: agenda, clock: clock, keepPhrases: false, color: color))
        } else {
            let cap = 2 * CalTextStyle.headline.scaled(for: typeSize).lineHeight + 1
            let rungs = Self.ladder.indices.map { i in
                let step = Self.ladder[i]
                return DaySentenceRung(id: i, tokens: Self.tokens(for: agenda, clock: clock, beads: step.beads,
                                                                   maxMarks: step.maxMarks, color: color),
                                       style: step.style)
            }
            LineCapLayout(maxHeight: cap) {
                ViewThatFits(in: .vertical) {
                    // A function reference over plain data, not a closure: while the sentence
                    // animates, SwiftUI's async renderer may build these items off the main
                    // thread, and a main-actor closure traps there (see SentenceHeadline.body).
                    ForEach(rungs, content: DaySentenceRung.make)
                }
            }
        }
    }

    /// One step of the ladder, ready to draw.
    nonisolated struct DaySentenceRung: View, Identifiable {
        let id: Int
        let tokens: [SentenceToken]
        let style: CalTextStyle

        static func make(_ rung: DaySentenceRung) -> DaySentenceRung { rung }

        var body: some View { headline }

        @MainActor private var headline: some View { SentenceHeadline(tokens, style: style) }
    }

    /// How event beads are drawn in the sentence.
    enum BeadStyle: Equatable {
        /// 10/18/28 by length (the Calendar's own scale).
        case agenda
        /// 10/15/26 by length (the Today headline's scale).
        case short
        /// Every event a 10 pt dot.
        case dots
        /// No beads or rings: the words alone (the last resort).
        case none
    }

    struct Step: Equatable {
        var style: CalTextStyle
        var beads: BeadStyle
        var maxMarks: Int = DaySentence.maxMarks
    }

    /// Display semibold at `size` with the headline's tracking and an 8 pt leading.
    static func style(_ size: CGFloat) -> CalTextStyle {
        var s = CalTextStyle.headline
        s.size = size
        s.lineHeight = size + 8
        return s
    }

    /// Tried in order; the first that fits in two lines is shown (the last one otherwise).
    static let ladder: [Step] = [
        Step(style: .headline, beads: .agenda),
        Step(style: .headline, beads: .short),
        Step(style: style(26), beads: .short),
        Step(style: style(24), beads: .short),
        Step(style: style(24), beads: .dots),
        Step(style: style(22), beads: .dots),
        Step(style: style(22), beads: .dots, maxMarks: 3),
        Step(style: style(22), beads: .none),
    ]

    /// At most this many beads or rings per group; the count says the rest. Keeps every phrase
    /// narrower than a 375 pt screen.
    static let maxMarks = 8

    /// `keepPhrases` keeps beads on the line of their count ("●● 2 events") and "and" with the
    /// tasks; off at accessibility sizes, where a phrase can be wider than the screen.
    static func tokens(for agenda: DayAgenda, clock: Clock, keepPhrases: Bool = true, beads: BeadStyle = .agenda,
                       maxMarks: Int = DaySentence.maxMarks,
                       color: (CalCategory.ID) -> Color) -> [SentenceToken] {
        let plan = DaySentencePlan(agenda: agenda, clock: clock)
        var tokens: [SentenceToken] = [.words(plan.dayLine)]
        if let empty = plan.emptyLine {
            tokens.append(.words(empty, .muted))
            return tokens
        }
        if let eventsText = plan.eventsText {
            let marks = plan.events.prefix(maxMarks).map { event in
                let c = color(event.categoryID)
                return switch beads {
                case .agenda: BeadMark.event(event, color: c, scale: .agenda)
                case .short: BeadMark.event(event, color: c, scale: .headline)
                case .dots, .none: BeadMark(id: BeadMark.event(event, color: c, scale: .agenda).id, color: c, kind: .bar(length: 10))
                }
            }
            let count = SentenceToken.words(eventsText)
            tokens += grouped(keepPhrases, beads == .none ? [count] : [.beads(Array(marks), .agenda), count])
        }
        if let tasksText = plan.tasksText {
            let rings = plan.pendingTasks.prefix(maxMarks).map { BeadMark.task($0, color: color($0.categoryID)) }
            var inner: [SentenceToken] = []
            if let and = plan.andWord { inner.append(.words(and, .muted)) }
            if beads != .none { inner.append(.beads(Array(rings), .headline)) }
            inner.append(.words(tasksText))
            tokens += grouped(keepPhrases, inner)
        }
        return tokens
    }

    private static func grouped(_ keep: Bool, _ inner: [SentenceToken]) -> [SentenceToken] {
        keep ? [.phrase(inner)] : inner
    }
}

/// Proposes `maxHeight` to its one child (a `ViewThatFits(in: .vertical)`), so the child picks
/// its first variant that fits in that height, then sizes to whatever the child chose (taller
/// only when no variant fit). Inside a scroll view nothing else proposes a finite height.
struct LineCapLayout: Layout {
    var maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let size = child.sizeThatFits(ProposedViewSize(width: proposal.width, height: maxHeight))
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: maxHeight))
    }
}

/// The agenda card: event rows (category cap + time) then task rows (ring). No dividers.
struct AgendaCard: View {
    var agenda: DayAgenda

    var body: some View {
        Card {
            ForEach(agenda.events, id: \.occurrenceKey) { event in
                AgendaEventRowView(event: event)
            }
            ForEach(agenda.tasks) { task in
                AgendaTaskRowView(task: task, day: agenda.day)
            }
        }
    }
}

/// Draws `AgendaEventRow` (CalEngine).
struct AgendaEventRowView: View {
    var event: CalEvent

    @Environment(\.clock) private var clock
    @Environment(\.calendarStore) private var store
    @Environment(\.openEditor) private var openEditor
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let category = store.category(for: event.categoryID)
        let row = AgendaEventRow(event: event, category: category, clock: clock)
        Button { openEditor(row.request) } label: {
            HStack(spacing: 14) {
                CategoryCap(icon: event.resolvedIconName, color: category.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.title)
                        .calFont(.bodyStrong)
                        .foregroundStyle(CalColor.text)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    Text(row.meta)
                        .calFont(.meta)
                        .foregroundStyle(CalColor.text2)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
            .frame(maxWidth: .infinity, minHeight: CalMetrics.eventRow, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: row.spokenLabel))
        .accessibilityHint(Text(verbatim: row.hint))
        .accessibilityAddTraits(.isButton)
    }
}

/// Draws `AgendaTaskRow` (CalEngine).
struct AgendaTaskRowView: View {
    var task: CalTask
    var day: Date

    @Environment(\.clock) private var clock
    @Environment(\.calendarStore) private var store
    @Environment(\.openEditor) private var openEditor
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.showToast) private var showToast

    var body: some View {
        let category = store.category(for: task.categoryID)
        let row = AgendaTaskRow(task: task, day: day, category: category, clock: clock)
        HStack(spacing: 10) {
            TaskRingButton(color: category.color, isDone: task.isDone, title: row.ringLabel) {
                AgendaTaskRow.toggle(task, store: store, clock: clock, effects: effects)
            }
                .padding(.leading, -2)
            Button { openEditor(row.request) } label: {
                // At accessibility sizes the time goes under the title, which keeps the full width.
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                                                          : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    Text(task.title)
                        .calFont(.body)
                        .foregroundStyle(task.isDone ? CalColor.text3 : CalColor.text)
                        .strikethrough(task.isDone, color: CalColor.text3)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let time = row.time {
                        Text(time)
                            .calFont(.meta)
                            .foregroundStyle(row.isLate ? CalColor.late : task.isDone ? CalColor.text3 : CalColor.text2)
                            .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                            .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
                    }
                }
                .padding(.trailing, 2)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPressStyle())
            .accessibilityLabel(Text(verbatim: row.spokenLabel))
            .accessibilityHint(Text(verbatim: row.hint))
        }
        .padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
        .frame(minHeight: CalMetrics.taskRow)
        .animation(.easeOut(duration: 0.2), value: task.isDone)
    }

    private var effects: EngineEffects {
        let haptics = prefsStore.prefs.haptics
        return EngineEffects(
            animate: { _, body in withAnimation(.spring(duration: 0.36, bounce: 0.15), body) },
            haptic: { $0 == .success ? CalHaptics.success(enabled: haptics) : CalHaptics.tap(enabled: haptics) },
            showToast: showToast)
    }
}
