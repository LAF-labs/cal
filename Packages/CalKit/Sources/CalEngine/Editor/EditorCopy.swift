import Foundation
import CalCore

/// Every sentence the sheet builds (English text is the key; translations in `Localizable.xcstrings`).
/// The language follows the clock's locale (as the dates and times do), so a sheet never
/// mixes languages with its dates. `EditorModel` sets it when a sheet opens.
public enum L {
    private static var strings = Localizer(locale: Locale(identifier: "en"), bundle: .module)
    public static var locale: Locale { strings.locale }

    public static func use(_ locale: Locale) {
        guard locale != strings.locale else { return }
        strings = Localizer(locale: locale, bundle: .module)
    }

    public static func s(_ key: String) -> String { strings(key) }
    public static func f(_ key: String, _ args: CVarArg...) -> String { strings.format(key, args) }

    // Chrome
    public static var close: String { s("Close") }
    public static var event: String { s("Event") }
    public static var task: String { s("Task") }
    public static var itemType: String { s("Item type") }
    public static var addEvent: String { s("Add event") }
    public static var addTask: String { s("Add task") }
    public static var save: String { s("Save") }
    public static var newEvent: String { s("New event") }
    public static var newTask: String { s("New task") }
    public static var editEvent: String { s("Edit event") }
    public static var editTask: String { s("Edit task") }
    public static var title: String { s("Title") }
    public static var changeIcon: String { s("Category and icon") }
    public static var markDone: String { s("Mark done") }
    public static var markNotDone: String { s("Mark not done") }
    public static var deleteEvent: String { s("Delete event") }
    public static var deleteTask: String { s("Delete task") }
    public static var opensPicker: String { s("Opens the picker below") }
    public static var readOnly: String { s("This event comes from a read-only calendar. Only its category and icon can be changed here.") }
    public static var readOnlyBadge: String { s("Read only") }
    /// An invitation from someone else: its organizer owns the title, time, details and repeat.
    public static var invitation: String { s("You were invited to this event. Only its alerts, category and icon can be changed here.") }
    public static var invitationBadge: String { s("Invitation") }
    public static var invitationDeleteTitle: String { s("Delete this invitation?") }
    public static var invitationDeleteBody: String { s("It leaves your calendar, and the organizer may be told you declined.") }
    /// The edited item was deleted elsewhere while the sheet was open (EL-10).
    public static var itemGone: String { s("This item no longer exists") }

    // Chips
    public static var noDate: String { s("No date") }
    public static var anyTime: String { s("Any time") }
    public static var allDay: String { s("All day") }
    public static var setATime: String { s("Set a time") }
    public static var date: String { s("Date") }
    public static var time: String { s("Time") }
    public static var category: String { s("Category") }
    public static var alert: String { s("Alert") }

    // Panels
    public static var previousMonth: String { s("Previous month") }
    public static var nextMonth: String { s("Next month") }
    public static var today: String { s("Today") }
    public static var starts: String { s("Starts") }
    public static var ends: String { s("Ends") }
    public static var at: String { s("At") }
    public static var plusOneDay: String { s("+1 day") }
    public static func rangeNextDay(_ range: String) -> String { f("%@ (+1 day)", range) }
    public static func rangePlusDays(_ range: String, _ days: Int) -> String { f("%@ (+%lld days)", range, days) }
    public static var hour: String { s("Hour") }
    public static var minute: String { s("Minute") }
    public static var amPM: String { s("AM or PM") }
    public static var icon: String { s("Icon") }
    public static var chooseIcon: String { s("Choose an icon") }
    public static var searchIcons: String { s("Search icons") }
    public static var clearSearch: String { s("Clear search") }
    public static var noIconsFound: String { s("No icons match. Try another word, or go back for Auto.") }
    public static var autoIconNote: String { s("Picks one from the title") }
    public static var opensIconSheet: String { s("Opens the icon picker") }
    public static func autoIcon(_ name: String) -> String { f("Auto, %@", name) }
    public static var auto: String { s("Auto") }
    public static var none: String { s("None") }
    public static var alertsNeedTime: String { s("Alerts need a time.") }
    public static func defaultAlertNote(_ label: String) -> String {
        f("New events start with “%@”. Change it in Settings.", label)
    }

    // Confirmations
    public static var discardTitle: String { s("Discard changes?") }
    public static func discardBody(_ name: String) -> String { f("Your edits to “%@” won’t be saved.", name) }
    public static var discardBodyNew: String { s("This won’t be saved.") }
    public static var keepEditing: String { s("Keep editing") }
    public static var discard: String { s("Discard changes") }
    public static var repeatSaveTitle: String { s("Change a repeating event") }
    public static var repeatDeleteTitle: String { s("Delete a repeating event") }
    public static var repeatBody: String { s("Apply this to this event only, to it and the ones after it, or to the whole series?") }
    public static var repeatConvertTitle: String { s("Turn a repeating event into a task") }
    public static var repeatConvertBody: String { s("The events you pick leave the series, and one task takes their place.") }
    public static var thisEventOnly: String { s("This event only") }
    public static var allFutureEvents: String { s("This and following events") }
    public static var allEvents: String { s("All events") }
    public static var cancel: String { s("Cancel") }

    // Repeat
    public static var repeatLabel: String { s("Repeat") }
    public static var doesNotRepeat: String { s("Doesn’t repeat") }
    /// A rule Cal can't show (yearly, Mon/Wed/Fri, "2nd Tuesday" …); it is kept as it is.
    public static var customRepeat: String { s("Custom repeat") }
    public static var repeatNever: String { s("Never") }
    public static var repeatDaily: String { s("Daily") }
    public static var repeatWeekdays: String { s("Weekdays") }
    public static var repeatWeekly: String { s("Weekly") }
    public static var repeatBiweekly: String { s("Every 2 weeks") }
    public static var repeatMonthly: String { s("Monthly") }
    public static var repeatEnds: String { s("Repeat ends") }
    public static var repeatNoEnd: String { s("No end") }
    public static var repeatOnDate: String { s("On a date") }
    public static var repeatAfterCount: String { s("After a number of times") }
    public static var repeatLastDay: String { s("Last day") }
    public static var repeatCount: String { s("Number of times") }
    public static var fewer: String { s("Fewer") }
    public static var more: String { s("More") }
    public static func repeatTimes(_ n: Int) -> String { f("%lld times", n) }
    public static func repeatUntil(_ day: String) -> String { f("until %@", day) }
    public static func repeatWithEnd(_ rule: String, _ end: String) -> String { f("%1$@ · %2$@", rule, end) }
    public static var repeatRuleBody: String { s("Use the new repeat from this event on, or for the whole series?") }

    // Toasts
    public static func addedTo(_ place: String) -> String { f("Added to %@", place) }
    /// Someday isn't a date: its own sentences ("언젠가 목록에 추가했어요", not "언젠가에").
    public static var addedToSomeday: String { s("Added to Someday") }
    public static var movedToSomeday: String { s("Moved to Someday") }
    public static func movedTo(_ place: String) -> String {
        f("Moved to %@", place)
    }
    /// Template with `Toast.subjectToken` where the title goes (the toast truncates only the title).
    public static var deletedTemplate: String { s("Deleted “%@”") }
    public static var undo: String { s("Undo") }
    public static var changedToTask: String { s("Changed to a task") }
    public static var changedToEvent: String { s("Changed to an event") }

    // Alerts
    /// All-day alert at a time the day before ("Day before at 9:00 AM").
    public static func dayBeforeAt(_ time: String) -> String { f("Day before at %@", time) }
    public static var notificationsOff: String { s("Notifications are off for Cal, so this alert won’t arrive.") }
    public static var turnOnInSettings: String { s("Turn on in Settings") }
}

