import Foundation
import Testing
import CalCore
@testable import FeatureTasks

@MainActor
@Suite struct TaskListTests {
    let clock = Clock.preview
    var today: Date { clock.today }

    func list(_ store: InMemoryStore, filter: CalCategory.ID? = nil, settling: [UUID: Bool] = [:]) -> TaskList {
        TaskList.make(tasks: store.tasks, today: today, calendar: clock.calendar, filter: filter, settling: settling)
    }

    func titles(_ list: TaskList, _ group: TaskGroup) -> [String] {
        list.sections.first { $0.group == group }?.tasks.map(\.title) ?? []
    }

    @Test func moduleLoads() {
        #expect(!FeatureTasksModule.title.isEmpty)
    }

    @Test func sampleDataGroups() {
        let l = list(InMemoryStore(clock: clock))
        #expect(l.sections.map(\.group) == [.overdue, .today, .tomorrow, .later, .someday])
        #expect(titles(l, .overdue) == ["Send invoice to Lumen"])
        // Open first: timed by time, then untimed by order; done last.
        #expect(titles(l, .today) == [
            "Reply to Mateo’s email", "Pick up dry cleaning", "Book flights to Lisbon",
            "Send the sync recap", "Call Grandma", "Water the monstera", "Stretch for ten minutes",
        ])
        #expect(titles(l, .tomorrow).count == 3)
        #expect(titles(l, .later) == ["Renew parking permit", "Book the dentist"])
        #expect(titles(l, .someday).count == 2)
        #expect(l.todayDone.count == 2)
        #expect(l.todayToGo.count == 5)
    }

    @Test func filterHidesOtherCategoriesAndEmptyGroups() {
        let l = list(InMemoryStore(clock: clock), filter: CalCategory.healthID)
        #expect(l.sections.map(\.group) == [.today, .tomorrow, .later])
        #expect(l.sections.allSatisfy { $0.tasks.allSatisfy { $0.categoryID == CalCategory.healthID } })
        #expect(l.todayDone.count == 1 && l.todayToGo.isEmpty)
    }

    @Test func tickedRowKeepsItsPlaceWhileSettling() {
        let store = InMemoryStore(clock: clock)
        let reply = store.tasks.first { $0.title == "Reply to Mateo’s email" }!
        store.toggleDone(reply)
        let settling = list(store, settling: [reply.id: false])
        #expect(titles(settling, .today).first == "Reply to Mateo’s email")
        #expect(settling.todayDone.count == 3) // the headline updates at once
        let settled = list(store)
        #expect(titles(settled, .today).firstIndex(of: "Reply to Mateo’s email") == 4)
    }

    /// QA D-11 / TC-1: an overdue task ticked today stays in Overdue, struck through (below the
    /// open ones), until the day ends, so the headline count always matches the rows.
    @Test func overdueTaskTickedTodayStaysUntilTheDayEnds() {
        let store = InMemoryStore(clock: clock)
        var invoice = store.tasks.first { $0.title == "Send invoice to Lumen" }!
        invoice.isDone = true
        invoice.doneAt = clock.now()
        store.save(invoice)
        #expect(titles(list(store, settling: [invoice.id: false]), .overdue) == ["Send invoice to Lumen"])
        let settled = list(store)
        #expect(titles(settled, .overdue) == ["Send invoice to Lumen"])
        #expect(settled.todayDone.contains { $0.id == invoice.id })
        // Every task the headline counts as done has a row.
        let rows = Set(settled.sections.flatMap(\.tasks).map(\.id))
        #expect(settled.todayDone.allSatisfy { rows.contains($0.id) })

        // Next day: it's gone from Overdue and no longer counted.
        let tomorrow = clock.day(today, plus: 1)
        let nextDay = TaskList.make(tasks: store.tasks, today: tomorrow, calendar: clock.calendar, filter: nil)
        #expect(!nextDay.sections.contains { $0.group == .overdue && $0.tasks.contains { $0.id == invoice.id } })
        #expect(!nextDay.todayDone.contains { $0.id == invoice.id })
    }

    @Test func overdueTaskDoneOnAnEarlierDayIsHidden() {
        let store = InMemoryStore(clock: clock)
        var invoice = store.tasks.first { $0.title == "Send invoice to Lumen" }!
        invoice.isDone = true
        invoice.doneAt = clock.day(clock.now(), plus: -1)
        store.save(invoice)
        let l = list(store)
        #expect(!l.sections.contains { $0.group == .overdue })
        #expect(!l.todayDone.contains { $0.id == invoice.id })
    }

    /// An overdue row ticked today sorts below the open overdue rows.
    @Test func doneOverdueSortsBelowOpenOverdue() {
        let store = InMemoryStore(clock: clock)
        var invoice = store.tasks.first { $0.title == "Send invoice to Lumen" }!
        invoice.isDone = true
        invoice.doneAt = clock.now()
        store.save(invoice)
        var late = invoice
        late.id = UUID(); late.title = "Older open task"; late.isDone = false; late.doneAt = nil
        late.dueDay = clock.day(today, plus: -3)
        store.save(late)
        #expect(titles(list(store), .overdue) == ["Older open task", "Send invoice to Lumen"])
    }

    @Test func headlineCopy() {
        #expect(TasksHeadlineCopy(done: 0, toGo: 3, firstName: "Noor").greeting == lang("Fresh start, Noor.", ko: "Noor님, 새롭게 시작해요."))
        #expect(TasksHeadlineCopy(done: 2, toGo: 3, firstName: "Noor").greeting == lang("Nice start, Noor.", ko: "Noor님, 좋은 출발이에요."))
        let all = TasksHeadlineCopy(done: 2, toGo: 0, firstName: "Noor")
        #expect(all.greeting == lang("All done, Noor!", ko: "Noor님, 다 끝냈어요!"))
        #expect(all.toGoText == lang("none to go.", ko: "남은 일 없음."))
        #expect(TasksHeadlineCopy(done: 1, toGo: 1, firstName: nil).greeting == lang("Nice start.", ko: "좋은 출발이에요."))
        let empty = TasksHeadlineCopy(done: 0, toGo: 0, firstName: "Noor")
        #expect(empty.doneText == nil)
        #expect(empty.spoken == lang("Fresh start, Noor. Nothing due today.", ko: "Noor님, 새롭게 시작해요. 오늘 할 일이 없어요."))
    }
}

@MainActor
@Suite struct TasksScreenModelTests {
    let clock = Clock.preview

    func context(_ store: InMemoryStore, toasts: ToastLog) -> TasksScreenModel.Context {
        .init(store: store, clock: clock, showToast: ShowToastAction { toasts.items.append($0) },
              haptics: false, animate: { $0() })
    }

    @Test func toggleSettlesAfterDelayAndUndoRestores() async throws {
        let store = InMemoryStore(clock: clock)
        let toasts = ToastLog()
        let model = TasksScreenModel()
        model.settleDelay = .milliseconds(50)
        let reply = store.tasks.first { $0.title == "Reply to Mateo’s email" }!

        model.toggleDone(reply, in: context(store, toasts: toasts))
        #expect(store.task(id: reply.id)?.isDone == true)
        #expect(model.list(store: store, clock: clock).sections[1].tasks.first?.id == reply.id)
        #expect(toasts.items.last?.fullText == lang("Done “Reply to Mateo’s email”", ko: "‘Reply to Mateo’s email’ 완료했어요"))

        // Wait (up to 3 s) for the row to sink.
        for _ in 0..<60 where model.list(store: store, clock: clock).sections[1].tasks.first?.id == reply.id {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(model.list(store: store, clock: clock).sections[1].tasks.first?.id != reply.id)

        toasts.items.last?.action?()
        #expect(store.task(id: reply.id)?.isDone == false)
    }

    @Test func untickingShowsNoToast() {
        let store = InMemoryStore(clock: clock)
        let toasts = ToastLog()
        let model = TasksScreenModel()
        let water = store.tasks.first { $0.title == "Water the monstera" }!
        model.toggleDone(water, in: context(store, toasts: toasts))
        #expect(store.task(id: water.id)?.isDone == false)
        #expect(toasts.items.isEmpty)
        model.settleAll()
    }

    @Test func moveDuplicateDeleteWithUndo() {
        let store = InMemoryStore(clock: clock)
        let toasts = ToastLog()
        let model = TasksScreenModel()
        let ctx = context(store, toasts: toasts)
        let call = store.tasks.first { $0.title == "Call Grandma" }!

        model.moveToTomorrow(call, in: ctx)
        #expect(store.task(id: call.id)?.dueDay == clock.day(clock.today, plus: 1))
        #expect(toasts.items.last?.fullText == lang("Moved “Call Grandma” to tomorrow", ko: "‘Call Grandma’를 내일로 옮겼어요"))
        toasts.items.last?.action?()
        #expect(store.task(id: call.id)?.dueDay == clock.today)

        // Only the title truncates on screen: it is the toast's subject, the rest stays whole.
        #expect(toasts.items.last?.subject == "Call Grandma")
        #expect(toasts.items.last?.text.contains(Toast.subjectToken) == true)

        model.move(call, to: nil, in: ctx)
        #expect(store.task(id: call.id)?.isSomeday == true)
        toasts.items.last?.action?()

        let count = store.tasks.count
        model.duplicate(call, in: ctx)
        #expect(store.tasks.count == count + 1)
        toasts.items.last?.action?()
        #expect(store.tasks.count == count)

        model.delete(call, in: ctx)
        #expect(store.task(id: call.id) == nil)
        #expect(toasts.items.last?.fullText == lang("Deleted “Call Grandma”", ko: "‘Call Grandma’ 삭제했어요"))
        toasts.items.last?.action?()
        #expect(store.task(id: call.id)?.title == "Call Grandma")
    }
}

@Suite struct ToastCopyTests {
    @Test func fillsKoreanParticles() {
        #expect(ToastCopy.fill("‘%@’을(를) {date}(으)로 옮겼어요", title: "치과 예약", date: "12월 22일")
                == "‘%@’을 12월 22일로 옮겼어요")
        #expect(ToastCopy.fill("‘%@’을(를) 내일로 옮겼어요", title: "리스본 항공권 예매") == "‘%@’를 내일로 옮겼어요")
        #expect(ToastCopy.fill("Moved “%@” to {date}", title: "Mail", date: "Dec 22") == "Moved “%@” to Dec 22")
    }
}

@MainActor
final class ToastLog {
    var items: [Toast] = []
}

/// Expected copy in the test process's language (simulators follow the Mac's language; en and ko are shipped).
func lang(_ en: String, ko: String) -> String {
    isKorean ? ko : en
}

let isKorean = Locale.preferredLanguages.first?.hasPrefix("ko") ?? false

@MainActor
@Suite("Task list performance") struct TaskListPerformanceTests {
    /// 2,000 tasks over 3 years: building the grouped list (done on every body pass and toggle)
    /// stays far inside a frame.
    @Test func groupsTwoThousandTasksQuickly() {
        let clock = Clock.preview
        let cal = clock.calendar
        let tasks = (0..<2_000).map { i in
            CalTask(title: "Task \(i)", dueDay: i % 10 == 0 ? nil : cal.date(byAdding: .day, value: i % 1_095 - 365, to: clock.today),
                    dueTime: i % 4 == 0 ? DateComponents(hour: 9 + i % 8, minute: 0) : nil,
                    categoryID: CalCategory.defaults[i % CalCategory.defaults.count].id,
                    isDone: i % 3 == 0, order: Double(i))
        }
        var list = TaskList.make(tasks: tasks, today: clock.today, calendar: cal, filter: nil)
        let elapsed = ContinuousClock().measure {
            for _ in 0..<10 { list = TaskList.make(tasks: tasks, today: clock.today, calendar: cal, filter: nil) }
        }
        let ms = Double(elapsed.components.attoseconds) / 1e15 / 10 + Double(elapsed.components.seconds) * 100
        print("PERF task list 2000 make: \(String(format: "%.2f", ms)) ms")
        #expect(list.sections.reduce(0) { $0 + $1.tasks.count } > 1_000)
        #expect(ms < 16)
    }
}
