import SwiftUI
import CalCore
import CalDesign

/// Namespace for this feature. Strings live in `Resources/Localizable.xcstrings` (`bundle: .module`).
public enum FeatureEditorModule {
    /// In the sheet's language (the clock's locale, as `L` follows it), not the system's.
    public static var title: String { L.s("New item") }
}
