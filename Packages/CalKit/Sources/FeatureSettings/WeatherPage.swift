import SwiftUI
import CalCore
import CalDesign

/// Settings › Weather (canvas board 13): show weather in the Today headline, the location
/// permission (approximate, While Using) and what to do about it, the weather data's legal page.
struct WeatherPage: View {
    @Environment(\.settingsServices) private var services
    @Environment(\.clock) private var clock
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.openURL) private var openURL
    @State private var isAsking = false

    var body: some View {
        @Bindable var prefs = prefsStore
        let copy = clock.copy
        let permission = services.locationPermission()
        SettingsPage(headline: [
            .words(copy("Weather.")), .lineBreak,
            .words(copy("The day’s weather, in the headline."), .muted),
        ]) {
            SettingsGroup {
                SwitchRow(icon: "sun", title: copy("Show weather"),
                          subtitle: copy("The day’s weather in Today’s headline."),
                          isOn: Binding(get: { prefs.prefs.showWeather }, set: { on in
                              prefs.prefs.showWeather = on
                              CalHaptics.tap(enabled: prefs.prefs.haptics)
                          }))
                    .accessibilityIdentifier("settings.showWeather")
                if prefs.prefs.showWeather {
                    RowContent(icon: "pin", title: copy("Location"),
                               subtitle: WeatherSettings.permissionDetail(permission, copy: copy)) {
                        RowValue(WeatherSettings.permissionLabel(permission, copy: copy))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("settings.location")
                }
            }

            if prefs.prefs.showWeather {
                switch WeatherSettings.action(permission) {
                case .ask:
                    SunButton(title: copy("Allow now")) {
                        guard !isAsking else { return }
                        isAsking = true
                        Task {
                            _ = await services.requestLocation()
                            isAsking = false
                        }
                    }
                    .disabled(isAsking)
                    .padding(.horizontal, 20)
                case .openSettings:
                    SunButton(title: copy("Turn on in iPhone Settings")) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .padding(.horizontal, 20)
                case .none:
                    EmptyView()
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Note(copy("Temperature units are in Settings › Display."))
                Button(copy("Weather data sources")) { openURL(services.weatherLegalURL()) }
                    .calFont(.meta)
                    .foregroundStyle(CalColor.text3)
                    .underline()
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
    }
}
