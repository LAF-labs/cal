import SwiftUI
import AuthenticationServices
import CalCore
import CalDesign

/// Settings: a full-screen page with its own navigation for the sub-pages (Categories, Calendars,
/// Licences, Delete account). Values save the moment they change.
///
/// Reads `\.prefsStore`, `\.calendarStore`, `\.clock`, `\.settingsServices` and an optional
/// `AccountStore` from the environment. `onClose` draws the glass back button on the first page
/// (the App's own back corner button isn't needed). After Delete account it calls `onClose` too;
/// the reset `AccountStore` then brings the welcome screens back.
public struct SettingsView: View {
    var onClose: (() -> Void)?
    @State private var path: [SettingsRoute] = []
    @Environment(\.clock) private var clock
    @Environment(AccountStore.self) private var account: AccountStore?

    public init(onClose: (() -> Void)? = nil) {
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack(path: $path) {
            SettingsHome()
                .settingsChrome()
                .environment(\.settingsBack, onClose.map(SettingsBackAction.init))
                .navigationDestination(for: SettingsRoute.self) { route in
                    SettingsSubpage { 
                        switch route {
                        case .categories: CategoriesPage()
                        case .calendars: CalendarsPage()
                        case .licences: LicencesPage()
                        case .deleteAccount: DeleteAccountPage(onDeleted: accountDeleted)
                        case .weather: WeatherPage()
                        }
                    }
                    .settingsChrome()
                }
        }
        .tint(CalColor.text)
    }

    private func accountDeleted() {
        // `DeleteAccountModel.delete` has reset the account already.
        path = []
        onClose?()
    }
}

/// A pushed page: its back button pops.
private struct SettingsSubpage<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        content.environment(\.settingsBack, SettingsBackAction { dismiss() })
    }
}

extension View {
    /// No navigation bar (each page draws its own back button that scrolls with it); app background.
    func settingsChrome() -> some View {
        self
            .toolbar(.hidden, for: .navigationBar)
            .background(SwipeBackEnabler().frame(width: 0, height: 0))
            .containerBackground(CalColor.bg, for: .navigation)
            .background(CalColor.bg.ignoresSafeArea())
    }
}

// MARK: - First page

struct SettingsHome: View {
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.calendarStore) private var store
    @Environment(\.clock) private var clock
    @Environment(\.settingsServices) private var services
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.exportDiagnostics) private var exportDiagnostics
    /// Notifications, diagnostics row and labels (CalEngine).
    @State private var model: SettingsHomeModel

    /// - Parameter notificationsDenied: initial permission state (snapshots); checked live on appear.
    init(notificationsDenied: Bool = false) {
        _model = State(initialValue: SettingsHomeModel(notificationsDenied: notificationsDenied))
    }

    var body: some View {
        @Bindable var prefs = prefsStore
        let copy = clock.copy
        let format = clock.format
        SettingsPage(headline: headline, isRoot: true) {
            AccountCard()

            if model.showsNotificationsNotice(prefs.prefs) {
                NoticeCard(
                    text: copy("Notifications are off for Cal, so alerts and the morning summary won’t arrive."),
                    actionTitle: copy("Open Settings")) {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                .padding(.top, 12)
            }

            SettingsGroup(copy("Planning")) {
                NavRow(icon: "palette", title: copy("Categories"), value: SettingsRoute.categories) {
                    HStack(spacing: 3) {
                        ForEach(store.categories) { Circle().fill($0.color).frame(width: 6, height: 6) }
                    }
                    .accessibilityElement()
                    .accessibilityLabel(SettingsHomeModel.categoriesLabel(store.categories.count, copy: copy))
                }
                MenuRow(icon: "bell", title: copy("Default alert"),
                        options: SettingsHomeModel.alertOptions.map { ($0, format.alertLabel($0, isTask: false)) },
                        selection: $prefs.prefs.defaultAlert,
                        valueLabel: format.alertLabel(prefs.prefs.defaultAlert, isTask: false))
                NavRow(icon: "cal", title: copy("Calendars"), value: SettingsRoute.calendars) {
                    RowValue(SettingsHomeModel.calendarsSummary(services, copy: copy))
                }
            }

            SettingsGroup(copy("Date & time")) {
                MenuRow(icon: "cal", title: copy("Week starts on"),
                        options: SettingsHomeModel.weekStartOptions.map { ($0, SettingsHomeModel.weekStartLabel($0, clock: clock)) },
                        selection: $prefs.prefs.weekStart,
                        valueLabel: SettingsHomeModel.weekdayName(clock.calendar.firstWeekday, clock: clock))
                MenuRow(icon: "clock", title: copy("Time format"),
                        options: [(nil, copy("Automatic")), (false, SettingsHomeModel.hourLabel(false, copy: copy)),
                                  (true, SettingsHomeModel.hourLabel(true, copy: copy))],
                        selection: $prefs.prefs.hour24,
                        valueLabel: SettingsHomeModel.hourLabel(clock.hour24, copy: copy))
                MenuRow(icon: "clock", title: copy("Default length"),
                        options: SettingsHomeModel.lengthOptions.map { ($0, format.durationWords($0)) },
                        selection: $prefs.prefs.defaultLength,
                        valueLabel: format.durationWords(prefs.prefs.defaultLength))
            }

            SettingsGroup(copy("Display")) {
                MenuRow(icon: "moon", title: copy("Appearance"),
                        options: Appearance.allCases.map { ($0, SettingsHomeModel.appearanceLabel($0, copy: copy)) },
                        selection: $prefs.prefs.appearance,
                        valueLabel: SettingsHomeModel.appearanceLabel(prefs.prefs.appearance, copy: copy))
                    .accessibilityIdentifier(CalA11yID.settingsAppearance)
                // °C / °F for the Today headline (canvas board 12).
                MenuRow(icon: "sun", title: copy("Temperature"),
                        options: TemperatureUnit.allCases.map { ($0, SettingsHomeModel.temperatureLabel($0, copy: copy)) },
                        selection: $prefs.prefs.temperatureUnit,
                        valueLabel: SettingsHomeModel.temperatureLabel(prefs.prefs.temperatureUnit, copy: copy))
                    .accessibilityIdentifier("settings.temperature")
                NavRow(icon: "pin", title: copy("Weather"), value: SettingsRoute.weather) {
                    RowValue(SettingsHomeModel.weatherValue(prefs.prefs, copy: copy))
                }
            }

            // One switch for alerts and the 7:30 morning summary; the summary has no switch of its own
            // (owner: thread a013b976, then "알림권한은 토글 둬야지").
            SettingsGroup(copy("Every day")) {
                SwitchRow(icon: "bell", title: copy("Notifications"),
                          subtitle: model.notificationsSubtitle(prefs.prefs, clock: clock),
                          isOn: Binding(get: { model.notificationsOn(prefs.prefs) }, set: { setNotifications($0) }))
                    .accessibilityIdentifier("settings.notifications")
                SwitchRow(icon: "pulse", title: copy("Haptics"),
                          isOn: Binding(get: { prefs.prefs.haptics }, set: { on in
                              prefs.prefs.haptics = on
                              CalHaptics.tap(enabled: on)
                          }))
            }

            SettingsGroup(copy("About")) {
                SyncRow()
                LinkRow(icon: "chat", title: copy("Help & feedback"), url: SettingsLinks.support)
                LinkRow(icon: "shield", title: copy("Privacy policy"), url: SettingsLinks.privacy)
                NavRow(icon: "book", title: copy("Licenses"), value: SettingsRoute.licences) { EmptyView() }
                if model.showsDiagnostics, let exportDiagnostics {
                    Button {
                        model.exportDiagnostics(exportDiagnostics)
                    } label: {
                        RowContent(icon: "pulse", title: copy("Export diagnostics")) {
                            if model.isExporting { ProgressView() } else { RowChevron() }
                        }
                    }
                    .buttonStyle(RowPressStyle())
                    .accessibilityIdentifier(CalA11yID.settingsDiagnostics)
                    .accessibilityHint(copy("Crash, hang and launch reports and Cal's log, as a file you can share. Nothing is sent automatically."))
                }
            }

            SettingsGroup {
                NavRow(icon: "trash", title: copy("Delete account"), value: SettingsRoute.deleteAccount,
                       isDestructive: true) { EmptyView() }
            }
            .padding(.top, 20)

            Text(copy("Version %@", SettingsHomeModel.version))
                .calFont(.meta)
                .foregroundStyle(CalColor.text3)
                .frame(maxWidth: .infinity)
                .padding(.top, 22)
                .onLongPressGesture(minimumDuration: 1.2) {
                    withAnimation(.smooth(duration: 0.25)) { model.revealDiagnostics() }
                }
                .accessibilityIdentifier(CalA11yID.settingsVersion)
        }
        .sheet(item: $model.exportedFile) { file in ShareSheet(items: [file.url]).ignoresSafeArea() }
        .task(id: prefs.prefs.notifications) { await checkNotifications() }
        // Back from iOS Settings: pick up a changed permission.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await checkNotifications() } }
        }
    }

    private func checkNotifications() async {
        await model.checkNotifications(services)
    }

    private func setNotifications(_ on: Bool) {
        model.setNotifications(on, prefsStore: prefsStore, services: services)
        CalHaptics.tap(enabled: prefsStore.prefs.haptics)
    }

    // MARK: Copy

    private var headline: [SentenceToken] {
        let line = SettingsHomeModel.headline(firstName: prefsStore.prefs.firstName, copy: clock.copy)
        return [.words(line.title), .lineBreak, .words(line.detail, .muted)]
    }
}

/// "iCloud sync · Up to date", with an explanation for every state that isn't plain sailing.
struct SyncRow: View {
    @Environment(\.settingsServices) private var services
    @Environment(\.clock) private var clock

    var body: some View {
        let copy = clock.copy
        let status = services.syncStatus()
        let problem = SyncCopy.isProblem(status)
        RowContent(icon: "cloud", title: copy("iCloud sync"), subtitle: SyncCopy.explanation(status, copy)) {
            Text(SyncCopy.label(status, copy))
                .calFont(.meta)
                .foregroundStyle(problem ? CalColor.late : CalColor.text2)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A short warning with one way out (a permission that's off, …).
struct NoticeCard: View {
    var text: String
    var actionTitle: String?
    var action: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            Text(text)
                .calFont(.meta)
                .foregroundStyle(CalColor.text2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            if let actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .calFont(.metaStrong)
                        .foregroundStyle(CalColor.sun)
                        .fixedSize()
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isLink)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .cardBackground()
    }
}

/// A row that opens a web page.
struct LinkRow: View {
    var icon: String
    var title: String
    var url: URL
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button { openURL(url) } label: {
            RowContent(icon: icon, title: title) { RowChevron() }
        }
        .buttonStyle(RowPressStyle())
        .accessibilityAddTraits(.isLink)
    }
}

// MARK: - Account card

/// Initial, editable greeting name, and the Sign in with Apple state.
struct AccountCard: View {
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.clock) private var clock
    @Environment(AccountStore.self) private var account: AccountStore?
    @Environment(\.settingsStaticRender) private var staticRender
    @State private var draft: String?
    /// The Apple glyph next to "Signed in with Apple" grows with the meta text.
    @ScaledMetric(relativeTo: .footnote) private var appleGlyph: CGFloat = 14
    @State private var confirmSignOut = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var nameFocused: Bool

    var body: some View {
        let copy = clock.copy
        let name = prefsStore.prefs.name
        VStack(alignment: .leading, spacing: 12) {
            card(copy, name: name)
            if account?.appleIDWasDisconnected == true {
                NoticeCard(text: copy("Sign in with Apple was turned off for Cal in Settings. Your plans are still here."),
                           actionTitle: copy("OK")) { account?.dismissDisconnectedNotice() }
            }
        }
        .confirmationDialog(copy("Sign out of Apple?"), isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button(copy("Sign out"), role: .destructive) {
                account?.signOut()
                CalHaptics.tap(enabled: prefsStore.prefs.haptics)
            }
            Button(copy("Cancel"), role: .cancel) {}
        } message: {
            Text(copy("Your plans stay on this iPhone and in iCloud. You can sign in again any time."))
        }
    }

    private func card(_ copy: Copy, name: String) -> some View {
        let large = typeSize.isAccessibilitySize
        let signedIn = account?.isSignedIn == true
        return VStack(alignment: .leading, spacing: 12) {
            // At accessibility sizes the avatar sits above the words so nothing wraps letter by letter.
            let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 14))
            layout {
                Avatar(name: draft ?? name)
                VStack(alignment: .leading, spacing: 0) {
                    InlineField(placeholder: copy("Your name"),
                                text: Binding(get: { draft ?? name }, set: { draft = String($0.prefix(SettingsHomeModel.nameLimit)) }),
                                focus: $nameFocused, onCommit: commitName)
                        .accessibilityLabel(copy("Name in greetings"))
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if signedIn {
                            CalIcon("apple", size: appleGlyph).accessibilityHidden(true)
                            Text(copy("Signed in with Apple"))
                        } else {
                            Text(copy("Used in your greetings"))
                        }
                    }
                    .calFont(.meta)
                    .foregroundStyle(CalColor.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if signedIn {
                    Button { confirmSignOut = true } label: {
                        Text(copy("Sign out"))
                            .calFont(.metaStrong)
                            .foregroundStyle(CalColor.text2)
                            .fixedSize()
                            .frame(minWidth: 44, minHeight: 44, alignment: large ? .leading : .center)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(copy("Forgets the Apple link on this iPhone. Your plans stay."))
                }
            }
            if let account, !account.isSignedIn {
                AppleSignInButton(account: account)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .cardBackground()
        .contentShape(Rectangle())
        .onTapGesture { nameFocused = true }
    }

    private func commitName() {
        guard let draft else { return }
        SettingsHomeModel.commitName(draft, prefsStore: prefsStore)
        self.draft = nil
    }
}

/// 48 pt circle with the name's first letter, or the people icon.
struct Avatar: View {
    var name: String
    var size: CGFloat = 48

    var body: some View {
        let initial = name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() }
        ZStack {
            Circle().fill(CalColor.bg2)
            if let initial {
                Text(initial)
                    .font(CalFont.font(.display, size: size * 20 / 48, weight: .semibold))
                    .foregroundStyle(CalColor.text)
            } else {
                CalIcon("people", size: size * 22 / 48).foregroundStyle(CalColor.text2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Apple's button (white on dark, black on light; capsule), saving the link and filling an empty name.
struct AppleSignInButton: View {
    var account: AccountStore
    var height: CGFloat = 48
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.clock) private var clock
    @Environment(\.settingsStaticRender) private var staticRender
    @Environment(\.colorScheme) private var scheme
    var onSignedIn: (() -> Void)?

    var body: some View {
        Group {
            if staticRender {
                HStack(spacing: 6) {
                    Image(systemName: "apple.logo")
                    Text(clock.copy("Sign in with Apple"))
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(scheme == .dark ? .black : .white)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(Capsule().fill(scheme == .dark ? .white : .black))
            } else {
                SignInWithAppleButton(.signIn) { request in
                    request.requestedScopes = [.fullName]
                } onCompletion: { result in
                    SettingsHomeModel.adoptSignInName(account.completeSignIn(result), prefsStore: prefsStore)
                    if account.isSignedIn {
                        CalHaptics.success(enabled: prefsStore.prefs.haptics)
                        onSignedIn?()
                    }
                }
                // Apple's rule: the white button on dark backgrounds, the black one on light.
                .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
                // The UIKit button keeps the style it was made with; rebuild it when the appearance flips.
                .id(scheme)
                .frame(height: height)
                .clipShape(Capsule())
            }
        }
    }
}

#Preview("Settings") {
    SettingsView(onClose: {})
        .environment(\.calendarStore, InMemoryStore.preview())
        .environment(\.clock, .preview)
        .environment(\.prefsStore, PrefsStore(.preview))
        .environment(\.settingsServices, .preview())
        .environment(AccountStore.preview())
        .preferredColorScheme(.dark)
}

#Preview("Settings · light") {
    SettingsView(onClose: {})
        .environment(\.calendarStore, InMemoryStore.preview())
        .environment(\.clock, .preview)
        .environment(\.prefsStore, PrefsStore(.preview))
        .environment(\.settingsServices, .preview())
        .environment(AccountStore.preview(signedIn: false))
        .preferredColorScheme(.light)
}

// MARK: - Swipe back without a navigation bar

/// Hiding the navigation bar turns off UIKit's swipe-from-the-edge back gesture. This finds the
/// navigation controller hosting Settings and turns it back on for pushed pages (only there).
struct SwipeBackEnabler: UIViewRepresentable {
    func makeUIView(context: Context) -> ProbeView { ProbeView(delegate: context.coordinator) }
    func updateUIView(_ view: ProbeView, context: Context) { view.attach() }
    func makeCoordinator() -> PopDelegate { PopDelegate() }

    final class PopDelegate: NSObject, UIGestureRecognizerDelegate {
        weak var navigation: UINavigationController?
        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            (navigation?.viewControllers.count ?? 0) > 1
        }
    }

    final class ProbeView: UIView {
        let popDelegate: PopDelegate
        init(delegate: PopDelegate) {
            popDelegate = delegate
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attach()
        }

        func attach() {
            var responder: UIResponder? = self
            while let next = responder?.next {
                if let controller = next as? UIViewController, let navigation = controller.navigationController {
                    popDelegate.navigation = navigation
                    navigation.interactivePopGestureRecognizer?.isEnabled = true
                    navigation.interactivePopGestureRecognizer?.delegate = popDelegate
                    return
                }
                responder = next
            }
        }
    }
}


/// The system share sheet (Save to Files, Mail, AirDrop…).
struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
