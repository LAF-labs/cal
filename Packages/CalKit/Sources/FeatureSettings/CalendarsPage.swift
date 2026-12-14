import SwiftUI
import CalCore
import CalDesign

/// Calendars from the iPhone's Calendar app: access, which ones show, where new events go.
struct CalendarsPage: View {
    @Environment(\.settingsServices) private var services
    @Environment(\.clock) private var clock
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.openURL) private var openURL
    /// The access prompt (CalEngine).
    @State private var model = CalendarsPageModel()

    var body: some View {
        let copy = clock.copy
        let access = services.calendarAccess()
        SettingsPage(headline: [
            .words(copy("Calendars.")), .lineBreak,
            .words(copy("Your other plans, alongside."), .muted),
        ]) {
            switch CalendarsPageModel.content(for: access) {
            case .list:
                calendarList(copy)
            case .ask:
                PermissionCard(
                    text: copy("Show events from iCloud, Google and other calendars on this iPhone next to your plans. Changes you make there are saved back."),
                    actionTitle: copy("Show my calendars")) {
                    model.requestAccess(services)
                }
                .disabled(model.isAsking)
            case .openSettings(.writeOnly):
                PermissionCard(
                    text: copy("Cal can add events to your calendars but can’t show them. Allow full access in Settings to see them here."),
                    actionTitle: copy("Open Settings"), action: openSettings)
            case .openSettings:
                PermissionCard(
                    text: copy("Cal doesn’t have access to your calendars. You can allow it in Settings any time."),
                    actionTitle: copy("Open Settings"), action: openSettings)
            case .restricted:
                PermissionCard(
                    text: copy("Calendar access is restricted on this iPhone, for example by Screen Time."),
                    actionTitle: nil, action: {})
            }
        }
    }

    @ViewBuilder
    private func calendarList(_ copy: Copy) -> some View {
        let calendars = services.calendars()
        let hidden = services.hiddenCalendarIDs()
        let sources = CalendarsPageModel.sources(calendars)
        if calendars.isEmpty {
            Note(copy("No other calendars on this iPhone."))
                .padding(.horizontal, 20)
        }
        ForEach(sources, id: \.self) { source in
            SettingsGroup(source) {
                ForEach(calendars.filter { $0.sourceTitle == source }) { calendar in
                    CalendarRow(calendar: calendar, isOn: Binding(
                        get: { !hidden.contains(calendar.id) },
                        set: { on in
                            services.setCalendarHidden(calendar.id, !on)
                            CalHaptics.tap(enabled: prefsStore.prefs.haptics)
                        }))
                }
            }
        }

        if services.supportsDefaultCalendar, let set = services.setDefaultCalendarID {
            let current = services.defaultCalendarID?()
            let writable = CalendarsPageModel.destinations(calendars)
            SettingsGroup(copy("New events go to")) {
                DestinationRow(title: "Cal", subtitle: copy("Synced with your iCloud"),
                               color: CalColor.sun, isSelected: current == nil) { set(nil); tap() }
                ForEach(writable) { calendar in
                    DestinationRow(title: calendar.title, subtitle: calendar.sourceTitle, color: calendar.color,
                                   isSelected: current == calendar.id) { set(calendar.id); tap() }
                }
            }
        }
    }

    private func tap() { CalHaptics.tap(enabled: prefsStore.prefs.haptics) }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}

private struct CalendarRow: View {
    var calendar: SettingsCalendar
    @Binding var isOn: Bool
    @Environment(\.clock) private var clock

    var body: some View {
        HStack(spacing: 14) {
            Circle().fill(calendar.color).frame(width: 12, height: 12)
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(calendar.title).calFont(.bodyStrong).foregroundStyle(CalColor.text)
                if calendar.isReadOnly {
                    Text(clock.copy("View only")).calFont(.meta).foregroundStyle(CalColor.text3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
            SunSwitch(title: calendar.title, isOn: $isOn)
        }
        .padding(.leading, 14)
        .padding(.trailing, 16)
        .frame(minHeight: SettingsMetrics.rowHeight)
        .accessibilityElement(children: .combine)
    }
}

private struct DestinationRow: View {
    var title: String
    var subtitle: String
    var color: Color
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Circle().fill(color).frame(width: 12, height: 12).frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).calFont(.bodyStrong).foregroundStyle(CalColor.text)
                    Text(subtitle).calFont(.meta).foregroundStyle(CalColor.text3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
                CalIcon("check", size: 18)
                    .foregroundStyle(CalColor.sun)
                    .opacity(isSelected ? 1 : 0)
            }
            .padding(.leading, 14)
            .padding(.trailing, 16)
            .frame(minHeight: SettingsMetrics.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Explanation + one action, for permission states.
struct PermissionCard: View {
    var text: String
    var actionTitle: String?
    var action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(text)
                .calFont(.body)
                .foregroundStyle(CalColor.text2)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle { SunButton(title: actionTitle, action: action) }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
    }
}

#Preview("Calendars") {
    NavigationStack { CalendarsPage().settingsChrome() }
        .environment(\.clock, .preview)
        .environment(\.settingsServices, .preview())
        .preferredColorScheme(.dark)
}
