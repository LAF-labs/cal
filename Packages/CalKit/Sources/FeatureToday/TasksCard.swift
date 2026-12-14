import SwiftUI
import CalCore
import CalDesign

/// Draws `TodayTasksCard`: overdue tasks ("From earlier") and today's tasks, three rows visible
/// until "Show N more". No dividers; section labels sit flush with the rings.
struct TasksCard: View {
    let card: TodayTasksCard
    let copy: TodayCopy
    let colorFor: (CalCategory.ID) -> Color
    let onToggle: (CalTask) -> Void
    let onOpen: (CalTask) -> Void
    let onMoveLate: () -> Void
    let onToggleMore: () -> Void

    init(card: TodayTasksCard, copy: TodayCopy, colorFor: @escaping (CalCategory.ID) -> Color,
         onToggle: @escaping (CalTask) -> Void, onOpen: @escaping (CalTask) -> Void,
         onMoveLate: @escaping () -> Void, onToggleMore: @escaping () -> Void) {
        self.card = card
        self.copy = copy
        self.colorFor = colorFor
        self.onToggle = onToggle
        self.onOpen = onOpen
        self.onMoveLate = onMoveLate
        self.onToggleMore = onToggleMore
    }

    /// From plain task lists and an expanded binding (tests and previews).
    init(late: [CalTask], today: [CalTask], todayDate: Date, isExpanded: Binding<Bool>, copy: TodayCopy,
         colorFor: @escaping (CalCategory.ID) -> Color, onToggle: @escaping (CalTask) -> Void,
         onOpen: @escaping (CalTask) -> Void, onMoveLate: @escaping () -> Void,
         onToggleMore: @escaping (Bool) -> Void) {
        self.init(card: TodayTasksCard(late: late, today: today, todayDate: todayDate,
                                       isExpanded: isExpanded.wrappedValue, copy: copy),
                  copy: copy, colorFor: colorFor, onToggle: onToggle, onOpen: onOpen, onMoveLate: onMoveLate,
                  onToggleMore: {
                      isExpanded.wrappedValue.toggle()
                      onToggleMore(isExpanded.wrappedValue)
                  })
    }

    @Environment(\.todayScale) private var scale
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// At accessibility sizes the time/late label goes under the title and the section action
    /// under its label, so titles keep the full width and words never break mid-word.
    private var stacks: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !card.late.isEmpty {
                // A ticked overdue task stays (struck through) until the day ends; the action
                // only shows while some are still open.
                sectionLabel(copy.fromEarlier, action: card.showsMoveAll ? (copy.moveAllToToday, onMoveLate) : nil)
            }
            ForEach(card.late) { row in
                if !row.isFolded { self.row(row) }
            }
            if card.showsTodayLabel {
                sectionLabel(copy.todaySection, action: nil)
                    .padding(.top, 10)
                    .transition(.opacity)
            }
            ForEach(card.today) { row in
                if !row.isFolded { self.row(row) }
            }
            if card.extra > 0 {
                moreButton
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }

    // MARK: Pieces

    private func sectionLabel(_ title: String, action: (String, () -> Void)?) -> some View {
        let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return layout {
            Text(title)
                .calFont(.meta)
                .foregroundStyle(CalColor.text3)
                .accessibilityAddTraits(.isHeader)
            if !stacks { Spacer(minLength: 0) }
            if let (label, perform) = action {
                Button(action: perform) {
                    Text(label)
                        .calFont(.metaStrong)
                        .foregroundStyle(CalColor.sun)
                        .multilineTextAlignment(stacks ? .leading : .trailing)
                        .frame(minHeight: 34)
                        .contentShape(Rectangle().inset(by: -5))
                }
                .buttonStyle(CalPressStyle(scale: 0.97))
            }
        }
        .frame(minHeight: 34)
        .padding(.leading, 9)
    }

    private func row(_ row: TodayTasksCard.Row) -> some View {
        let task = row.task
        let color = colorFor(task.categoryID)
        let time = row.timeLabel
        let isLate = row.isLate
        return HStack(spacing: 10) {
            TaskRingButton(color: color, isDone: task.isDone, title: row.ringLabel) {
                onToggle(task)
            }
            .frame(maxHeight: .infinity)
            .padding(.leading, -2)
            Button { onOpen(task) } label: {
                let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                                    : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    Text(task.title)
                        .calFont(.body)
                        .foregroundStyle(task.isDone ? CalColor.text3 : CalColor.text)
                        .strikethrough(task.isDone, color: CalColor.text3)
                        .lineLimit(scale.titleLines)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let time {
                        Text(time)
                            .calFont(.meta)
                            .foregroundStyle(task.isDone ? CalColor.text3 : isLate ? CalColor.late : CalColor.text2)
                            .lineLimit(stacks ? 2 : 1)
                            .fixedSize(horizontal: !stacks, vertical: true)
                    }
                }
                .padding(.trailing, 2)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .animation(.easeOut(duration: 0.2), value: task.isDone)
            }
            .buttonStyle(CalPressStyle(scale: 1))
            .accessibilityLabel(row.spokenLabel)
            .accessibilityHint(copy.openTaskHint)
        }
        .padding(.vertical, scale.titleLines > 1 ? 5 : 0)
        .frame(minHeight: CalMetrics.taskRow)
        // Reduce Motion: rows fade in place instead of sliding down.
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
    }

    private var moreButton: some View {
        Button(action: onToggleMore) {
            HStack(spacing: 6) {
                Text(card.moreTitle)
                    .calFont(.meta)
                    .contentTransition(.opacity)
                CalIcon("chev", size: 16)
                    .rotationEffect(.degrees(card.isExpanded ? 180 : 0))
            }
            .foregroundStyle(CalColor.text2)
            // Centred (owner, thread 3a03d701: "접기는 중앙에 정렬"); the 44 pt hit area stays full width.
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(CalPressStyle(scale: 1))
        .accessibilityValue(card.moreValue)
    }
}
