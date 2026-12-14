import Foundation
import SwiftUI

// Features never import each other. They ask the app shell for cross-feature things through
// these environment actions; App wires them to the editor sheet, the toast host and Settings.

// MARK: - Editor

/// What the item sheet should open with.
public enum EditorRequest: Hashable, Sendable, Identifiable {
    /// A new item. `day` nil = Someday (tasks) / today (events); `time` = hour + minute, nil = default slot.
    case new(kind: ItemKind, day: Date?, time: DateComponents?)
    /// Edit an existing event or task (the detail sheet is the edit sheet). For a recurring event,
    /// `occurrenceStart` is the tapped occurrence's original start (occurrences share the series id).
    case edit(ItemID, occurrenceStart: Date? = nil)

    public var id: String {
        switch self {
        case let .new(kind, day, time):
            "new-\(kind.rawValue)-\(day?.timeIntervalSince1970 ?? -1)-\(time?.hour ?? -1):\(time?.minute ?? -1)"
        case let .edit(item, occurrence):
            "edit-\(item.kind.rawValue)-\(item.uuid.uuidString)-\(occurrence?.timeIntervalSince1970 ?? -1)"
        }
    }
}

public struct OpenEditorAction: Sendable {
    private let handler: @MainActor @Sendable (EditorRequest) -> Void

    public init(_ handler: @escaping @MainActor @Sendable (EditorRequest) -> Void) {
        self.handler = handler
    }

    @MainActor public func callAsFunction(_ request: EditorRequest) { handler(request) }
}

// MARK: - Toast

/// A transient message at the bottom of the screen, optionally with one action (Undo, Show…).
public struct Toast: Identifiable, Sendable {
    /// Placeholder for `subject` inside `text`.
    public static let subjectToken = "%@"

    public let id: UUID
    /// The message. With a `subject`, it holds `Toast.subjectToken` where the subject goes,
    /// e.g. `String(localized: "Deleted “%@”")` / KO "‘%@’ 삭제했어요".
    public var text: String
    /// Usually an item title. The toast truncates only this part, so the rest of the sentence
    /// (in Korean, the verb at the end) always stays visible.
    public var subject: String?
    public var actionTitle: String?
    public var action: (@MainActor @Sendable () -> Void)?
    /// Shows the category's colour dot when set.
    public var categoryID: CalCategory.ID?

    public init(
        _ text: String,
        subject: String? = nil,
        actionTitle: String? = nil,
        categoryID: CalCategory.ID? = nil,
        action: (@MainActor @Sendable () -> Void)? = nil
    ) {
        self.id = UUID()
        self.text = text
        self.subject = subject
        self.actionTitle = actionTitle
        self.action = action
        self.categoryID = categoryID
    }

    /// `text` with the subject filled in (VoiceOver, tests). Without a subject, `text` itself.
    public var fullText: String {
        guard let subject else { return text }
        return text.replacingOccurrences(of: Self.subjectToken, with: subject)
    }

    /// `text` split around the subject: (before, after). Nil without a subject or a placeholder.
    public var subjectParts: (before: String, after: String)? {
        guard subject != nil, let r = text.range(of: Self.subjectToken) else { return nil }
        return (String(text[..<r.lowerBound]), String(text[r.upperBound...]))
    }
}

extension Toast: Equatable {
    public static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

public struct ShowToastAction: Sendable {
    private let handler: @MainActor @Sendable (Toast) -> Void

    public init(_ handler: @escaping @MainActor @Sendable (Toast) -> Void) {
        self.handler = handler
    }

    @MainActor public func callAsFunction(_ toast: Toast) { handler(toast) }
}

// MARK: - Settings

public struct OpenSettingsAction: Sendable {
    private let handler: @MainActor @Sendable () -> Void

    public init(_ handler: @escaping @MainActor @Sendable () -> Void) {
        self.handler = handler
    }

    @MainActor public func callAsFunction() { handler() }
}

// MARK: - Show day

/// Switches to the Calendar tab with `day` selected (Today's week strip, "Show" in toasts).
public struct ShowDayAction: Sendable {
    private let handler: @MainActor @Sendable (Date) -> Void

    public init(_ handler: @escaping @MainActor @Sendable (Date) -> Void) {
        self.handler = handler
    }

    @MainActor public func callAsFunction(_ day: Date) { handler(day) }
}

// MARK: - Environment

extension EnvironmentValues {
    /// Opens the new/edit item sheet. No-op until the app shell installs it.
    @Entry public var openEditor = OpenEditorAction { _ in }
    /// Shows a toast. No-op until a toast host is installed (CalDesign `.toastHost()`).
    @Entry public var showToast = ShowToastAction { _ in }
    /// Opens Settings. No-op until the app shell installs it.
    @Entry public var openSettings = OpenSettingsAction {}
    /// Switches to Calendar with `day` selected. No-op until the app shell installs it.
    @Entry public var showDay = ShowDayAction { _ in }
}
