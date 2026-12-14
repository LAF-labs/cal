import SwiftUI
import CalCore

// `SettingsServices`, `SyncStatus`, `CalendarPermission`, `SettingsCalendar` and
// `ExportDiagnosticsAction` live in CalEngine; the environment entries and colours stay here.

extension SettingsCalendar {
    var color: Color {
        guard let rgb else { return .gray }
        return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

extension EnvironmentValues {
    /// Data-layer hooks for Settings. The App injects a live value built from `CalDataStack`.
    @Entry public var settingsServices: SettingsServices = .placeholder
}


extension EnvironmentValues {
    @Entry public var exportDiagnostics: ExportDiagnosticsAction? = nil
}
