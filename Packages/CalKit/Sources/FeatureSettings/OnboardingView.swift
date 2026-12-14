import SwiftUI
import CalCore
import CalDesign

/// The four welcome screens (owner-approved, canvas "온보딩 시안" › 모션 명세):
/// 1. the day in a sentence, 2. the three views, 3. the user's calendars, 4. Sign in with Apple and
/// notifications. Finishing, or Skip on steps 1–3, calls `account.finishOnboarding()`.
///
/// Fixed chrome: the step dots, Skip and the bottom buttons never move with the page. Only the step
/// content slides (in from +28 pt with a fade, out to −28 pt) or follows the finger 1:1 when swiped.
/// Skip fades out on the last step; the buttons only cross-fade their labels. Permissions are asked
/// only from their own controls: calendar access from "Connect calendars", notifications from the
/// switch (the same switch as Settings › Notifications). Location is never asked here.
public struct OnboardingView: View {
    typealias Step = OnboardingStep

    @State private var model: OnboardingModel
    /// The page's horizontal offset while a swipe is in progress.
    @State private var drag: CGFloat = 0
    @State private var pageWidth: CGFloat = 360
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.clock) private var clock
    @Environment(\.settingsStaticRender) private var staticRender
    @Environment(AccountStore.self) private var account: AccountStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.settingsServices) private var services
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase

    public init() { _model = State(initialValue: OnboardingModel()) }
    init(step: Step) { _model = State(initialValue: OnboardingModel(step: step)) }

    private var step: Step { model.step }

    public var body: some View {
        let copy = clock.copy
        VStack(spacing: 0) {
            header(copy)
            page(copy)
            buttons(copy)
        }
        .padding(.horizontal, CalMetrics.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Flat, as in the approved design (no sun glow).
        .background { ScreenBackground().ignoresSafeArea() }
        .task { if !staticRender { await model.appear(services) } }
        .onChange(of: scenePhase) { _, phase in
            // Back from iOS Settings: the switch shows what iOS now allows.
            if phase == .active { Task { await model.notifications.checkNotifications(services) } }
        }
    }

    // MARK: Fixed chrome

    private func header(_ copy: Copy) -> some View {
        HStack(spacing: 0) {
            StepDots(count: Step.allCases.count, current: step.rawValue)
                .accessibilityLabel(copy("Step %1$lld of %2$lld", step.rawValue + 1, Step.allCases.count))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: if let next = step.next { move(to: next) }
                    case .decrement: if let previous = step.previous { move(to: previous) }
                    @unknown default: break
                    }
                }
            Spacer(minLength: 12)
            // Fades out on the last step (gone, not just clear); never slides with the page.
            ZStack(alignment: .trailing) {
                if step.showsSkip {
                    QuietButton(title: copy("Skip"), action: finish)
                        .accessibilityIdentifier(CalA11yID.onboardingSkip)
                        .transition(.opacity)
                }
            }
            .padding(.trailing, -16)
            .animation(.easeOut(duration: 0.2), value: step.showsSkip)
        }
        .frame(minHeight: 44)
        .padding(.top, 8)
    }

    /// One primary and one quiet button for every step, so they stay in place: only labels change.
    private func buttons(_ copy: Copy) -> some View {
        let primary = primaryButton(copy)
        let secondary = secondaryButton(copy)
        return VStack(spacing: 8) {
            WideSunButton(title: primary.title, action: primary.action)
                .accessibilityIdentifier(primary.id)
                .disabled(model.calendars == .asking && step == .calendars)
            ZStack {
                if let secondary {
                    QuietButton(title: secondary.title, action: secondary.action)
                        .accessibilityIdentifier(secondary.id)
                        .transition(.opacity)
                }
            }
            .frame(minHeight: 44)
        }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .easeOut(duration: 0.18), value: primary.title)
        .animation(.easeOut(duration: 0.2), value: secondary?.title)
        .frame(maxWidth: .infinity)
        .padding(.top, 20)
        .padding(.bottom, 4)
    }

    private struct ButtonSpec {
        var title: String
        var id: String
        var action: () -> Void
    }

    private func primaryButton(_ copy: Copy) -> ButtonSpec {
        switch step {
        case .intro, .views:
            ButtonSpec(title: copy("Continue"), id: CalA11yID.onboardingContinue) { advance() }
        case .calendars where !model.calendars.isAnswered:
            ButtonSpec(title: copy("Connect calendars"), id: CalA11yID.onboardingConnect) { connect() }
        case .calendars:
            ButtonSpec(title: copy("Continue"), id: CalA11yID.onboardingContinue) { advance() }
        case .finish:
            ButtonSpec(title: copy("Start planning"), id: CalA11yID.onboardingStart) { finish() }
        }
    }

    private func secondaryButton(_ copy: Copy) -> ButtonSpec? {
        guard step == .calendars, !model.calendars.isAnswered else { return nil }
        return ButtonSpec(title: copy("Not now"), id: CalA11yID.onboardingNotNow) { advance() }
    }

    // MARK: The moving page

    private func page(_ copy: Copy) -> some View {
        ZStack {
            // The offset sits inside the identity, so the leaving page keeps where the finger left it.
            OnboardingPage(step: step, model: model, forward: model.forward, copy: copy)
                .offset(x: drag)
                .id(step)
                .transition(removal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .contentShape(Rectangle())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = max($0, 1) }
        .simultaneousGesture(swipe)
    }

    /// The leaving page slides 28 pt the way the user is going and fades; the arriving one animates
    /// itself in (`Entrance`), so its picture, title and words can stagger.
    private var removal: AnyTransition {
        if reduceMotion { return .asymmetric(insertion: .identity, removal: .opacity) }
        return .asymmetric(insertion: .identity,
                           removal: .offset(x: model.forward ? -28 : 28).combined(with: .opacity))
    }

    /// Follows the finger 1:1 (rubber-band past the first and last step); on release the predicted
    /// end decides next / previous / back. A swipe can be caught again while it settles.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { value in
                let dx = value.translation.width
                guard abs(dx) > abs(value.translation.height) || drag != 0 else { return }
                let blocked = (dx < 0 && step.next == nil) || (dx > 0 && step.previous == nil)
                drag = blocked ? dx * 0.22 : dx
            }
            .onEnded { value in
                let predicted = value.predictedEndTranslation.width
                let threshold = pageWidth * 0.32
                if drag < 0, predicted < -threshold || drag < -pageWidth * 0.5, let next = step.next {
                    move(to: next)
                } else if drag > 0, predicted > threshold || drag > pageWidth * 0.5, let previous = step.previous {
                    move(to: previous)
                } else {
                    withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.86)) { drag = 0 }
                }
            }
    }

    // MARK: Actions

    private func advance() {
        if let next = step.next { move(to: next) }
    }

    private func move(to next: Step) {
        guard next != step else { return }
        CalHaptics.tap(enabled: prefsStore.prefs.haptics)
        let animate: @MainActor () -> Void = {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.86)) {
                model.go(to: next)
                drag = 0
            }
        }
        // The leaving page's transition is the one it was last drawn with: when the direction
        // turns, draw it once with the new direction before it leaves.
        let forward = next.rawValue > step.rawValue
        if forward == model.forward { animate() } else {
            model.aim(at: next)
            DispatchQueue.main.async { animate() }
        }
    }

    private func connect() {
        Task {
            await model.connectCalendars(services)
            if model.calendars == .connected { CalHaptics.success(enabled: prefsStore.prefs.haptics) }
        }
    }

    private func finish() {
        CalHaptics.success(enabled: prefsStore.prefs.haptics)
        withAnimation(.smooth(duration: 0.35)) { account?.finishOnboarding() }
    }

    /// Whether plans go to iCloud on this iPhone (an iCloud account with iCloud on for Cal).
    static func usesICloud(_ status: SyncStatus) -> Bool { OnboardingModel.usesICloud(status) }

    /// The note under Sign in with Apple. Only claims iCloud when it's on.
    static func appleStepBody(_ copy: Copy, iCloud: Bool) -> String { OnboardingModel.appleStepBody(copy, iCloud: iCloud) }
}

// MARK: - One step's content

/// Picture, title and body (and the step's own controls). At accessibility text sizes the picture
/// goes and the words scroll; the buttons below stay put either way.
private struct OnboardingPage: View {
    let step: OnboardingStep
    let model: OnboardingModel
    let forward: Bool
    let copy: Copy

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.clock) private var clock

    var body: some View {
        if typeSize.isAccessibilitySize {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    words.padding(.top, 12)
                    controls
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                FittedArt(size: art.size) { art.view }
                    .entrance(order: 0, forward: forward)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                words
                controls
            }
        }
    }

    private var title: String {
        switch step {
        case .intro: copy("Your day, in a sentence.")
        case .views: copy("Three views. That’s it.")
        case .calendars: copy("Bring your calendars.")
        case .finish: copy("Two last things.")
        }
    }

    private var bodyText: String? {
        switch step {
        case .intro: copy("Weather and your plans, read in one line. Each colored bar is an event.")
        case .views: copy("The same plans, seen now, by the month, and as a list.")
        case .calendars: copy("See and edit events from the Calendar app on your iPhone, right in Cal.")
        case .finish: nil
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .calFont(.headline)
                .foregroundStyle(CalColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .entrance(order: 1, forward: forward)
            if let bodyText {
                Text(bodyText)
                    .calFont(.body)
                    .foregroundStyle(CalColor.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .entrance(order: 2, forward: forward)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var controls: some View {
        switch step {
        case .calendars: CalendarsResult(model: model, copy: copy)
        case .finish: FinishControls(model: model, copy: copy).entrance(order: 3, forward: forward)
        default: EmptyView()
        }
    }

    private var art: (size: CGSize, view: AnyView) {
        switch step {
        case .intro: (CGSize(width: 340, height: 300), AnyView(IntroArt(copy: copy)))
        case .views: (CGSize(width: 340, height: 300), AnyView(ViewsArt(copy: copy)))
        case .calendars: (CGSize(width: 340, height: 214), AnyView(CalendarsArt(model: model, copy: copy)))
        case .finish: (CGSize(width: 340, height: 132), AnyView(BannerArt(model: model, copy: copy)))
        }
    }
}

/// The step's picture, drawn at a fixed size and only scaled to the room it has (up to 1.1× on the
/// largest iPhones): no reflow while it animates. Hidden when it would be smaller than 55 %.
private struct FittedArt<Content: View>: View {
    let size: CGSize
    @ViewBuilder var content: Content
    @State private var room = CGSize(width: 340, height: 300)

    var body: some View {
        let scale = min(1.1, room.width / size.width, (room.height - 24) / size.height)
        Color.clear
            .overlay {
                if scale >= 0.55 {
                    content
                        .frame(width: size.width, height: size.height)
                        .dynamicTypeSize(.large)   // a picture: its words don't reflow
                        .scaleEffect(scale)
                        .frame(width: size.width * scale, height: size.height * scale)
                }
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { room = $0 }
    }
}

// MARK: - Entrance (the arriving page staggers in)

private struct Entrance: ViewModifier {
    let order: Int
    let forward: Bool
    @State private var shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(order: Int, forward: Bool, shown: Bool) {
        self.order = order
        self.forward = forward
        _shown = State(initialValue: shown)
    }

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(x: shown || reduceMotion ? 0 : (forward ? 28 : -28))
            .onAppear {
                guard !shown else { return }
                // Picture 0 ms → title +40 → body +80 (spring 0.5 / 0.86); Reduce Motion: 0.2 s fade.
                let animation: Animation = reduceMotion
                    ? .easeOut(duration: 0.2)
                    : .spring(response: 0.5, dampingFraction: 0.86).delay(Double(order) * 0.04)
                withAnimation(animation) { shown = true }
            }
    }
}

private struct EntranceHost: ViewModifier {
    let order: Int
    let forward: Bool
    @Environment(\.settingsStaticRender) private var staticRender

    func body(content: Content) -> some View {
        content.modifier(Entrance(order: order, forward: forward, shown: staticRender))
    }
}

extension View {
    fileprivate func entrance(order: Int, forward: Bool) -> some View {
        modifier(EntranceHost(order: order, forward: forward))
    }
}

// MARK: - Fixed chrome pieces

private struct StepDots: View {
    var count: Int
    var current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == current ? CalColor.sun : CalColor.bg4)
                    .frame(width: i == current ? 18 : 6, height: 6)
            }
        }
        // Only the active dot's width changes (spring 0.5 / 0.86); the row never moves.
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: current)
        .frame(minHeight: 44)
        .accessibilityElement()
    }
}

/// The primary action, full width. Its label cross-fades between steps; the capsule stays put.
private struct WideSunButton: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .calFont(.bodyStrong)
                .foregroundStyle(CalColor.ink)
                .multilineTextAlignment(.center)
                .contentTransition(.opacity)
                .padding(.horizontal, 22)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(CalColor.sunFill))
                .contentShape(Capsule())
        }
        .buttonStyle(.calPress)
    }
}

// MARK: - Step 1 · the day in a sentence

/// A sample Today headline, written word by word with its beads dropping in, as Today writes it
/// (real copy from `TodayCopy`: a clear day, three events). Every few seconds a fourth event
/// arrives and leaves again: a bar is an event.
private struct IntroArt: View {
    let copy: Copy
    @Environment(\.clock) private var clock
    @Environment(\.settingsStaticRender) private var staticRender
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var extra = false

    private static let colors = [CalColor.coral, CalColor.blue, CalColor.lilac, CalColor.green]
    private static let lengths: [CGFloat] = [10, 15, 26, 15]

    var body: some View {
        let sample = IntroSample(clock: clock, events: extra ? 4 : 3)
        VStack(alignment: .leading, spacing: 16) {
            AnimatedSentence(sample: sample, marks: marks)
                .padding(.horizontal, 20)
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: CalRadius.card, style: .continuous).fill(CalColor.bg3))
                .overlay(RoundedRectangle(cornerRadius: CalRadius.card, style: .continuous).strokeBorder(CalColor.cardEdge))
            MiniWeek(beads: [0: [0], 1: [1, 2], 2: Array(0..<(extra ? 4 : 3)), 4: [1], 5: [3]], landing: nil)
                .padding(.horizontal, 6)
        }
        .frame(maxHeight: .infinity, alignment: .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(IntroSample(clock: clock, events: 3).spoken)
        .task {
            guard !staticRender, !reduceMotion else { return }
            try? await Task.sleep(for: .seconds(2.6))
            while !Task.isCancelled {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { extra.toggle() }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private var marks: [BeadMark] {
        (0..<(extra ? 4 : 3)).map { BeadMark(id: "e\($0)", color: Self.colors[$0], kind: .bar(length: Self.lengths[$0])) }
    }
}

/// The sample headline's pieces (weather line, then the events line), in the user's language.
private struct IntroSample {
    let pieces: [TodayCopy.Piece]
    let spoken: String
    let eventCount: Int

    init(clock: Clock, events: Int) {
        let words = TodayCopy(clock: clock)
        let today = clock.startOfDay(clock.now())
        let forecast = DayForecast(on: today, calendar: clock.calendar, sky: .clear, highC: 21, lowC: 12)
        pieces = words.weatherShort(WeatherContext(forecast: forecast), day: today, today: today, hour: 9)
            + [.lineBreak] + words.eventsLine(events: events, day: today, today: today)
        spoken = TodayCopy.plainText(pieces)
        eventCount = events
    }
}

/// The sentence, one inline view per word, so each word can rise in on its own beat (55 ms apart);
/// the beads drop in after the words before them (spring 0.38 / 0.6).
private struct AnimatedSentence: View {
    let sample: IntroSample
    let marks: [BeadMark]

    var body: some View {
        let (tokens, kinds) = Self.tokens(sample.pieces)
        SentenceHeadline(tokens) { id in
            if let kind = kinds[id] {
                switch kind {
                case .icon(let order):
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 23))
                        .foregroundStyle(CalColor.sun)
                        .frame(width: 27, height: 27)
                        .offset(y: -2)
                        .modifier(Pop(order: order, spin: true))
                case .word(let text, let muted, let order):
                    Text(text)
                        .calFont(.headline)
                        .foregroundStyle(muted ? CalColor.textMuted : CalColor.text)
                        .modifier(Rise(order: order))
                case .beads(let order):
                    BeadRow(marks, scale: .headline)
                        .padding(.leading, 2)
                        .modifier(Pop(order: order, spin: false))
                case .count(let order):
                    Text(Self.countText(sample.pieces))
                        .calFont(.headline)
                        .foregroundStyle(CalColor.text)
                        .contentTransition(.numericText(value: Double(sample.eventCount)))
                        .modifier(Rise(order: order))
                }
            }
        }
    }

    enum Kind {
        case icon(Int), word(String, muted: Bool, order: Int), beads(Int), count(Int)
    }

    static func countText(_ pieces: [TodayCopy.Piece]) -> String {
        for piece in pieces { if case let .count(text, _, _, suffix) = piece { return text + suffix } }
        return ""
    }

    /// Every word becomes its own inline view; ids are positional so updates animate in place.
    static func tokens(_ pieces: [TodayCopy.Piece]) -> ([SentenceToken], [String: Kind]) {
        var kinds: [String: Kind] = ["icon": .icon(0)]
        var order = 1
        var out: [SentenceToken] = [.custom(id: "icon")]
        func token(_ piece: TodayCopy.Piece) -> [SentenceToken] {
            switch piece {
            case .words(let text, let muted):
                return text.split(separator: " ").map { word in
                    let id = "w\(order)"
                    kinds[id] = .word(String(word), muted: muted, order: order)
                    order += 1
                    return .custom(id: id)
                }
            case .eventBeads, .taskRings:
                kinds["beads"] = .beads(order); order += 1
                return [.custom(id: "beads")]
            case .count:
                kinds["count"] = .count(order); order += 1
                return [.custom(id: "count")]
            case .lineBreak:
                return [.lineBreak]
            }
        }
        var afterCount = false
        for group in TodayHeadline.grouped(pieces) {
            switch group {
            case .single(let piece):
                // The few words after an event count ("바쁜 하루예요.") wrap as one piece, as on Today.
                if afterCount, case .words(let text, _) = piece, text.split(separator: " ").count <= 4 {
                    out.append(.phrase(token(piece)))
                } else {
                    out += token(piece)
                }
                afterCount = piece.isCount
            case .pair(let a, let b):
                out.append(.phrase(token(a) + token(b)))
                afterCount = b.isCount
            }
        }
        return (out, kinds)
    }
}

/// A word rising in: y +14 → 0 with a fade, 180 ms in, then 55 ms per word.
private struct Rise: ViewModifier {
    let order: Int
    @State private var shown = false
    @Environment(\.settingsStaticRender) private var staticRender
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let on = shown || staticRender
        content
            .opacity(on ? 1 : 0)
            .offset(y: on || reduceMotion ? 0 : 14)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.2)
                              : .spring(response: 0.5, dampingFraction: 0.86).delay(0.18 + Double(order) * 0.055)) { shown = true }
            }
    }
}

/// Beads (or the sun) dropping in with a small bounce.
private struct Pop: ViewModifier {
    let order: Int
    let spin: Bool
    @State private var shown = false
    @Environment(\.settingsStaticRender) private var staticRender
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let on = shown || staticRender || reduceMotion
        content
            .scaleEffect(on ? 1 : 0.3)
            .rotationEffect(.degrees(on || !spin ? 0 : -50))
            .offset(y: on || spin ? 0 : -16)
            .opacity(shown || staticRender ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.2)
                              : .spring(response: 0.38, dampingFraction: 0.6).delay(0.18 + Double(order) * 0.055)) { shown = true }
            }
    }
}

/// A week under the sentence: weekday letters, dates, today ringed, mini beads under the days.
private struct MiniWeek: View {
    /// Day index (0–6) → which of the four sample colours sit under it.
    let beads: [Int: [Int]]
    /// While the calendars step's beads are in flight: those days are left empty.
    let landing: Set<Int>?
    @Environment(\.clock) private var clock

    static let colors = [CalColor.coral, CalColor.blue, CalColor.lilac, CalColor.green]
    static let todayIndex = 2

    var body: some View {
        let days = Self.days(clock)
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                VStack(spacing: 6) {
                    Text(days[i].letter)
                        .font(CalFont.font(.text, size: 12, weight: .medium))
                        .foregroundStyle(CalColor.text3)
                    Text(days[i].number)
                        .font(CalFont.font(.text, size: 15, weight: i == Self.todayIndex ? .semibold : .medium))
                        .foregroundStyle(i == Self.todayIndex ? CalColor.text : CalColor.text2)
                        .frame(width: 32, height: 32)
                        .overlay {
                            if i == Self.todayIndex { Circle().strokeBorder(CalColor.sun, lineWidth: 1.6) }
                        }
                    HStack(spacing: 3) {
                        ForEach(beads[i] ?? [], id: \.self) { c in
                            Capsule().fill(Self.colors[c % 4]).frame(width: 7, height: 4)
                                .transition(.scale(scale: 0.2).combined(with: .opacity))
                        }
                    }
                    .frame(height: 5)
                    .opacity(landing?.contains(i) == true ? 0 : 1)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(CalColor.bg3.opacity(0.7)))
    }

    /// Seven days around today (today third), in the user's language.
    static func days(_ clock: Clock) -> [(letter: String, number: String)] {
        var calendar = clock.calendar
        calendar.locale = clock.locale
        let today = clock.startOfDay(clock.now())
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { i in
            let day = calendar.date(byAdding: .day, value: i - todayIndex, to: today) ?? today
            let weekday = calendar.component(.weekday, from: day)
            return (symbols[(weekday - 1) % symbols.count], "\(calendar.component(.day, from: day))")
        }
    }
}

// MARK: - Step 2 · three views

/// One set of marks that changes shape as the views change (matched geometry): event bars on Today,
/// small beads in the month, rings in Tasks. Moves on its own every 2.7 s; a tap on a tab shows that
/// view and pauses for 6 s. VoiceOver and Reduce Motion: no automatic change, the tabs are buttons.
private struct ViewsArt: View {
    let copy: Copy
    @Namespace private var ns
    @State private var view = 0
    @State private var pausedUntil = Date.distantPast
    @Environment(\.settingsStaticRender) private var staticRender
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private static let colors = [CalColor.coral, CalColor.blue, CalColor.lilac]
    private let morph = Animation.spring(response: 0.55, dampingFraction: 0.82)

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: CalRadius.card, style: .continuous).fill(CalColor.bg3)
                Group {
                    switch view {
                    case 0: todayLayout
                    case 1: monthLayout
                    default: tasksLayout
                    }
                }
                .padding(18)
            }
            .frame(height: 196)
            .accessibilityHidden(true)
            tabs
            Text(caption)
                .calFont(.meta)
                .foregroundStyle(CalColor.text2)
                .contentTransition(.opacity)
                .frame(maxWidth: .infinity)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .task {
            guard !staticRender, !reduceMotion, !voiceOver else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.7))
                guard Date() >= pausedUntil else { continue }
                withAnimation(morph) { view = (view + 1) % 3 }
            }
        }
    }

    private var caption: String {
        switch view {
        case 0: copy("Today · what’s on, at a glance")
        case 1: copy("Calendar · scan the month, tap a day")
        default: copy("Tasks · dated or someday, all in one place")
        }
    }

    private func mark(_ i: Int, _ kind: Int) -> some View {
        // kind 0: a tall bar (Today), 1: a small bead (month), 2: a ring (Tasks).
        let size: CGSize = [CGSize(width: 6, height: 38), CGSize(width: 10, height: 5), CGSize(width: 16, height: 16)][kind]
        return ZStack {
            Capsule().fill(Self.colors[i]).opacity(kind == 2 ? 0 : 1)
            Circle().strokeBorder(Self.colors[i], lineWidth: 2.2).opacity(kind == 2 ? 1 : 0)
        }
        .frame(width: size.width, height: size.height)
        .matchedGeometryEffect(id: "mark\(i)", in: ns)
    }

    private func line(_ width: CGFloat, strong: Bool = true) -> some View {
        Capsule().fill(strong ? CalColor.bg4 : CalColor.bg2).frame(width: width, height: 8)
    }

    private var todayLayout: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(0..<3, id: \.self) { i in
                HStack(spacing: 12) {
                    mark(i, 0)
                    VStack(alignment: .leading, spacing: 8) {
                        line([120, 92, 136][i])
                        line(54, strong: false)
                    }
                }
                .frame(height: 40)
            }
        }
    }

    private var monthLayout: some View {
        VStack(spacing: 9) {
            ForEach(0..<5, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { col in
                        let n = row * 7 + col
                        VStack(spacing: 4) {
                            Circle().fill(n == 9 ? CalColor.sun : CalColor.bg4)
                                .frame(width: n == 9 ? 9 : 5, height: n == 9 ? 9 : 5)
                                .frame(width: 9, height: 9)
                            if let i = [9: 0, 16: 1, 24: 2][n] { mark(i, 1) } else { Color.clear.frame(width: 10, height: 5) }
                        }
                        // Every cell the same height, so the rows sit evenly whether or not a day has a bead.
                        .frame(maxWidth: .infinity, minHeight: 20, maxHeight: 20, alignment: .top)
                    }
                }
            }
        }
        .padding(.top, 6)
    }

    private var tasksLayout: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(0..<3, id: \.self) { i in
                HStack(spacing: 12) {
                    mark(i, 2)
                    line([150, 104, 128][i])
                }
            }
            HStack(spacing: 12) {
                Circle().strokeBorder(CalColor.bg4, lineWidth: 2.2).frame(width: 16, height: 16)
                line(88, strong: false)
            }
        }
        .padding(.top, 8)
    }

    private var tabs: some View {
        let names = [("sunf", copy("Today")), ("cal", copy("Calendar")), ("tasks", copy("Tasks"))]
        return HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { i in
                Button {
                    pausedUntil = Date().addingTimeInterval(6)
                    withAnimation(morph) { view = i }
                } label: {
                    HStack(spacing: 6) {
                        CalIcon(names[i].0, size: 18)
                        if view == i {
                            Text(names[i].1).calFont(.metaStrong).lineLimit(1).fixedSize()
                        }
                    }
                    .foregroundStyle(view == i ? CalColor.text : CalColor.text2)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background {
                        if view == i {
                            Capsule().fill(CalColor.glassPill).matchedGeometryEffect(id: "tab", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(names[i].1)
                .accessibilityAddTraits(view == i ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(CalColor.bg3))
    }
}

// MARK: - Step 3 · your calendars

/// "Calendar on iPhone" and three of its calendars; their events fly into the week as beads
/// (an arc, 90 ms apart). Once connected the chips are the user's own calendars, with a check.
private struct CalendarsArt: View {
    let model: OnboardingModel
    let copy: Copy
    @Environment(\.settingsServices) private var services
    @Environment(\.clock) private var clock
    @Environment(\.settingsStaticRender) private var staticRender
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    /// Bead flights: from chip → to day of the week.
    private static let flights: [(chip: Int, day: Int)] = [(0, 0), (1, 1), (2, 2), (0, 2), (1, 4), (2, 5)]

    var body: some View {
        let chips = chipList
        VStack(alignment: .leading, spacing: 12) {
            Text(copy("Calendar on iPhone"))
                .calFont(.metaStrong)
                .foregroundStyle(CalColor.text2)
                .padding(.leading, 4)
            HStack(spacing: 8) {
                ForEach(chips.indices, id: \.self) { i in
                    HStack(spacing: 7) {
                        if model.calendars == .connected {
                            CalIcon("check", size: 14, stroke: 2.4).foregroundStyle(CalColor.sun)
                                .transition(.scale(scale: 0.4).combined(with: .opacity))
                        } else {
                            Circle().fill(chips[i].color).frame(width: 8, height: 8)
                        }
                        Text(chips[i].title)
                            .calFont(.metaStrong)
                            .foregroundStyle(CalColor.text)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(Capsule().fill(CalColor.bg3))
                }
            }
            .animation(.easeOut(duration: 0.38), value: model.calendars)
            .padding(.bottom, 44)   // room for the beads' arc
            MiniWeek(beads: [0: [0], 1: [1], 2: [2, 0], 4: [1], 5: [2]],
                     landing: landed ? nil : Set(Self.flights.map(\.day)))
                .overlay(alignment: .topLeading) { flightsLayer(chips) }
        }
        .frame(height: 214, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(copy("Calendar on iPhone") + ": " + chips.map(\.title).joined(separator: ", "))
        .onAppear {
            guard !staticRender, !reduceMotion else { landed = true; return }
            landed = false
            Task {
                try? await Task.sleep(for: .seconds(0.55 + 0.09 * Double(Self.flights.count) + 0.9))
                landed = true
            }
        }
    }

    /// Beads in flight from the chips (y 48) to the week (y ~ 236), drawn over the picture.
    private func flightsLayer(_ chips: [(title: String, color: Color)]) -> some View {
        let chipWidth = (340 - 16) / 3.0
        let dayWidth = 340 / 7.0
        return ZStack(alignment: .topLeading) {
            if !landed {
                ForEach(Self.flights.indices, id: \.self) { k in
                    let f = Self.flights[k]
                    let start = CGPoint(x: CGFloat(f.chip) * (chipWidth + 8) + 16, y: -74)
                    let end = CGPoint(x: CGFloat(f.day) * dayWidth + dayWidth / 2 - 3.5, y: 77)
                    Flight(chipColor: MiniWeek.colors[f.chip % 4], start: start, end: end, delay: 0.55 + 0.09 * Double(k))
                }
            }
        }
        .allowsHitTesting(false)
    }

    /// The user's calendars once connected (their own colours), else localized samples.
    private var chipList: [(title: String, color: Color)] {
        // The same calendars the result line counts (birthdays and holidays included), writable first.
        let own = model.calendars == .connected
            ? services.calendars().sorted { !$0.isReadOnly && $1.isReadOnly } : []
        let source = own.isEmpty ? SettingsCalendar.samples(locale: clock.locale) : own
        // The sample chips use the week's bead colours, so each bead lands in its chip's colour.
        let fallback = Array(MiniWeek.colors.prefix(3))
        return source.prefix(3).enumerated().map { i, c in
            (c.title, own.isEmpty ? fallback[i] : (Color(hexString: c.colorHex) ?? fallback[i]))
        }
    }
}

/// One bead's arc: x linear, y lifted 26 pt at the top of the arc; lands with a squash.
private struct Flight: View {
    let chipColor: Color
    let start: CGPoint
    let end: CGPoint
    let delay: Double
    @State private var progress: CGFloat = 0

    var body: some View {
        Capsule().fill(chipColor)
            .frame(width: 7, height: 4)
            .modifier(Arc(progress: progress, start: start, end: end))
            .onAppear {
                withAnimation(.timingCurve(0.3, 0.1, 0.3, 1, duration: 0.9).delay(delay)) { progress = 1 }
            }
    }

    struct Arc: ViewModifier, Animatable {
        var progress: CGFloat
        let start: CGPoint
        let end: CGPoint
        var animatableData: CGFloat {
            get { progress }
            set { progress = newValue }
        }

        func body(content: Content) -> some View {
            let p = progress
            let x = start.x + (end.x - start.x) * p
            let y = start.y + (end.y - start.y) * p - 26 * 4 * p * (1 - p)
            let squash = p > 0.92 ? 1 + (1 - p) * 3 : 1
            content
                .scaleEffect(x: squash, y: 1 / squash)
                .opacity(p < 0.02 ? 0 : 1)
                .offset(x: x, y: y)
        }
    }
}

/// Under the calendars step's words, once answered.
private struct CalendarsResult: View {
    let model: OnboardingModel
    let copy: Copy
    @Environment(\.settingsServices) private var services

    var body: some View {
        let count = model.calendars == .connected ? services.calendars().count : 0
        ZStack(alignment: .leading) {
            if let line = OnboardingModel.calendarsResult(model.calendars, count: count, copy: copy) {
                let ok = model.calendars == .connected
                HStack(spacing: 10) {
                    CalIcon(ok ? "check" : "cal", size: 18, stroke: ok ? 2.4 : 1.8)
                        .foregroundStyle(ok ? CalColor.sun : CalColor.text3)
                    Text(line)
                        .calFont(.callout)
                        .foregroundStyle(ok ? CalColor.text : CalColor.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 14)
                .transition(.opacity.combined(with: .offset(y: 6)))
                .accessibilityElement(children: .combine)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: model.calendars)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Step 4 · Sign in with Apple and notifications

/// What the switch brings: the 7:30 summary arrives as a banner (ghosted while off; it drops in
/// when notifications go on).
private struct BannerArt: View {
    let model: OnboardingModel
    let copy: Copy
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.clock) private var clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let on = model.notificationsOn(prefsStore.prefs)
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(CalColor.sunFill)
                .frame(width: 38, height: 38)
                .overlay { CalIcon("sunf", size: 22).foregroundStyle(CalColor.ink) }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(verbatim: "Cal").font(CalFont.font(.text, size: 15, weight: .semibold))
                    Spacer()
                    Text(clock.format.time(minutes: 450))
                        .font(CalFont.font(.text, size: 13, weight: .medium))
                        .foregroundStyle(CalColor.text3)
                }
                Text(IntroSample(clock: clock, events: 3).spoken)
                    .font(CalFont.font(.text, size: 15, weight: .medium))
                    .foregroundStyle(CalColor.text)
                    .lineLimit(2)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(CalColor.bg3))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(CalColor.cardEdge))
        .opacity(on ? 1 : 0.4)
        .offset(y: on || reduceMotion ? 0 : -10)
        .scaleEffect(on || reduceMotion ? 1 : 0.97)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.72), value: on)
        .frame(maxHeight: .infinity, alignment: .center)
        .accessibilityHidden(true)
    }
}

private struct FinishControls: View {
    let model: OnboardingModel
    let copy: Copy
    @Environment(AccountStore.self) private var account: AccountStore?
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.clock) private var clock
    @Environment(\.settingsServices) private var services

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let account, !account.isSignedIn {
                AppleSignInButton(account: account, height: 52)
            } else {
                HStack(spacing: 10) {
                    CalIcon("apple", size: 20)
                    Text(copy("Signed in with Apple")).calFont(.bodyStrong)
                    CalIcon("check", size: 18, stroke: 2.4).foregroundStyle(CalColor.sun)
                }
                .foregroundStyle(CalColor.text)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(CalColor.bg3))
                .accessibilityElement(children: .combine)
            }
            Note(OnboardingModel.appleStepBody(copy, iCloud: OnboardingModel.usesICloud(services.syncStatus())))
                .padding(.horizontal, 6)
            SwitchRow(icon: "bell", title: copy("Notifications"),
                      subtitle: model.notificationsSubtitle(prefsStore.prefs, clock: clock),
                      isOn: Binding(get: { model.notificationsOn(prefsStore.prefs) },
                                    set: { on in
                                        model.setNotifications(on, prefsStore: prefsStore, services: services)
                                        CalHaptics.tap(enabled: prefsStore.prefs.haptics)
                                    }))
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(CalColor.bg3))
                .accessibilityIdentifier(CalA11yID.onboardingNotifications)
                .padding(.top, 8)
        }
        .padding(.top, 16)
    }
}

private extension TodayCopy.Piece {
    var isCount: Bool { if case .count = self { true } else { false } }
}

private extension Color {
    /// "#RRGGBB" (EventKit calendar colours as `SettingsCalendar` carries them).
    init?(hexString: String) {
        let digits = hexString.hasPrefix("#") ? String(hexString.dropFirst()) : hexString
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(hex: value)
    }
}

// MARK: - Presenting

extension View {
    /// Shows the welcome screens over the app until `account.hasOnboarded`. Put it on the root view,
    /// inside the environment that provides `\.prefsStore`, `\.clock` and `\.settingsServices`.
    /// - Parameter ready: false while the data layer is still opening at launch; onboarding waits
    ///   for it (its permission steps go through the live services).
    public func onboarding(_ account: AccountStore, ready: Bool = true) -> some View {
        overlay {
            if ready, !account.hasOnboarded {
                OnboardingView()
                    .environment(account)
                    .modifier(FarewellToast(account: account))
                    // Its own host: the app's toast host sits under this full-screen overlay.
                    .toastHost(bottom: OnboardingToast.bottom, keepsContentSafeArea: true)
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.35), value: account.hasOnboarded)
    }
}

enum OnboardingToast {
    /// Above the welcome screen's bottom buttons.
    static let bottom: CGFloat = 132
}

/// Shows `AccountStore.farewellMessage` (Delete account) once the welcome screen is up.
private struct FarewellToast: ViewModifier {
    let account: AccountStore
    @Environment(\.showToast) private var showToast

    func body(content: Content) -> some View {
        content.task {
            guard let message = account.farewellMessage else { return }
            account.farewellMessage = nil
            try? await Task.sleep(for: .milliseconds(450))   // after the cross-fade
            showToast(Toast(message))
        }
    }
}

#Preview("Onboarding") {
    CalColor.bg
        .onboarding(.preview(signedIn: false, onboarded: false))
        .environment(\.clock, .preview)
        .environment(\.prefsStore, PrefsStore())
        .environment(\.settingsServices, .preview(access: .notDetermined, notifications: nil))
        .preferredColorScheme(.dark)
}

#Preview("Onboarding · 한국어 · light") {
    CalColor.bg
        .onboarding(.preview(signedIn: false, onboarded: false))
        .environment(\.clock, .previewKorean)
        .environment(\.prefsStore, PrefsStore())
        .environment(\.settingsServices, .preview(access: .notDetermined, notifications: nil))
        .preferredColorScheme(.light)
}
