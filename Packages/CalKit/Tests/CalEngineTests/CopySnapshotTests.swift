import Testing
import Foundation
@testable import CalEngine
import CalCore

/// Every sentence and label the engine generates, dumped for a locale and compared with a golden
/// file in `Snapshots/`. The EN and KO goldens were recorded from the code before the
/// localization refactor (2026-12-14), so they prove EN and KO output stayed byte-identical.
/// Other languages' goldens were recorded after it (a review aid; a diff shows what changed).
/// Record again: `RECORD_COPY=1 swift test --filter CopySnapshotTests` (only when a change is meant).
@MainActor
@Suite("Copy snapshots")
struct CopySnapshotTests {
    static let snapshotDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Snapshots")

    @Test("English (US)") func english() throws { try check("en_US", file: "copy-en_US.txt") }
    @Test("English (UK)") func englishUK() throws { try check("en_GB", file: "copy-en_GB.txt") }
    @Test("Korean") func korean() throws { try check("ko_KR", file: "copy-ko_KR.txt") }
    @Test("Other languages", arguments: LocalizationTests.otherLocales)
    func others(identifier: String) throws { try check(identifier, file: "copy-\(identifier).txt") }

    func check(_ identifier: String, file: String) throws {
        let dump = Self.dump(Locale(identifier: identifier))
        let url = Self.snapshotDir.appendingPathComponent(file)
        if ProcessInfo.processInfo.environment["RECORD_COPY"] == "1" || !FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.createDirectory(at: Self.snapshotDir, withIntermediateDirectories: true)
            try dump.write(to: url, atomically: true, encoding: .utf8)
            return
        }
        let golden = try String(contentsOf: url, encoding: .utf8)
        let a = golden.components(separatedBy: "\n"), b = dump.components(separatedBy: "\n")
        for (i, (x, y)) in zip(a, b).enumerated() where x != y {
            Issue.record("\(file) line \(i + 1):\n  golden: \(x)\n  now:    \(y)")
        }
        #expect(a.count == b.count, "\(file): \(a.count) lines golden, \(b.count) now")
    }

    // MARK: Dump

    static func dump(_ locale: Locale) -> String {
        var out: [String] = []
        func put(_ label: String, _ value: Any?) { out.append("\(label) = \(value.map { "\($0)" } ?? "nil")") }

        let clock = Clock.fixed(at: SampleData.previewNow, prefs: .preview, locale: locale)
        let clock12 = Clock.fixed(at: SampleData.previewNow, prefs: { var p = Prefs.preview; p.hour24 = false; return p }(), locale: locale)
        let f = clock.format, f12 = clock12.format
        let today = clock.today
        func day(_ n: Int) -> Date { clock.day(today, plus: n) }

        // CalFormatter
        out.append("# CalFormatter")
        for m in [0, 5, 45, 60, 90, 120, 150, 1500] {
            put("durationShort(\(m)m)", f.durationShort(TimeInterval(m * 60)))
            put("durationWords(\(m)m)", f.durationWords(TimeInterval(m * 60)))
        }
        for n in -8...8 {
            put("relativeDayPhrase(\(n))", f.relativeDayPhrase(day(n), today: today))
            put("relativeDayName(\(n))", f.relativeDayName(day(n), today: today))
            put("lateLabel(\(n))", f.lateLabel(day(n), today: today))
        }
        put("shortDate(+400)", f.shortDate(day(400), today: today))
        for n in [0, 1, 2, 5, 12, 21, 101] {
            put("count(\(n), event)", f.count(n, .event))
            put("count(\(n), task)", f.count(n, .task))
        }
        for g in [Greeting.stillUp, .morning, .afternoon, .evening] {
            put("greeting(\(g), nil)", f.greeting(g, name: nil))
            put("greeting(\(g), Noor)", f.greeting(g, name: "Noor"))
            put("greeting(\(g), 민지)", f.greeting(g, name: "민지"))
        }
        let offsets: [TimeInterval?] = [nil, 0, 300, 600, 900, 1800, 3600, 5400, 7200, 86_400, 172_800, 604_800]
        for o in offsets {
            put("alertLabel(\(o.map { "\(Int($0))" } ?? "nil"), event)", f.alertLabel(o, isTask: false))
            put("alertLabel(\(o.map { "\(Int($0))" } ?? "nil"), task)", f.alertLabel(o, isTask: true))
            put("alertLabel12(\(o.map { "\(Int($0))" } ?? "nil"), event)", f12.alertLabel(o, isTask: false))
        }
        for o: TimeInterval in [0, -32_400, -43_200, 54_000, 86_400, 140_400, 172_800, 226_800, -118_800] {
            put("alertLabel(\(Int(o)), allDay)", f.alertLabel(o, isTask: false, isAllDay: true))
            put("alertLabel12(\(Int(o)), allDay)", f12.alertLabel(o, isTask: false, isAllDay: true))
        }

        // Event ranges
        let start = clock.date(on: today, minutes: 540)
        let multi = CalEvent(title: "Trip", start: start, end: clock.date(on: day(2), minutes: 1020), categoryID: CalCategory.workID)
        let same = CalEvent(title: "Sync", start: start, end: start.addingTimeInterval(2700), categoryID: CalCategory.workID)
        put("eventRange(multi)", f.eventRange(multi))
        put("eventRange12(multi)", f12.eventRange(multi))
        put("eventRange(same)", f.eventRange(same))
        put("eventRange12(same)", f12.eventRange(same))
        for c in CalCategory.defaults { put("category(\(c.id))", c.localizedName(locale: locale)) }

        // Today
        out.append("# Today")
        let tc = TodayCopy(clock: clock)
        // Every mock day × today (morning, afternoon, night) / tomorrow / 2 / 5 days ahead, full and short.
        for kind in MockDay.allCases {
            let snapshot = FixedForecastSource.mock(days: [kind, kind, kind, kind, kind, kind], from: today, clock: clock).snapshot!
            for n in [0, 1, 2, 5] {
                let f = kind.forecast(on: day(n), calendar: clock.calendar)
                let ctx = WeatherContext(forecast: f, previousHighC: n == 0 ? 9 : snapshot.days[n].highC,
                                         firstSnow: kind == .firstSnow && n == 0)
                for hour in n == 0 ? [9, 14, 21] : [9] {
                    put("weather.full(\(kind), \(n), \(hour)h)", tc.weatherFull(ctx, day: day(n), today: today, hour: hour))
                    put("weather.short(\(kind), \(n), \(hour)h)", tc.weatherShort(ctx, day: day(n), today: today, hour: hour))
                }
            }
        }
        for n in [0, 1, 5] {
            for e in [1, 2, 3, 12] { put("events(\(n), e\(e))", tc.eventsLine(events: e, day: day(n), today: today)) }
        }
        for n in [-8, -2, -1, 0, 1, 2, 5, 8] {
            for e in [0, 1, 2, 3, 12] {
                let pieces = tc.scheduleLine(day: day(n), today: today, events: e)
                put("schedule(\(n), e\(e))", pieces)
                put("schedule.plain(\(n), e\(e))", TodayCopy.plainText(pieces))
            }
        }
        put("temperatures", tc.temperatures(forecastFor(.cold)))
        for m in [5, 59, 60, 61, 125] { put("minutesLeft(\(m))", tc.minutesLeft(m)) }
        put("noTimedEvents", tc.noTimedEvents)
        put("nothingScheduled", tc.nothingScheduled)
        put("allDay", tc.allDay)
        put("fromEarlier", tc.fromEarlier)
        put("moveAllToToday", tc.moveAllToToday)
        put("todaySection", tc.todaySection)
        put("showMore(3)", tc.showMore(3))
        put("showLess", tc.showLess)
        put("movedToToday(1)", tc.movedToToday(1))
        put("movedToToday(4)", tc.movedToToday(4))
        put("undo", tc.undo)
        put("doneToast", tc.doneToast)
        put("markDone(false)", tc.markDone("Gym", isDone: false))
        put("markDone(true)", tc.markDone("Gym", isDone: true))
        put("settings", tc.settings)
        put("openEventHint", tc.openEventHint)
        put("openTaskHint", tc.openTaskHint)
        put("readOnly", tc.readOnly)
        put("viewHint", tc.viewHint)
        put("thisWeek", tc.thisWeek)
        put("showInCalendarHint", tc.showInCalendarHint)
        put("selectDayHint", tc.selectDayHint)
        put("doneValue", tc.doneValue)
        put("inProgress", tc.inProgress)
        put("expanded", tc.expanded)
        put("collapsed", tc.collapsed)
        put("weatherLegal", tc.weatherLegal)
        put("weatherMark", tc.weatherMark("Apple Weather"))
        put("eventCount(2)", tc.eventCount(2))
        put("taskCount(1)", tc.taskCount(1))

        // Calendar
        out.append("# Calendar")
        let cc = CalendarCopy(locale: locale)
        for n in [-3, -1, 0, 1, 4] {
            let name = f.relativeDayName(day(n), today: today)
            for load in [DayLoad.open, .light, .full] {
                put("dayLine(\(n), \(load))", cc.dayLine(name: name, isPast: n < 0, load: load))
            }
        }
        put("emptyLine(past)", cc.emptyLine(isPast: true))
        put("emptyLine(future)", cc.emptyLine(isPast: false))
        put("eventsPart(tasks)", cc.eventsPart(f.count(2, .event), followedByTasks: true))
        put("eventsPart(alone)", cc.eventsPart(f.count(2, .event), followedByTasks: false))
        put("andWord", cc.andWord)
        for (k, v) in [("allDay", cc.allDay), ("today", cc.today), ("navigation", cc.navigation),
                       ("monthPickerHint", cc.monthPickerHint), ("expanded", cc.expanded), ("collapsed", cc.collapsed),
                       ("previousYear", cc.previousYear), ("nextYear", cc.nextYear), ("daysWithPlans", cc.daysWithPlans),
                       ("nothingPlanned", cc.nothingPlanned), ("readOnly", cc.readOnly), ("openEventHint", cc.openEventHint),
                       ("openTaskHint", cc.openTaskHint), ("viewHint", cc.viewHint)] { put("calendar.\(k)", v) }
        put("calendar.markDone", cc.markDone("Gym", isDone: false))
        put("calendar.markNotDone", cc.markDone("Gym", isDone: true))
        let month = clock.date(on: today, minutes: 0)
        put("monthTitle", clock.monthTitle(month))
        put("monthTitle.spoken", clock.monthTitle(month).spoken)
        put("spokenDate", clock.spokenDate(today))
        put("shortMonthNames", clock.shortMonthNames)
        let task = CalTask(title: "Gym", dueDay: day(0), categoryID: CalCategory.healthID)
        for (e, t) in [(0, 0), (2, 0), (0, 1), (2, 1)] {
            for n in [-1, 0, 2] {
                let events = Array(repeating: same, count: e)
                let tasks = Array(repeating: task, count: t)
                let plan = DaySentencePlan(agenda: DayAgenda(day: day(n), events: events, tasks: tasks), clock: clock)
                put("daySentence(\(n), e\(e), t\(t))", [plan.dayLine, plan.emptyLine, plan.eventsText, plan.andWord, plan.tasksText].map { $0 ?? "-" }.joined(separator: " | "))
            }
        }

        // Editor
        out.append("# Editor")
        L.use(locale)
        let editor: [(String, String)] = [
            ("close", L.close), ("event", L.event), ("task", L.task), ("itemType", L.itemType), ("addEvent", L.addEvent),
            ("addTask", L.addTask), ("save", L.save), ("newEvent", L.newEvent), ("newTask", L.newTask), ("editEvent", L.editEvent),
            ("editTask", L.editTask), ("title", L.title), ("changeIcon", L.changeIcon), ("markDone", L.markDone),
            ("markNotDone", L.markNotDone), ("deleteEvent", L.deleteEvent), ("deleteTask", L.deleteTask),
            ("opensPicker", L.opensPicker), ("readOnly", L.readOnly), ("readOnlyBadge", L.readOnlyBadge),
            ("invitation", L.invitation), ("invitationBadge", L.invitationBadge), ("invitationDeleteTitle", L.invitationDeleteTitle),
            ("invitationDeleteBody", L.invitationDeleteBody), ("itemGone", L.itemGone), ("noDate", L.noDate), ("anyTime", L.anyTime),
            ("allDay", L.allDay), ("setATime", L.setATime), ("date", L.date), ("time", L.time), ("category", L.category),
            ("alert", L.alert), ("previousMonth", L.previousMonth), ("nextMonth", L.nextMonth), ("today", L.today),
            ("starts", L.starts), ("ends", L.ends), ("at", L.at), ("plusOneDay", L.plusOneDay),
            ("rangeNextDay", L.rangeNextDay("9:00 – 1:00")), ("rangePlusDays", L.rangePlusDays("9:00 – 1:00", 3)),
            ("hour", L.hour), ("minute", L.minute), ("amPM", L.amPM), ("icon", L.icon), ("chooseIcon", L.chooseIcon),
            ("searchIcons", L.searchIcons), ("clearSearch", L.clearSearch), ("noIconsFound", L.noIconsFound),
            ("autoIconNote", L.autoIconNote), ("opensIconSheet", L.opensIconSheet), ("autoIcon", L.autoIcon("Gym")),
            ("auto", L.auto), ("none", L.none), ("alertsNeedTime", L.alertsNeedTime), ("defaultAlertNote", L.defaultAlertNote("10 min before")),
            ("discardTitle", L.discardTitle), ("discardBody", L.discardBody("Gym")), ("discardBodyNew", L.discardBodyNew),
            ("keepEditing", L.keepEditing), ("discard", L.discard), ("repeatSaveTitle", L.repeatSaveTitle),
            ("repeatDeleteTitle", L.repeatDeleteTitle), ("repeatBody", L.repeatBody), ("repeatConvertTitle", L.repeatConvertTitle),
            ("repeatConvertBody", L.repeatConvertBody), ("thisEventOnly", L.thisEventOnly), ("allFutureEvents", L.allFutureEvents),
            ("allEvents", L.allEvents), ("cancel", L.cancel), ("repeatLabel", L.repeatLabel), ("doesNotRepeat", L.doesNotRepeat),
            ("customRepeat", L.customRepeat), ("repeatNever", L.repeatNever), ("repeatDaily", L.repeatDaily),
            ("repeatWeekdays", L.repeatWeekdays), ("repeatWeekly", L.repeatWeekly), ("repeatBiweekly", L.repeatBiweekly),
            ("repeatMonthly", L.repeatMonthly), ("repeatEnds", L.repeatEnds), ("repeatNoEnd", L.repeatNoEnd),
            ("repeatOnDate", L.repeatOnDate), ("repeatAfterCount", L.repeatAfterCount), ("repeatLastDay", L.repeatLastDay),
            ("repeatCount", L.repeatCount), ("fewer", L.fewer), ("more", L.more), ("repeatTimes(1)", L.repeatTimes(1)),
            ("repeatTimes(5)", L.repeatTimes(5)), ("repeatUntil", L.repeatUntil("Jan 30")), ("repeatWithEnd", L.repeatWithEnd("Weekly", "until Jan 30")),
            ("repeatRuleBody", L.repeatRuleBody), ("addedTo", L.addedTo(f.shortDate(day(3), today: today))), ("addedToSomeday", L.addedToSomeday),
            ("movedToSomeday", L.movedToSomeday), ("movedTo(Friday)", L.movedTo(f.shortDate(day(3), today: today))),
            ("movedTo(tomorrow)", L.movedTo(f.shortDate(day(1), today: today))),
            ("movedTo(far)", L.movedTo(f.shortDate(day(30), today: today))),
            ("deletedTemplate", L.deletedTemplate), ("undo", L.undo), ("changedToTask", L.changedToTask),
            ("changedToEvent", L.changedToEvent), ("dayBeforeAt", L.dayBeforeAt("9:00")), ("notificationsOff", L.notificationsOff),
            ("turnOnInSettings", L.turnOnInSettings),
        ]
        for (k, v) in editor { put("L.\(k)", v) }

        // Settings
        out.append("# Settings")
        let copy = clock.copy
        let statuses: [SyncStatus] = [.off, .restricted, .syncing, .upToDate, .paused, .offline, .storageFull, .needsSignIn, .restartNeeded, .storageUnavailable]
        for s in statuses {
            put("sync.label(\(s))", SyncCopy.label(s, copy))
            put("sync.explanation(\(s))", SyncCopy.explanation(s, copy))
            put("deleteAccount.iCloudNote(\(s))", DeleteAccountModel.iCloudNote(s, copy: copy))
            put("onboarding.usesICloud(\(s))", OnboardingModel.usesICloud(s))
        }
        put("headline(nil)", SettingsHomeModel.headline(firstName: nil, copy: copy))
        put("headline(Noor)", SettingsHomeModel.headline(firstName: "Noor", copy: copy))
        for n in [0, 1, 4] { put("categoriesLabel(\(n))", SettingsHomeModel.categoriesLabel(n, copy: copy)) }
        for d in [nil, 1, 2, 7] as [Int?] { put("weekStartLabel(\(d.map(String.init) ?? "nil"))", SettingsHomeModel.weekStartLabel(d, clock: clock)) }
        for a in [Appearance.system, .light, .dark] { put("appearance(\(a))", SettingsHomeModel.appearanceLabel(a, copy: copy)) }
        put("hour(24)", SettingsHomeModel.hourLabel(true, copy: copy))
        put("hour(12)", SettingsHomeModel.hourLabel(false, copy: copy))
        put("appleStepBody(iCloud)", OnboardingModel.appleStepBody(copy, iCloud: true))
        put("appleStepBody(local)", OnboardingModel.appleStepBody(copy, iCloud: false))
        for n in [0, 1, 3] { put("onboarding.calendarsResult(connected,\(n))", OnboardingModel.calendarsResult(.connected, count: n, copy: copy)) }
        put("onboarding.calendarsResult(denied)", OnboardingModel.calendarsResult(.denied, count: 0, copy: copy))
        put("farewell(deleted)", DeleteAccountModel.farewell(.deleted, copy: copy))
        put("farewell(later)", DeleteAccountModel.farewell(.deletedCloudPending, copy: copy))
        for n in [1, 3] { put("itemsPhrase(\(n))", CategoryEditing.itemsPhrase(n, copy: copy)) }
        for c in CategoryColor.allCases { put("colorName(\(c))", CategoryEditing.colorName(c, copy: copy)) }
        put("samples", SettingsCalendar.samples(locale: locale).map { "\($0.title)|\($0.sourceTitle)" })
        return out.joined(separator: "\n") + "\n"
    }

    static func forecastFor(_ word: WeatherWord) -> DayForecast {
        switch word {
        case .clear: DayForecast(year: 2026, month: 1, day: 23, sky: .clear, highC: 12, lowC: 4)
        case .cloudy: DayForecast(year: 2026, month: 1, day: 23, sky: .cloudy, highC: 12, lowC: 4)
        case .rain: DayForecast(year: 2026, month: 1, day: 23, sky: .rain, highC: 12, lowC: 4, precipitationChance: 0.8, precipitation: .rain)
        case .snow: DayForecast(year: 2026, month: 1, day: 23, sky: .snow, highC: 0, lowC: -4, precipitationChance: 0.8, precipitation: .snow)
        case .cold: DayForecast(year: 2026, month: 1, day: 23, sky: .clear, highC: 2, lowC: -7)
        case .hot: DayForecast(year: 2026, month: 1, day: 23, sky: .clear, highC: 33, lowC: 24)
        }
    }
}
