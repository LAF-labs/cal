import Foundation

/// CalEngine: the app's screens without SwiftUI.
///
/// Every Feature view renders values from here and sends its taps here as intents. A redesign can
/// replace any view and keep the behaviour, the copy and the QA fixes by binding to the same
/// models. Map of the API: `docs/engine-api.md`.
///
/// - Today: `TodayModel` → `TodayScreen` (headline, week, schedule, tasks card).
/// - Calendar: `CalendarModel`, `MonthData`, `DayAgenda`, `DaySentencePlan`, `MonthPickerModel`.
/// - Tasks: `TasksScreenModel`, `TaskList`, `TaskRowModel`, `TasksHeadlineCopy`.
/// - Editor: `EditorModel` (+ `EditorDraft`), `IconCatalog`, `L` (the sheet's copy).
/// - Settings: `SettingsHomeModel`, `CalendarsPageModel`, `CategoryEditing`, `DeleteAccountModel`,
///   `OnboardingModel`, `OnboardingStore`, `SettingsServices`.
public enum CalEngineModule {
    /// The engine's resource bundle (string tables: `Localizable` = the editor, `Tasks`).
    public static var bundle: Bundle { .module }
}
