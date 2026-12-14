import Foundation
import Observation
import CalCore

/// What the grid should do after an intent.
public enum CalendarMove: Equatable, Sendable {
    /// Same month: the selection disc slides to `day`.
    case select(Date)
    /// Another month: swap the grid to `month` (start of month) with the gentle slide from
    /// `direction` (+1 = from the right), selecting `day` without the disc flight.
    case page(month: Date, select: Date, direction: Int)
}

/// The Calendar tab's state: which month is on screen, the month picker, and the day drawn as
/// today. The selected day itself belongs to the App (`Binding<Date>`), so `\.showDay` and the +
/// button agree with the screen: intents take the current selection and return a `CalendarMove`
/// the view applies (`apply(_:)` + its own animation).
@Observable
public final class CalendarModel {
    /// Month on screen (start of month). Nil until the user pages: follows the selection.
    public private(set) var shownMonth: Date?
    public private(set) var isPickerOpen: Bool
    /// The year the picker shows (stepped with its arrows, within `MonthPickerModel.years`).
    public var pickerYear = 2026
    /// The day the screen last drew as today; bumped by midnight, time-zone and clock changes.
    public private(set) var drawnToday: Date?

    public init(pickerOpen: Bool = false) {
        isPickerOpen = pickerOpen
    }

    public func month(selection: Date, clock: Clock) -> Date { shownMonth ?? clock.startOfMonth(selection) }

    public func isTodaySelected(_ selection: Date, clock: Clock) -> Bool { clock.isSameDay(selection, clock.today) }

    // MARK: Intents

    /// Selects a day. In this month the disc slides; another month pages there first.
    public func select(_ day: Date, selection: Date, clock: Clock) -> CalendarMove? {
        let day = clock.startOfDay(day)
        let month = month(selection: selection, clock: clock)
        if !clock.isInMonth(day, month) { return page(to: clock.startOfMonth(day), selecting: day, from: month, clock: clock) }
        guard !clock.isSameDay(day, selection) else { return nil }
        return .select(day)
    }

    /// Arrow keys: ±1 day, ±7 days.
    public func step(days: Int, selection: Date, clock: Clock) -> CalendarMove? {
        select(clock.day(selection, plus: days), selection: selection, clock: clock)
    }

    /// Whether paging that way stays within `MonthPickerModel.years` (EL-15c).
    public func canPage(_ direction: Int, selection: Date, clock: Clock) -> Bool {
        let target = clock.month(month(selection: selection, clock: clock), plus: direction)
        return MonthPickerModel.years.contains(clock.calendar.component(.year, from: target))
    }

    /// Next/previous month. Selects today when it's in that month, else the 1st (as the prototype).
    /// Never past `MonthPickerModel.years`: at a bound it stays on the month (EL-15c).
    public func page(_ direction: Int, selection: Date, clock: Clock) -> CalendarMove {
        let month = month(selection: selection, clock: clock)
        let target = canPage(direction, selection: selection, clock: clock) ? clock.month(month, plus: direction) : month
        let today = clock.today
        return page(to: target, selecting: clock.isInMonth(today, target) ? today : target, from: month, clock: clock)
    }

    /// The month title VoiceOver announces after paging by a scroll action.
    public func announcement(for move: CalendarMove, clock: Clock) -> String? {
        guard case .page(let month, _, _) = move else { return nil }
        return clock.monthTitle(month).spoken
    }

    /// The "Today" pill: closes the picker and goes to today.
    public func goToday(selection: Date, clock: Clock) -> CalendarMove? {
        isPickerOpen = false
        let today = clock.today
        let month = month(selection: selection, clock: clock)
        if clock.isInMonth(today, month) { return select(today, selection: selection, clock: clock) }
        return page(to: today, selecting: today, from: month, clock: clock)
    }

    /// A month in the picker: pages there (today if it's that month, else the 1st), closes the picker.
    public func pick(year: Int, month monthNumber: Int, selection: Date, clock: Clock) -> CalendarMove? {
        var c = DateComponents()
        c.year = year
        c.month = monthNumber
        c.day = 1
        guard let target = clock.calendar.date(from: c) else { return nil }
        let today = clock.today
        let month = month(selection: selection, clock: clock)
        isPickerOpen = false
        guard !clock.isInMonth(target, month) else { return nil }
        return page(to: target, selecting: clock.isInMonth(today, target) ? today : target, from: month, clock: clock)
    }

    /// Opens or closes the month picker; opening shows the year on screen. False when unchanged.
    @discardableResult
    public func setPicker(_ open: Bool, selection: Date, clock: Clock) -> Bool {
        guard open != isPickerOpen else { return false }
        if open { pickerYear = clock.calendar.component(.year, from: month(selection: selection, clock: clock)) }
        isPickerOpen = open
        return true
    }

    /// The selection was set from outside (Today's week strip): page to that month if needed.
    public func selectionChanged(to new: Date, clock: Clock) -> CalendarMove? {
        let month = month(selection: new, clock: clock)
        guard !clock.isInMonth(new, month) else { return nil }
        return page(to: clock.startOfMonth(new), selecting: new, from: month, clock: clock)
    }

    /// Call on appear and on significant time changes. After midnight (or a time-zone change) the
    /// ring moves to the new today; if the old today was selected, the new today is selected
    /// (paging when it's in the next month).
    public func dayMayHaveChanged(selection: Date, clock: Clock) -> CalendarMove? {
        let today = clock.today
        guard let old = drawnToday, old != today else { drawnToday = today; return nil }
        drawnToday = today
        guard clock.isSameDay(selection, old) else { return nil }
        return select(today, selection: selection, clock: clock)
    }

    /// Applies a page: the month on screen changes (the view sets the selection).
    public func apply(_ move: CalendarMove) {
        if case .page(let month, _, _) = move { shownMonth = month }
    }

    /// The day a move selects.
    public static func selection(after move: CalendarMove) -> Date {
        switch move {
        case .select(let day), .page(_, let day, _): day
        }
    }

    private func page(to newMonth: Date, selecting day: Date, from month: Date, clock: Clock) -> CalendarMove {
        let newMonth = clock.startOfMonth(newMonth)
        return .page(month: newMonth, select: clock.startOfDay(day), direction: newMonth >= month ? 1 : -1)
    }
}

/// The glass month/year picker: the year with arrows, then a 4 × 3 grid of months.
public struct MonthPickerModel: Equatable {
    /// Years the picker steps through (EventKit and the store handle far more; this only keeps the
    /// arrows from walking into dates no one plans for).
    public static let years = 1900...2300

    public struct Month: Equatable, Identifiable {
        /// 1…12.
        public var number: Int
        public var id: Int { number }
        public var name: String
        /// The month on the grid.
        public var isOn: Bool
        /// This month (the sun dot).
        public var isNow: Bool
        public var spoken: String
    }

    public var year: Int
    public var yearText: String
    public var months: [Month]
    public var canGoBack: Bool { year > Self.years.lowerBound }
    public var canGoForward: Bool { year < Self.years.upperBound }

    public init(shownMonth: Date, year: Int, clock: Clock) {
        let cal = clock.calendar
        let shownYear = cal.component(.year, from: shownMonth)
        let shownIndex = cal.component(.month, from: shownMonth) - 1
        let today = clock.today
        let todayYear = cal.component(.year, from: today)
        let todayIndex = cal.component(.month, from: today) - 1
        let names = clock.shortMonthNames
        func date(_ month: Int) -> Date? {
            var c = DateComponents()
            c.year = year
            c.month = month
            c.day = 1
            return cal.date(from: c)
        }
        self.year = year
        yearText = date(1).map { clock.format.year($0) } ?? "\(year)"
        months = (0..<12).map { i in
            Month(number: i + 1, name: names[i], isOn: year == shownYear && i == shownIndex,
                  isNow: year == todayYear && i == todayIndex,
                  spoken: date(i + 1).map { clock.monthTitle($0).spoken } ?? names[i])
        }
    }

    /// The year after an arrow tap, kept within `years`.
    public static func step(_ year: Int, by delta: Int) -> Int {
        min(years.upperBound, max(years.lowerBound, year + delta))
    }
}
