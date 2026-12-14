import SwiftUI
import CalCore
import CalDesign

/// The Tasks tab: category filter chips, a progress sentence and the Overdue / Today / Tomorrow /
/// Later / Someday cards (prototype `renderList`).
///
/// Reads `\.calendarStore`, `\.clock`, `\.prefsStore`; uses `\.openEditor` and `\.showToast`.
/// Bump `scrollToTop` (tab re-selected) to scroll back to the top.
public struct TasksView: View {
    var scrollToTop: Int
    @State private var model: TasksScreenModel

    @Environment(\.calendarStore) private var store
    @Environment(\.clock) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The day the sections were last laid out for; bumped at midnight so Today/Tomorrow move on.
    @State private var drawnToday: Date?

    public init(scrollToTop: Int = 0) {
        self.init(model: TasksScreenModel(), scrollToTop: scrollToTop)
    }

    init(model: TasksScreenModel, scrollToTop: Int = 0) {
        self.scrollToTop = scrollToTop
        _model = State(initialValue: model)
    }

    public var body: some View {
        // Re-drawn when the day changes (midnight, time zone, clock change).
        let _ = drawnToday
        GeometryReader { proxy in
            let safeTop = proxy.safeAreaInsets.top
            ScrollViewReader { scroller in
                ScrollView {
                    // The day is an input, so SwiftUI can't skip the list's body at midnight (EL-7).
                    TasksContent(model: model, day: drawnToday)
                }
                .scrollIndicators(.hidden)
                .onScrollPhaseChange { _, phase in
                    if phase != .idle, model.openSwipe != nil {
                        withAnimation(.spring(duration: 0.3, bounce: 0.1)) { model.openSwipe = nil }
                    }
                }
                .onChange(of: scrollToTop) {
                    withAnimation(reduceMotion ? nil : .smooth) { scroller.scrollTo(TasksContent.topID, anchor: .top) }
                }
            }
            // Content fades out under the status bar (prototype mask: 30 → 56 px from the top).
            .mask {
                VStack(spacing: 0) {
                    Color.clear.frame(height: max(0, safeTop - 32))
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: safeTop > 0 ? 26 : 0)
                    Color.black
                }
                .ignoresSafeArea()
            }
        }
        .sheet(item: $model.datePickTask) { task in
            DatePickSheet(task: task, today: clock.today) { day in
                model.picked(day, for: task, in: context)
            }
        }
        .task {
            drawnToday = clock.today
            // Midnight, a time-zone change, DST or a clock change (also delivered on resume).
            for await _ in NotificationCenter.default.notifications(named: UIApplication.significantTimeChangeNotification) {
                drawnToday = clock.today
            }
        }
        .onChange(of: store.categories.map(\.id)) { _, ids in
            model.categoriesChanged(ids)
        }
    }

    @Environment(\.showToast) private var showToast
    @Environment(\.prefsStore) private var prefsStore

    private var context: TasksScreenModel.Context {
        .init(store: store, clock: clock, effects: TasksAnimation.effects(reduceMotion: reduceMotion,
                                                                          haptics: prefsStore.prefs.haptics,
                                                                          showToast: showToast))
    }
}

enum TasksAnimation {
    /// Row reorders, collapses and group changes (prototype: 0.3 s, cubic-bezier(.22,.78,.19,1)).
    static func animation(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.18) : .timingCurve(0.22, 0.78, 0.19, 1, duration: 0.31)
    }

    /// The engine's effects for this screen: every motion is the reorder curve.
    static func effects(reduceMotion: Bool, haptics: Bool, showToast: ShowToastAction) -> EngineEffects {
        let animation = animation(reduceMotion: reduceMotion)
        return EngineEffects(
            animate: { _, body in withAnimation(animation) { body() } },
            haptic: { kind in
                switch kind {
                case .tap: CalHaptics.tap(enabled: haptics)
                case .success: CalHaptics.success(enabled: haptics)
                }
            },
            showToast: showToast)
    }
}

extension TasksScreenModel.Context {
    /// Builds a context from a plain animate closure (snapshot and model tests).
    init(store: any CalendarStore, clock: Clock, showToast: ShowToastAction, haptics: Bool,
         animate: @escaping (@escaping () -> Void) -> Void) {
        let box = AnimateBox(animate)
        self.init(store: store, clock: clock, effects: EngineEffects(
            animate: { _, body in withoutActuallyEscaping(body) { box.run($0) } },
            haptic: { kind in
                switch kind {
                case .tap: CalHaptics.tap(enabled: haptics)
                case .success: CalHaptics.success(enabled: haptics)
                }
            },
            showToast: showToast))
    }
}

/// Main-actor home for a caller's animate closure, so the engine's `@Sendable` effects can hold it.
private final class AnimateBox {
    let run: (@escaping () -> Void) -> Void
    init(_ run: @escaping (@escaping () -> Void) -> Void) { self.run = run }
}

/// Everything inside the scroll view. Separate so snapshot tests can render it without a scroll view.
struct TasksContent: View {
    static let topID = "tasks-top"

    @Bindable var model: TasksScreenModel
    /// The day the parent laid the sections out for. Changing it re-runs this body, so the
    /// sections move on at midnight even with nothing else changed (EL-7, D-22).
    var day: Date? = nil
    /// False only in snapshot tests: `ImageRenderer` can't draw scroll views, so the chips sit in a plain row.
    var chipsScroll = true

    @Environment(\.calendarStore) private var store
    @Environment(\.clock) private var clock
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.openEditor) private var openEditor
    @Environment(\.showToast) private var showToast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let screen = model.screen(store: store, clock: clock, firstName: prefsStore.prefs.firstName)
        // Lazy, so a long list only builds the rows on screen.
        LazyVStack(alignment: .leading, spacing: 0) {
            CategoryFilterStrip(categories: store.categories, selection: filterBinding, scrolls: chipsScroll)
                .id(Self.topID)
            headline(screen)
                .padding(.horizontal, CalMetrics.gutter)
                .padding(.top, 20)
            if let empty = screen.empty {
                emptyState(empty)
                    .padding(.horizontal, CalMetrics.gutter)
                    .transition(.opacity)
            } else {
                ForEach(screen.sections) { section in
                    sectionView(section)
                        .transition(.opacity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Any tap outside an open row closes it (rows' own buttons still run; the open row's body
        // only closes, since its action reads the state it was rendered with).
        .simultaneousGesture(TapGesture().onEnded { closeSwipe() },
                             including: model.openSwipe == nil ? .subviews : .all)
    }

    private func closeSwipe() {
        guard model.openSwipe != nil else { return }
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.32, bounce: 0.12)) {
            _ = model.closeSwipe()
        }
    }

    private var filterBinding: Binding<CalCategory.ID?> {
        Binding(get: { model.filter }, set: { value in model.setFilter(value, effects: context.effects) })
    }

    private var context: TasksScreenModel.Context {
        .init(store: store, clock: clock, effects: TasksAnimation.effects(reduceMotion: reduceMotion,
                                                                          haptics: prefsStore.prefs.haptics,
                                                                          showToast: showToast))
    }

    // MARK: Headline

    private func headline(_ screen: TasksScreen) -> some View {
        let done = screen.list.todayDone, toGo = screen.list.todayToGo
        let copy = screen.headline
        let marks: ([CalTask]) -> [BeadMark] = { tasks in
            tasks.map { .task($0, color: store.category(for: $0.categoryID).color) }
        }
        var tokens: [SentenceToken] = [.words(copy.greeting), .lineBreak]
        if copy.doneText != nil {
            tokens.append(.phrase((done.isEmpty ? [] : [.beads(marks(done))]) + [.custom(id: "done")]))
            tokens.append(.phrase((toGo.isEmpty ? [] : [.beads(marks(toGo))]) + [.custom(id: "togo")]))
        } else {
            tokens.append(.words(copy.toGoText, .muted))
        }
        let style = CalTextStyle.headline.scaled(for: typeSize)
        return SentenceHeadline(tokens) { id in
            let isDone = id == "done"
            Text(isDone ? (copy.doneText ?? "") : copy.toGoText)
                .font(style.font)
                .tracking(style.tracking)
                .foregroundStyle(CalColor.text)
                .contentTransition(.numericText(value: Double(isDone ? done.count : toGo.count)))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy.spoken)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Sections

    private func sectionView(_ section: TasksScreen.Section) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(section.title)
                    .calFont(.bodyStrong)
                    .foregroundStyle(section.isLate ? CalColor.late : CalColor.text)
                Spacer(minLength: 12)
                Text(section.detail)
                    .calFont(.meta)
                    .foregroundStyle(CalColor.text3)
                    .contentTransition(.numericText())
            }
            // Title flush with the left edge of the rings: card padding 20 − 2 + (44 − 22) / 2 = 29.
            .padding(.leading, 29)
            .padding(.trailing, 20)
            .frame(minHeight: 22)
            .padding(.top, 18)
            .padding(.bottom, 8)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            LazyVStack(spacing: 0) {
                ForEach(section.rows) { item in
                    row(item)
                        .transition(.opacity)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 20)
            .cardBackground()
            .clipShape(RoundedRectangle(cornerRadius: CalRadius.card, style: .continuous))
        }
        .padding(.horizontal, CalMetrics.gutter)
    }

    // MARK: Rows

    private func row(_ item: TasksScreen.Row) -> some View {
        let task = item.task
        let ctx = context
        return TaskRow(
            row: item,
            color: store.category(for: task.categoryID).color,
            actions: TaskRowActions(
                toggleDone: { model.toggleDone(task, in: ctx) },
                edit: { openEditor(model.edit(task)) },
                moveToTomorrow: item.canMoveToTomorrow ? { model.moveToTomorrow(task, in: ctx) } : nil,
                pickDate: { model.pickDate(task) },
                duplicate: { model.duplicate(task, in: ctx) },
                delete: { model.delete(task, in: ctx) },
                setOpen: { edge in
                    if model.closesOtherRow(edge, for: task.id) {
                        closeSwipe()
                    } else {
                        model.setOpen(edge, for: task.id)
                    }
                }
            )
        )
    }

    // MARK: Empty state

    private func emptyState(_ empty: TasksScreen.EmptyState) -> some View {
        VStack(spacing: 6) {
            CalIcon("tasks", size: 28)
                .foregroundStyle(CalColor.text3)
                .padding(.bottom, 8)
            Text(empty.title)
                .calFont(.bodyStrong)
                .foregroundStyle(CalColor.text2)
            Text(empty.detail)
                .calFont(.meta)
                .foregroundStyle(CalColor.text3)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .cardBackground()
        .padding(.top, 26)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Filter strip

/// "All" + one chip per category; scrolls sideways, keeps the selected chip centred.
struct CategoryFilterStrip: View {
    let categories: [CalCategory]
    @Binding var selection: CalCategory.ID?
    @Environment(\.clock) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let allID = "__all__"

    var scrolls = true

    var body: some View {
        Group {
            if scrolls {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) { chips }
                        .scrollIndicators(.hidden)
                        .onChange(of: selection) { _, value in
                            withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) {
                                proxy.scrollTo(value ?? Self.allID, anchor: .center)
                            }
                        }
                }
            } else {
                chips.fixedSize().frame(minWidth: 0, maxWidth: .infinity, alignment: .leading).clipped()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(TasksCopy.taskCategories)
    }

    private var chips: some View {
        HStack(spacing: 8) {
            chip(id: nil, title: TasksCopy.all, dot: nil)
            ForEach(categories.sorted { $0.order < $1.order }) { category in
                chip(id: category.id, title: category.localizedName(locale: clock.locale), dot: category.color)
            }
        }
        // Gutter on the left; 20 pt after the last chip (prototype gap 8 + 12).
        .padding(.horizontal, CalMetrics.gutter)
    }

    private func chip(id: CalCategory.ID?, title: String, dot: Color?) -> some View {
        let isOn = selection == id
        return Button {
            if !isOn { selection = id }
        } label: {
            Chip(title, dot: dot, isOn: isOn)
                // 36 pt chip in a 44 pt hit area.
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(.calPress)
        .id(id ?? Self.allID)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: - Pick a date

/// "Pick a date…": a big calendar straight on the sheet, plus Someday. Picking moves the task.
struct DatePickSheet: View {
    let task: CalTask
    let onPick: (Date?) -> Void

    @Environment(\.clock) private var clock
    @Environment(\.dismiss) private var dismiss
    @State private var day: Date
    /// The sheet is as tall as its content (grows with Dynamic Type; scrolls past the screen).
    @State private var contentHeight: CGFloat = 560

    init(task: CalTask, today: Date, onPick: @escaping (Date?) -> Void) {
        self.task = task
        self.onPick = onPick
        _day = State(initialValue: task.dueDay ?? today)
    }

    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .presentationDetents([.height(contentHeight)])
        .presentationCornerRadius(CalRadius.sheet)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                CircleButton("x", label: TasksCopy.close) { dismiss() }
                    .accessibilityIdentifier(CalA11yID.pickDateClose)
                Spacer()
                Button { onPick(nil) } label: {
                    Chip(TasksCopy.someday, icon: "moon", isOn: task.dueDay == nil, style: .prop)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.calPress)
                .accessibilityIdentifier(CalA11yID.pickDateSomeday)
                // A Someday task starts on today, which the calendar can't "change" to: confirm it here.
                if task.dueDay == nil {
                    CircleButton("check", style: .go, label: TasksCopy.moveToThisDay) {
                        onPick(day)
                    }
                    .accessibilityIdentifier(CalA11yID.pickDateConfirm)
                }
            }
            .padding(.horizontal, -4)
            Text(TasksCopy.moveTitle(task.title))
                .calFont(.title)
                .foregroundStyle(CalColor.text)
                .lineLimit(2)
                .padding(.top, 18)
            DatePicker(selection: $day, displayedComponents: .date) {
                Text(TasksCopy.dueDay)
            }
            .datePickerStyle(.graphical)
            .labelsHidden()
            .tint(CalColor.sun)
            .environment(\.calendar, clock.calendar)
            .environment(\.locale, clock.locale)
            .environment(\.timeZone, clock.calendar.timeZone)
            .padding(.top, 8)
            .onChange(of: day) { _, value in onPick(value) }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 28)
    }
}

// MARK: - Previews

#Preview("Tasks") {
    TasksView()
        .environment(\.calendarStore, InMemoryStore.preview())
        .environment(\.clock, .preview)
        .environment(\.prefsStore, PrefsStore(.preview))
        .background(CalColor.bg)
        .toastHost()
        .preferredColorScheme(.dark)
}

#Preview("Tasks · light") {
    TasksView()
        .environment(\.calendarStore, InMemoryStore.preview())
        .environment(\.clock, .preview)
        .environment(\.prefsStore, PrefsStore(.preview))
        .background(CalColor.bg)
        .toastHost()
        .preferredColorScheme(.light)
}
