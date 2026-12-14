import Foundation
import CalCore

/// Category manager rules, independent of the UI (tested directly).
@MainActor
public struct CategoryEditing {
    public let store: any CalendarStore
    public let clock: Clock

    public init(store: any CalendarStore, clock: Clock) {
        self.store = store
        self.clock = clock
    }

    /// One category per colour token, at most 8.
    public static var limit: Int { min(8, CategoryColor.allCases.count) }

    public var categories: [CalCategory] { store.categories.sorted { $0.order < $1.order } }
    public var canAdd: Bool { store.categories.count < Self.limit }
    public var canDelete: Bool { store.categories.count > 1 }

    /// Colours not used by another category.
    public func freeColors(excluding id: CalCategory.ID? = nil) -> Set<CategoryColor> {
        let used = Set(store.categories.filter { $0.id != id }.map(\.colorToken))
        return Set(CategoryColor.allCases).subtracting(used)
    }

    /// Adds "New category" with the first free colour, at the end. Nil when full.
    @discardableResult
    public func add(name: String) -> CalCategory? {
        guard canAdd, let color = CategoryColor.allCases.first(where: freeColors().contains) else { return nil }
        let category = CalCategory(name: name, colorToken: color, order: (categories.last?.order ?? -1) + 1)
        store.save(category)
        return category
    }

    /// Saves a trimmed name (max 24); an empty name keeps the old one. Untouched built-in names
    /// (shown localised) are left as they are so they keep following the language.
    public func rename(_ category: CalCategory, to raw: String) {
        let name = String(raw.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(24))
        guard !name.isEmpty, name != category.name, name != category.localizedName(locale: clock.locale) else { return }
        var updated = category
        updated.name = name
        store.save(updated)
    }

    /// Recolours when the colour is free (no duplicates).
    public func recolor(_ category: CalCategory, to color: CategoryColor) {
        guard color != category.colorToken, freeColors(excluding: category.id).contains(color) else { return }
        var updated = category
        updated.colorToken = color
        store.save(updated)
    }

    /// Saves `ids` order as 0, 1, 2… (only the ones that changed).
    public func reorder(_ ids: [CalCategory.ID]) {
        for (index, id) in ids.enumerated() {
            guard var category = store.category(id: id), category.order != index else { continue }
            category.order = index
            store.save(category)
        }
    }

    // MARK: Delete

    /// Tasks and events filed under the category (the store's count: a series counts once).
    public func itemCount(in id: CalCategory.ID) -> Int { store.itemCount(inCategory: id) }

    /// Moves the category's items to `target`, then deletes it. Returns previous values for Undo.
    @discardableResult
    public func delete(_ category: CalCategory, moveItemsTo target: CalCategory.ID) -> CategoryDeletion? {
        guard canDelete, let deletion = store.deleteCategory(category, moveItemsTo: target) else { return nil }
        reorder(categories.map(\.id))
        return deletion
    }

    /// Undo for `delete`: the category comes back with its items.
    public func restore(_ deletion: CategoryDeletion) {
        store.save(deletion.category)
        for task in deletion.tasks { store.save(task) }
        for event in deletion.events { store.save(event) }
        var ids = categories.map(\.id).filter { $0 != deletion.category.id }
        ids.insert(deletion.category.id, at: min(deletion.category.order, ids.count))
        reorder(ids)
    }
}

// MARK: - Categories page

/// Title, message and "Move N items to …" choices for deleting a category.
public struct CategoryDeletePrompt: Equatable {
    public struct Choice: Equatable, Identifiable {
        public var title: String
        /// Where the items go.
        public var target: CalCategory.ID
        public var id: CalCategory.ID { target }
    }
    public var title: String
    public var message: String?
    public var cancel: String
    public var choices: [Choice]
}

extension CategoryEditing {
    /// Store order, or the live `order` while a row is dragged (ids that no longer exist drop out,
    /// new ones go last).
    public func displayed(order: [CalCategory.ID]) -> [CalCategory] {
        let byID = Dictionary(uniqueKeysWithValues: store.categories.map { ($0.id, $0) })
        let ids = order.filter { byID[$0] != nil }
        let rest = categories.filter { !ids.contains($0.id) }
        return ids.compactMap { byID[$0] } + rest
    }

    /// Moves `id` one or more places in `ids` (VoiceOver's move up / down). Nil when it can't move.
    public static func moving(_ id: CalCategory.ID, by step: Int, in ids: [CalCategory.ID]) -> [CalCategory.ID]? {
        var ids = ids
        guard let from = ids.firstIndex(of: id) else { return nil }
        let to = max(0, min(ids.count - 1, from + step))
        guard to != from else { return nil }
        let item = ids.remove(at: from)
        ids.insert(item, at: to)
        return ids
    }

    /// "Add category": a new one with the first free colour (nil at the limit).
    public func addNew() -> CalCategory? {
        add(name: clock.copy("New category"))
    }

    public static func itemsPhrase(_ n: Int, copy: Copy) -> String {
        copy("%lld items", n)
    }

    /// The delete question: plain Delete for an empty category, else one choice per other category.
    public func deletePrompt(_ category: CalCategory) -> CategoryDeletePrompt {
        let copy = clock.copy
        let name = category.localizedName(locale: clock.locale)
        let n = itemCount(in: category.id)
        let targets = categories.filter { $0.id != category.id }
        var choices: [CategoryDeletePrompt.Choice] = []
        if n == 0, let first = targets.first {
            choices = [.init(title: copy("Delete"), target: first.id)]
        } else {
            choices = targets.map { target in
                let targetName = target.localizedName(locale: clock.locale)
                return .init(title: copy("Move %1$@ to %2$@", Self.itemsPhrase(n, copy: copy), targetName),
                             target: target.id)
            }
        }
        return CategoryDeletePrompt(
            title: copy("Delete “%@”?", name),
            message: n > 0 ? copy("%lld items use it. Choose where they go.", n) : nil,
            cancel: copy("Cancel"),
            choices: choices)
    }

    /// Deletes with an Undo toast. Returns false when nothing was deleted (the last category).
    @discardableResult
    public func deleteWithUndo(_ category: CalCategory, moveItemsTo target: CalCategory.ID,
                               effects: EngineEffects) -> Bool {
        var deletion: CategoryDeletion?
        effects.animate(.move) { deletion = delete(category, moveItemsTo: target) }
        guard let deletion else { return false }
        effects.haptic(.success)
        let name = category.localizedName(locale: clock.locale)
        let restore = self
        effects.showToast(Toast(clock.copy("Deleted “%@”"),
                                subject: name, actionTitle: clock.copy("Undo"), categoryID: target) {
            restore.restore(deletion)
        })
        return true
    }

    /// Spoken colour names for the swatches.
    public static func colorName(_ color: CategoryColor, copy: Copy) -> String {
        switch color.rawValue {
        case "blue": copy("Blue")
        case "coral": copy("Coral")
        case "lilac": copy("Lilac")
        case "green": copy("Green")
        case "teal": copy("Teal")
        case "pink": copy("Pink")
        case "amber": copy("Amber")
        case "slate": copy("Slate")
        default: color.rawValue.capitalized
        }
    }
}
