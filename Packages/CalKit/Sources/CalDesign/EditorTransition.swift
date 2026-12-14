import SwiftUI
import CalCore

// The item sheet zooms out of the row or button that opened it (iOS 26 zoom transition).
// The app owns the namespace and injects it; features mark their sources; FeatureEditor
// presents with `.navigationTransition(.zoom(sourceID: EditorTransition.sourceID(for: request), in: ns))`.

public enum EditorTransition {
    /// Source id of the + button.
    public static let addSourceID = "editor-add"

    /// Source id convention: `request.id` for edits (mark rows with
    /// `.editorTransitionSource(EditorRequest.edit(item.itemID).id)`), the + button for new items.
    public static func sourceID(for request: EditorRequest) -> String {
        switch request {
        case .new: addSourceID
        case .edit: request.id
        }
    }
}

extension EnvironmentValues {
    /// Namespace shared by editor transition sources and the editor sheet. Nil = no zoom.
    @Entry public var editorTransitionNamespace: Namespace.ID? = nil
}

extension View {
    /// Marks this view as where the item sheet zooms from. No-op when no namespace is installed.
    public func editorTransitionSource(_ id: some Hashable) -> some View {
        modifier(EditorTransitionSourceModifier(id: AnyHashable(id)))
    }
}

private struct EditorTransitionSourceModifier: ViewModifier {
    let id: AnyHashable
    @Environment(\.editorTransitionNamespace) private var namespace

    func body(content: Content) -> some View {
        if let namespace {
            content.matchedTransitionSource(id: id, in: namespace)
        } else {
            content
        }
    }
}
