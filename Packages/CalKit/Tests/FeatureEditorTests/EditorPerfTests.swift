import Foundation
import SwiftUI
import UIKit
import Testing
import CalCore
import CalDesign
@testable import FeatureEditor

/// Wraps a store and counts the day queries the sheet makes (the expensive call on a real store).
@MainActor
final class CountingStore: CalendarStore {
    let base: InMemoryStore
    var dayQueries = 0

    init(_ base: InMemoryStore = .preview()) { self.base = base }

    var categories: [CalCategory] { base.categories }
    var tasks: [CalTask] { base.tasks }
    func events(in interval: DateInterval) -> [CalEvent] { dayQueries += 1; return base.events(in: interval) }
    func events(on day: Date) -> [CalEvent] { dayQueries += 1; return base.events(on: day) }
    func tasks(on day: Date) -> [CalTask] { base.tasks(on: day) }
    func overdueTasks(today: Date) -> [CalTask] { base.overdueTasks(today: today) }
    var somedayTasks: [CalTask] { base.somedayTasks }
    func event(id: UUID) -> CalEvent? { base.event(id: id) }
    func occurrence(id: UUID, start: Date) -> CalEvent? { base.occurrence(id: id, start: start) }
    func task(id: UUID) -> CalTask? { base.task(id: id) }
    func save(_ event: CalEvent) -> CalEvent? { base.save(event) }
    func save(_ task: CalTask) -> CalTask? { base.save(task) }
    func delete(_ event: CalEvent) -> CalEvent? { base.delete(event) }
    func delete(_ task: CalTask) -> CalTask? { base.delete(task) }
    func toggleDone(_ task: CalTask) -> CalTask { base.toggleDone(task) }
    func save(_ category: CalCategory) -> CalCategory? { base.save(category) }
    func delete(_ category: CalCategory) -> CalCategory? { base.delete(category) }
    func save(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent? {
        base.save(event, scope: scope, occurrenceStart: occurrenceStart)
    }
    func delete(_ event: CalEvent, scope: RecurrenceScope, occurrenceStart: Date) -> CalEvent? {
        base.delete(event, scope: scope, occurrenceStart: occurrenceStart)
    }
    func moveOverdue(to today: Date) -> [CalTask] { base.moveOverdue(to: today) }
    func undoLastSeriesEdit() -> Bool { base.undoLastSeriesEdit() }
    func itemCount(inCategory id: CalCategory.ID) -> Int { base.itemCount(inCategory: id) }
    func deleteCategory(_ category: CalCategory, moveItemsTo target: CalCategory.ID) -> CategoryDeletion? {
        base.deleteCategory(category, moveItemsTo: target)
    }
}

/// Numbers for the performance pass. Runs only when `PERF_OUT` is set
/// (`TEST_RUNNER_PERF_OUT=<file> xcodebuild test …`) and appends one line per measurement there.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["PERF_OUT"] != nil))
struct EditorPerfTests {
    static let size = CGSize(width: 402, height: 874)

    private func report(_ name: String, _ value: Double, _ unit: String) {
        let line = String(format: "%@\t%.3f\t%@\n", name, value, unit)
        print("PERF " + line, terminator: "")
        guard let path = ProcessInfo.processInfo.environment["PERF_OUT"] else { return }
        if let h = FileHandle(forWritingAtPath: path) {
            h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
        } else {
            FileManager.default.createFile(atPath: path, contents: Data(line.utf8))
        }
    }

    private func ms(_ d: Duration) -> Double {
        Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
    }

    /// Hosts a view in a key window at iPhone size and lays it out.
    private func host<V: View>(_ view: V, size: CGSize = size) -> (UIWindow?, UIHostingController<V>) {
        let hc = UIHostingController(rootView: view)
        hc.view.frame = CGRect(origin: .zero, size: size)
        // The test bundle has no window scene; a scene-less window still renders SwiftUI.
        // (Made through UIView's initializer: UIWindow's own `init(frame:)` is deprecated.)
        let viewType: UIView.Type = UIWindow.self
        let window = viewType.init(frame: CGRect(origin: .zero, size: size)) as? UIWindow
        window?.rootViewController = hc
        window?.makeKeyAndVisible()
        hc.view.layoutIfNeeded()
        return (window, hc)
    }

    /// Lets SwiftUI apply pending observation updates, then lays out.
    private func flush(_ view: UIView) {
        RunLoop.main.run(until: Date())
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    private func sheet(_ model: EditorModel, store: any CalendarStore) -> some View {
        PresentedEditor(model: model)
            .environment(\.calendarStore, store)
            .environment(\.clock, Fixture.clock)
    }

    @Test func coldSheetBuild() {
        let clock = ContinuousClock()
        var times: [Double] = []
        for _ in 0..<6 {
            let store = CountingStore()
            let t = clock.measure {
                let m = EditorModel(request: .new(kind: .event, day: Fixture.today, time: DateComponents(hour: 9, minute: 0)),
                                    store: store, clock: Fixture.clock, prefs: .preview)
                let (w, hc) = host(sheet(m, store: store))
                flush(hc.view)
                w?.isHidden = true
            }
            times.append(ms(t))
        }
        report("sheet.firstLayout.cold", times[0], "ms")
        report("sheet.firstLayout.warm", times.dropFirst().reduce(0, +) / Double(times.count - 1), "ms")
    }

    private func typingRun(_ strokes: [String], label: String) {
        let store = CountingStore()
        let m = EditorModel(request: .new(kind: .event, day: Fixture.today, time: DateComponents(hour: 9, minute: 0)),
                            store: store, clock: Fixture.clock, prefs: .preview)
        let (w, hc) = host(sheet(m, store: store))
        flush(hc.view)
        store.dayQueries = 0
        let clock = ContinuousClock()
        let t = clock.measure {
            for s in strokes {
                m.draft.setTitle(s)
                flush(hc.view)
            }
        }
        report("typing.\(label).perKeystroke", ms(t) / Double(strokes.count), "ms")
        report("typing.\(label).storeQueriesPerKeystroke", Double(store.dayQueries) / Double(strokes.count), "calls")
        w?.isHidden = true
    }

    @Test func typingLatency() {
        let text = "Coffee with Ana at the farmers market"
        let strokes = (1...text.count).map { String(text.prefix($0)) }
        typingRun(strokes, label: "en")
        // Korean IME: every jamo replaces the composing syllable.
        let ko = ["ㅋ", "커", "컾", "커피", "커피 ", "커피 ㅇ", "커피 야", "커피 약", "커피 약ㅅ", "커피 약소", "커피 약속",
                  "커피 약속 ", "커피 약속 ㅈ", "커피 약속 저", "커피 약속 점", "커피 약속 점ㅅ", "커피 약속 점시", "커피 약속 점심"]
        typingRun(ko, label: "ko")
    }

    @Test func openEachPanel() {
        let store = CountingStore()
        let m = EditorModel(request: .new(kind: .event, day: Fixture.today, time: DateComponents(hour: 9, minute: 0)),
                            store: store, clock: Fixture.clock, prefs: .preview)
        let (w, hc) = host(sheet(m, store: store))
        flush(hc.view)
        let clock = ContinuousClock()
        for p in EditorModel.Panel.allCases {
            var total = 0.0
            var queries = 0
            for _ in 0..<5 {
                store.dayQueries = 0
                total += ms(clock.measure { m.toggle(p); flush(hc.view) })
                queries += store.dayQueries
                m.panel = nil
                flush(hc.view)
            }
            report("panel.\(p.rawValue).open", total / 5, "ms")
            report("panel.\(p.rawValue).storeQueries", Double(queries) / 5, "calls")
        }
        // Picking a day with the month open.
        m.toggle(.date)
        flush(hc.view)
        store.dayQueries = 0
        let pick = clock.measure {
            for i in 1...10 { m.draft.setDay(Fixture.day(i % 5), clock: Fixture.clock); flush(hc.view) }
        }
        report("panel.date.pickDay", ms(pick) / 10, "ms")
        report("panel.date.pickDay.storeQueries", Double(store.dayQueries) / 10, "calls")
        // Turning the wheel (each settle writes the draft).
        m.toggle(.time)
        flush(hc.view)
        let wheel = clock.measure {
            for i in 1...12 { m.draft.setStart(9 * 60 + i * 5); flush(hc.view) }
        }
        report("panel.time.wheelStep", ms(wheel) / 12, "ms")
        w?.isHidden = true
    }

    @Test func iconSheetOpenAndScroll() {
        let clock = ContinuousClock()
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 9, minute: 0)))
        m.draft.setTitle("Coffee with Ana")
        var opens: [Double] = []
        var holder: [(UIWindow?, UIHostingController<AnyView>)] = []
        for _ in 0..<4 {
            let t = clock.measure {
                let pair = host(AnyView(IconSheet(model: m).environment(\.clock, Fixture.clock)))
                flush(pair.1.view)
                holder.append(pair)
            }
            opens.append(ms(t))
        }
        report("iconSheet.open.cold", opens[0], "ms")
        report("iconSheet.open.warm", opens.dropFirst().reduce(0, +) / Double(opens.count - 1), "ms")
        let (w, hc) = holder.last!
        guard let scroll = Self.firstScrollView(in: hc.view) else { Issue.record("no scroll view"); return }
        let maxY = max(0, scroll.contentSize.height - scroll.bounds.height)
        let steps = 60
        let t = clock.measure {
            for i in 0...steps {
                scroll.contentOffset.y = maxY * CGFloat(i) / CGFloat(steps)
                flush(hc.view)
            }
        }
        report("iconSheet.scroll.perFrame", ms(t) / Double(steps + 1), "ms")
        let search = clock.measure {
            for _ in 0..<50 { _ = IconCatalog.search("커") ; _ = IconCatalog.search("coffee") }
        }
        report("iconSheet.search.perQuery", ms(search) / 100, "ms")
        for (win, _) in holder { win?.isHidden = true }
        _ = w
    }

    @Test func microCosts() {
        let clock = ContinuousClock()
        let factor = clock.measure { for _ in 0..<1000 { _ = EditorScale.factor(.large) } }
        report("micro.dynamicTypeFactor", ms(factor), "µs")
        let font = clock.measure { for _ in 0..<1000 { _ = CalFont.uiFont(.text, size: 26, weight: .semibold).lineHeight } }
        report("micro.uiFontLookup", ms(font), "µs")
        let guess = clock.measure { for _ in 0..<1000 { _ = IconGuesser.guess(title: "Coffee with Ana at the farmers market", category: CalCategory.workID) } }
        report("micro.iconGuess", ms(guess), "µs")
        let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 9, minute: 0)))
        let track = clock.measure { for _ in 0..<1000 { _ = m.dayTrack } }
        report("micro.dayTrack", ms(track), "µs")
        let chips = clock.measure { for _ in 0..<1000 { _ = m.dateChip; _ = m.timeChip; _ = m.alertChip } }
        report("micro.chipStrings", ms(chips), "µs")
        let days = Fixture.clock.monthGrid(Fixture.today).map(\.day)
        let grid = clock.measure { for _ in 0..<100 { _ = Fixture.clock.monthGrid(Fixture.today) } }
        report("micro.monthGrid", ms(grid) * 10, "µs")
        let fmt = clock.measure { for d in days { _ = d.formatted(.dateTime.weekday(.wide).day().month(.wide)) } }
        report("micro.dayLabelFormatStyle.x42", ms(fmt), "ms")
        let nums = clock.measure { for d in days { _ = Fixture.clock.calendar.component(.day, from: d).formatted(.number) } }
        report("micro.dayNumberFormatStyle.x42", ms(nums), "ms")
    }

    /// Which part of the sheet a wheel step / day pick costs: each piece hosted on its own.
    @Test func breakdown() {
        let clock = ContinuousClock()
        func run<V: View>(_ name: String, _ view: (EditorModel) -> V, prepare: (EditorModel) -> Void = { _ in },
                          step: (EditorModel, Int) -> Void) {
            let m = Fixture.model(.new(kind: .event, day: Fixture.today, time: DateComponents(hour: 9, minute: 0)))
            prepare(m)
            let (w, hc) = host(view(m).environment(\.clock, Fixture.clock))
            flush(hc.view)
            let t = clock.measure { for i in 1...12 { step(m, i); flush(hc.view) } }
            report("breakdown.\(name)", ms(t) / 12, "ms")
            w?.isHidden = true
        }
        let wheel: (EditorModel, Int) -> Void = { m, i in m.draft.setStart(9 * 60 + i * 5) }
        let pick: (EditorModel, Int) -> Void = { m, i in m.draft.setDay(Fixture.day(i % 5), clock: Fixture.clock) }
        run("wheelStep.timePanel", { TimePanel(model: $0) }, step: wheel)
        run("wheelStep.chips", { EditorChips(model: $0) }, step: wheel)
        run("wheelStep.topRow", { EditorTopRow(model: $0, onClose: {}, onSave: {}) }, step: wheel)
        run("pickDay.datePanel", { DatePanel(model: $0) }, prepare: { $0.toggle(.date) }, step: pick)
        run("pickDay.chips", { EditorChips(model: $0) }, step: pick)
        let type: (EditorModel, Int) -> Void = { m, i in m.draft.setTitle(String("Coffee with Ana at the market".prefix(i + 4))) }
        run("typing.leadingMark", { LeadingMark(model: $0) }, step: type)
        run("typing.titleField.static", { TitleField(model: $0, focus: FocusState<Bool>().projectedValue).environment(\.editorStaticRender, true) }, step: type)
        run("typing.chips", { EditorChips(model: $0) }, step: type)
        run("typing.well", { DayTrackWell(model: $0) }, step: type)
        run("month.datePanel", { DatePanel(model: $0) }, prepare: { $0.toggle(.date) }, step: { m, i in m.showMonth(i % 2 == 0 ? 1 : -1) })
        run("emptyHost", { _ in Color.clear }, step: wheel)
    }

    static func firstScrollView(in view: UIView) -> UIScrollView? {
        if let s = view as? UIScrollView { return s }
        for sub in view.subviews { if let s = firstScrollView(in: sub) { return s } }
        return nil
    }
}
