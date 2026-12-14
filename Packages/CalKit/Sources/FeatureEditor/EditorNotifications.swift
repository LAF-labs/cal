import SwiftUI

/// The sheet reads notification permission through this entry (`EditorNotifications` lives in CalEngine).
extension EnvironmentValues {
    @Entry public var editorNotifications: EditorNotifications = .live
}
