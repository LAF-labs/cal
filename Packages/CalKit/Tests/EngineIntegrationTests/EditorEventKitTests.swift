import Foundation
import Testing
import CalCore
@testable import CalData
@testable import CalEngine

/// The engine QA report's P0/P1 scenarios end to end: the editor (`EditorModel`) writes through
/// the real `LiveStore` into a span-aware fake EventKit, and the test reads what landed there.
@MainActor
@Suite(.serialized) struct EditorEventKitTests {

    // MARK: EL-1 — saving writes only what the person changed

    /// An iCloud event with location, notes, URL, New York time zone and busy. Only the category
    /// changes: EventKit isn't written at all, and every detail is still there.
    @Test func el1CategoryOnlyChangeLeavesEventKitUntouched() throws {
        let fake = SpanFakeCalendarSource()
        fake.addSeries("ek-1", title: "Planning", start: at(23, 15), weeks: 1, recurrence: nil)
        let store = makeStore(external: fake)
        let e = try #require(store.events(on: day(23)).first { $0.title == "Planning" })
        let m = editor(e, store: store)
        let target = e.categoryID == CalCategory.healthID ? CalCategory.homeID : CalCategory.healthID
        m.draft.setCategory(target)
        #expect(m.canSave)
        #expect(m.requestSave() != .nothing)

        #expect(fake.updates.isEmpty, "a category change is Cal's own: no EventKit write")
        let item = try #require(fake.occurrences("ek-1").first)
        #expect(item.location == "Room 4")
        #expect(item.notes == "Bring the deck")
        #expect(item.url == URL(string: "https://example.com/meet"))
        #expect(item.timeZoneID == "America/New_York")
        #expect(item.availability == .busy)
        #expect(store.events(on: day(23)).first { $0.title == "Planning" }?.categoryID == target)
        #expect(store.lastError == nil)
    }

    /// A title edit writes the title, and leaves every detail field alone (nil = untouched).
    @Test func el1TitleEditSendsNoDetailClears() throws {
        let fake = SpanFakeCalendarSource()
        fake.addSeries("ek-1", title: "Planning", start: at(23, 15), weeks: 1, recurrence: nil)
        let store = makeStore(external: fake)
        let e = try #require(store.events(on: day(23)).first)
        let m = editor(e, store: store)
        m.draft.setTitle("Planning v2")
        _ = m.requestSave()

        let update = try #require(fake.updates.last?.update)
        #expect(update.title == "Planning v2")
        #expect(update.location == nil && update.place == nil && update.notes == nil)
        #expect(update.url == nil && update.timeZoneID == nil && update.availability == nil)
        #expect(update.start == at(23, 15) && update.end == at(23, 16), "the time is the stored one, exactly")
        let item = try #require(fake.occurrences("ek-1").first)
        #expect(item.title == "Planning v2")
        #expect(item.notes == "Bring the deck" && item.location == "Room 4" && item.timeZoneID == "America/New_York")
    }

    /// A read-only (subscribed) calendar's event: the category can change, as Cal metadata only;
    /// nothing goes to EventKit and nothing fails.
    @Test func el1ReadOnlyCalendarCategoryIsCalMetadataOnly() throws {
        let fake = SpanFakeCalendarSource()
        fake.addSeries("hol", title: "Seollal", start: at(23, 0), weeks: 1, recurrence: nil, calendarID: "holidays")
        let store = makeStore(external: fake)
        let e = try #require(store.events(on: day(23)).first { $0.title == "Seollal" })
        #expect(e.isReadOnly)
        #expect(e.categoryID != CalCategory.homeID)
        let m = editor(e, store: store)
        #expect(m.canOpen(.category))
        #expect(!m.canOpen(.time) && !m.canOpen(.date) && !m.canOpen(.alert))
        m.draft.setCategory(CalCategory.homeID)
        // Anything else typed into the draft by a redesigned view is dropped for a read-only event.
        m.draft.setTitle("Renamed")
        #expect(m.canSave)
        #expect(m.requestSave() != .nothing)

        #expect(fake.writes == 0)
        #expect(store.lastError == nil)
        let after = try #require(store.events(on: day(23)).first { $0.id == e.id })
        #expect(after.categoryID == CalCategory.homeID)
        #expect(after.title == "Seollal")
    }

    /// Cal's own events keep their details through an edit too.
    @Test func el1AppEventKeepsItsDetails() throws {
        let store = makeStore()
        store.save(CalEvent(title: "Lunch", start: at(23, 12), end: at(23, 13), categoryID: CalCategory.personalID,
                            location: "Cafe Onion", notes: "Table for 3", url: URL(string: "https://onion.example"),
                            timeZoneID: "Asia/Seoul", availability: .free))
        let e = try #require(store.events(on: day(23)).first { $0.title == "Lunch" })
        let m = editor(e, store: store)
        m.draft.setCategory(CalCategory.workID)
        m.draft.setTitle("Team lunch")
        _ = m.requestSave()
        let after = try #require(store.event(id: e.id))
        #expect(after.title == "Team lunch" && after.categoryID == CalCategory.workID)
        #expect(after.location == "Cafe Onion" && after.notes == "Table for 3")
        #expect(after.url == URL(string: "https://onion.example") && after.timeZoneID == "Asia/Seoul" && after.availability == .free)
    }

    // MARK: EL-2 — rules Cal can't express still get the scope prompt and EventKit's spans

    private func yearlyStore() throws -> (SpanFakeCalendarSource, LiveStore, CalEvent) {
        let fake = SpanFakeCalendarSource()
        // "Mon/Wed/Fri", "2nd Tuesday", yearly…: EventKit has a rule Cal can't show (recurrence nil).
        fake.addSeries("ek-gym", title: "Gym", start: at(19, 7), weeks: 4, unsupported: true)
        let store = makeStore(external: fake)
        let occurrence = try #require(store.events(on: day(26)).first { $0.title == "Gym" })
        #expect(occurrence.recurrenceIsReadOnly)
        return (fake, store, occurrence)
    }

    @Test func el2DeleteOneOccurrenceAsksAndDeletesOnlyIt() throws {
        let (fake, store, occurrence) = try yearlyStore()
        let m = editor(occurrence, store: store)
        #expect(m.isRecurring)
        #expect(m.requestDelete() == .askScope)
        #expect(m.prompt == .repeatDelete)
        _ = m.remove(scope: .thisEvent)

        #expect(fake.deletes.count == 1)
        #expect(fake.deletes.first?.span == .thisEvent)
        #expect(fake.deletes.first?.occurrenceStart == at(26, 7))
        let starts = fake.occurrences("ek-gym").map { $0.start }
        #expect(starts == [at(19, 7), at(2, 7, month: 2), at(9, 7, month: 2)])
    }

    @Test func el2DeleteFollowingKeepsEarlierOnes() throws {
        let (fake, store, occurrence) = try yearlyStore()
        let m = editor(occurrence, store: store)
        #expect(m.requestDelete() == .askScope)
        _ = m.remove(scope: .futureEvents)
        #expect(fake.deletes.first?.span == .futureEvents)
        let starts = fake.occurrences("ek-gym").map { $0.start }
        #expect(starts == [at(19, 7)])
    }

    @Test func el2EditOneOccurrenceChangesOnlyIt() throws {
        let (fake, store, occurrence) = try yearlyStore()
        let m = editor(occurrence, store: store)
        m.draft.setTitle("Gym (legs)")
        #expect(m.requestSave() == .askScope)
        #expect(m.prompt == .repeatSave)
        // The rule can't change, so "This event only" is offered.
        #expect(m.promptContent?.buttons.contains { $0.action == .scope(.thisEvent) } == true)
        _ = m.commit(scope: .thisEvent)

        let last = try #require(fake.updates.last)
        #expect(last.span == .thisEvent && last.occurrenceStart == at(26, 7))
        #expect(last.update.recurrence == nil, "the rule is never rewritten")
        let titles = fake.occurrences("ek-gym").map { $0.title }
        #expect(titles == ["Gym", "Gym (legs)", "Gym", "Gym"])
        let kept = fake.items.allSatisfy { $0.hasUnsupportedRecurrence }
        #expect(kept)
    }

    @Test func el2RuleIsShownReadOnly() throws {
        let (_, store, occurrence) = try yearlyStore()
        let m = editor(occurrence, store: store)
        #expect(m.repeatChip == L.customRepeat)
        #expect(!m.canOpen(.recurrence))
        m.toggle(.recurrence)
        #expect(m.panel == nil)
        m.draft.setRepeat(.daily)
        #expect(!m.isDirty, "picking a rule over one Cal can't express is ignored")
    }

    @Test func el2ConvertOneOccurrenceToTaskAsksTheScope() throws {
        let (fake, store, occurrence) = try yearlyStore()
        let m = editor(occurrence, store: store)
        m.draft.convert(to: .task, clock: clock, prefs: .preview)
        #expect(m.requestSave() == .askScope)
        #expect(m.prompt == .repeatConvert)
        _ = m.commit(scope: .thisEvent)
        let spans = fake.deletes.map { $0.span }
        #expect(spans == [.thisEvent])
        #expect(fake.occurrences("ek-gym").count == 3)
        #expect(store.tasks.contains { $0.title == "Gym" })
    }

    // MARK: EL-3 — a series Undo reverts the series on its toast

    /// Two Cal series: A moved to another day (toast), then B edited with no day move (no toast).
    /// A's Undo puts A back and leaves B as edited.
    @Test func el3UndoRevertsTheToastsSeriesNotTheLastOne() throws {
        let store = makeStore()
        store.save(CalEvent(title: "Gym", start: at(19, 7), end: at(19, 8), categoryID: CalCategory.healthID, recurrence: Recurrence(.weekly)))
        store.save(CalEvent(title: "Standup", start: at(19, 10), end: at(19, 10, 15), categoryID: CalCategory.workID, recurrence: Recurrence(.daily)))
        let gym = try #require(store.events(on: day(26)).first { $0.title == "Gym" })
        let standup = try #require(store.events(on: day(26)).first { $0.title == "Standup" })

        let a = editor(gym, store: store)
        a.draft.setDay(day(27), clock: clock)
        let toast = try #require(a.commit(scope: .futureEvents))

        let b = editor(standup, store: store)
        b.draft.setStart(11 * 60)
        #expect(b.commit(scope: .allEvents) == nil) // no day move, no toast

        toast.action?()
        #expect(store.events(on: day(26)).contains { $0.title == "Gym" }, "Gym is back on Mondays")
        #expect(!store.events(on: day(27)).contains { $0.title == "Gym" })
        let standupAfter = try #require(store.events(on: day(28)).first { $0.title == "Standup" })
        #expect(cal.component(.hour, from: standupAfter.start) == 11, "Standup keeps its edit")
    }

    /// The report's first path: Gym edited (All events, toast long gone), then one iCloud Standup
    /// occurrence deleted (This event). Its Undo never touches Gym.
    @Test func el3UndoOfAnEventKitDeleteLeavesTheEarlierCalSeriesAlone() throws {
        let fake = SpanFakeCalendarSource()
        fake.addSeries("ek-standup", title: "Standup", start: at(19, 10), weeks: 4)
        let store = makeStore(external: fake)
        store.save(CalEvent(title: "Gym", start: at(19, 7), end: at(19, 8), categoryID: CalCategory.healthID, recurrence: Recurrence(.weekly)))
        let gym = try #require(store.events(on: day(26)).first { $0.title == "Gym" })
        let a = editor(gym, store: store)
        a.draft.setStart(18 * 60)
        _ = a.commit(scope: .allEvents)

        let standup = try #require(store.events(on: day(26)).first { $0.title == "Standup" })
        let b = editor(standup, store: store)
        #expect(b.requestDelete() == .askScope)
        let toast = try #require(b.remove(scope: .thisEvent))
        toast.action?()

        let gymAfter = try #require(store.events(on: day(2, month: 2)).first { $0.title == "Gym" })
        #expect(cal.component(.hour, from: gymAfter.start) == 18, "Gym keeps its new time")
        let back = store.events(on: day(26)).filter { $0.title == "Standup" }
        #expect(back.count == 1, "the deleted occurrence comes back")
        #expect(back.first.map { cal.component(.hour, from: $0.start) } == 10)
        #expect(fake.occurrences("ek-standup").count == 3, "the other occurrences were never touched")
    }

    @Test func el3UndoOfAWholeEventKitSeriesDeleteBringsTheSeriesBack() throws {
        let fake = SpanFakeCalendarSource()
        fake.addSeries("ek-standup", title: "Standup", start: at(19, 10), weeks: 4)
        let store = makeStore(external: fake)
        let standup = try #require(store.events(on: day(26)).first { $0.title == "Standup" })
        let m = editor(standup, store: store)
        #expect(m.requestDelete() == .askScope)
        let toast = try #require(m.remove(scope: .allEvents))
        #expect(fake.items.isEmpty)
        toast.action?()
        // Re-created as one series from its first occurrence (the fake doesn't expand rules).
        #expect(fake.creates.count == 1)
        let made = try #require(fake.items.first)
        #expect(made.calendarID == "icloud" && made.start == at(19, 10))
        #expect(made.rules == [ExternalRule(Recurrence(.weekly))], "with its rule, written raw")
        #expect(made.location == "Room 4" && made.notes == "Bring the deck", "and its details")
        let back = store.events(on: day(19)).filter { $0.title == "Standup" }
        #expect(back.count == 1 && back.first?.id == standup.id, "under the same Cal id")
    }

    // MARK: Invitations (the organizer's fields are theirs; alerts and Cal's extras are the user's)

    @Test func invitationLetsOnlyAlertsCategoryAndIconChange() throws {
        let fake = SpanFakeCalendarSource()
        fake.addInvitation("ek-review", title: "Design review", start: at(26, 14))
        let store = makeStore(external: fake)
        let invite = try #require(store.events(on: day(26)).first { $0.title == "Design review" })
        #expect(invite.isInvitation)
        let m = editor(invite, store: store)
        #expect(m.isInvitation && m.isLocked && !m.isReadOnly)
        #expect(!m.canOpen(.time) && !m.canOpen(.date) && !m.canOpen(.recurrence))
        #expect(m.canOpen(.alert) && m.canOpen(.category))
        m.draft.setTitle("Renamed")
        m.draft.setStart(16 * 60)
        #expect(!m.canSave, "the organizer's fields don't count as a change")
        m.draft.alert = 600
        #expect(m.canSave)
        #expect(m.requestSave() == .saved(nil))
        #expect(fake.updates.count == 1, "the alert is the user's: it goes to EventKit")
        let after = try #require(fake.occurrences("ek-review").first)
        #expect(after.title == "Design review" && after.start == at(26, 14))
        #expect(after.alertOffsets == [600])
    }

    @Test func invitationCategoryOnlyChangeNeverTouchesEventKit() throws {
        let fake = SpanFakeCalendarSource()
        fake.addInvitation("ek-review", title: "Design review", start: at(26, 14))
        let store = makeStore(external: fake)
        let invite = try #require(store.events(on: day(26)).first { $0.title == "Design review" })
        let m = editor(invite, store: store)
        let other = invite.categoryID == CalCategory.healthID ? CalCategory.workID : CalCategory.healthID
        m.draft.setCategory(other)
        _ = m.requestSave()
        #expect(fake.writes == 0)
        #expect(store.events(on: day(26)).first { $0.title == "Design review" }?.categoryID == other)
    }

    @Test func deletingAnInvitationWarnsFirst() throws {
        let fake = SpanFakeCalendarSource()
        fake.addInvitation("ek-review", title: "Design review", start: at(26, 14))
        let store = makeStore(external: fake)
        let invite = try #require(store.events(on: day(26)).first { $0.title == "Design review" })
        let m = editor(invite, store: store)
        #expect(m.requestDelete() == .askScope)
        #expect(m.prompt == .invitationDelete)
        #expect(fake.deletes.isEmpty, "nothing is deleted before the person confirms")
        let content = try #require(m.promptContent)
        #expect(content.title == L.invitationDeleteTitle && content.message == L.invitationDeleteBody)
        var toast: Toast?
        _ = m.choose(.scope(.allEvents), notifications: .none) { toast = $0 }
        #expect(fake.deletes.count == 1 && fake.items.isEmpty)
        toast?.action?()
        #expect(store.events(on: day(26)).contains { $0.title == "Design review" }, "Undo brings it back")
    }

    @Test func deletingARepeatingInvitationAsksTheScopeWithTheWarning() throws {
        let fake = SpanFakeCalendarSource()
        fake.addInvitation("ek-sync", title: "Weekly sync", start: at(19, 11), weeks: 4)
        let store = makeStore(external: fake)
        let invite = try #require(store.events(on: day(26)).first { $0.title == "Weekly sync" })
        let m = editor(invite, store: store)
        #expect(m.requestDelete() == .askScope)
        #expect(m.prompt == .repeatDelete)
        #expect(m.promptContent?.message == L.invitationDeleteBody)
        _ = m.choose(.scope(.thisEvent), notifications: .none) { _ in }
        #expect(fake.occurrences("ek-sync").count == 3)
    }
}
