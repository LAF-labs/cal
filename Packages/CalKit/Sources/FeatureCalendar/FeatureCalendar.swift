// Placeholder created by the foundation session.
// Owner: the calendar session. Replace freely; keep the module importable by App.
import SwiftUI
import CalCore
import CalDesign

/// Namespace for this feature. Screen strings live in `CalendarCopy` and follow `clock.locale`;
/// the catalog in `Resources/Localizable.xcstrings` only holds this tab title (system language).
public enum FeatureCalendarModule {
    public static let title = String(localized: "Calendar", bundle: .module)
}
