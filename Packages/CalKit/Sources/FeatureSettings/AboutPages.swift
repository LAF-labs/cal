import SwiftUI
import CalCore
import CalDesign

// MARK: - Licences

struct LicencesPage: View {
    @Environment(\.clock) private var clock
    @State private var showFull = false

    var body: some View {
        let copy = clock.copy
        SettingsPage(headline: [
            .words(copy("Licenses.")), .lineBreak,
            .words(copy("With thanks.") , .muted),
        ]) {
            SettingsGroup(copy("Fonts")) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: "Pretendard · Pretendard JP")
                        .calFont(.bodyStrong)
                        .foregroundStyle(CalColor.text)
                    Text(verbatim: "© 2021 Kil Hyung-jin, with Reserved Font Names Pretendard and Pretendard JP. SIL Open Font License 1.1.")
                        .calFont(.meta)
                        .foregroundStyle(CalColor.text2)
                    Button {
                        withAnimation(.smooth(duration: 0.25)) { showFull.toggle() }
                    } label: {
                        Text(showFull ? copy("Hide license") : copy("Show license"))
                            .calFont(.metaStrong)
                            .foregroundStyle(CalColor.sun)
                            .frame(minHeight: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if showFull {
                        Text(Self.oflText)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(CalColor.text3)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }
        }
    }

    /// OFL.txt (Pretendard), headed by Pretendard JP's copyright notice: the two licences differ
    /// only in that notice (OFL-PretendardJP.txt, from the Pretendard JP release).
    static let oflText: String = {
        func read(_ name: String) -> String? {
            Bundle.module.url(forResource: name, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        }
        guard let text = read("OFL") else { return "SIL Open Font License 1.1" }
        guard let jp = read("OFL-PretendardJP"), let notice = jp.components(separatedBy: "\n\n").first else { return text }
        return notice + "\n\n" + text
    }()
}

// MARK: - Delete account

/// Plain copy of what goes, then hold-to-confirm. App Store 5.1.1(v).
struct DeleteAccountPage: View {
    var onDeleted: () -> Void
    @Environment(\.clock) private var clock
    @Environment(\.settingsServices) private var services
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.showToast) private var showToast
    @Environment(AccountStore.self) private var account: AccountStore?
    @State private var confirmVoiceOver = false
    /// The delete flow (CalEngine).
    @State private var model = DeleteAccountModel()

    var body: some View {
        let copy = clock.copy
        SettingsPage(headline: [
            .words(copy("Delete account.")), .lineBreak,
            .words(copy("This can’t be undone."), .muted),
        ]) {
            SettingsGroup(copy("What’s deleted")) {
                Bullet(copy("Every event and task you made in Cal, on this iPhone and in iCloud on all your devices."))
                Bullet(copy("Your categories and settings, including your name."))
                Bullet(copy("Alerts and the morning summary."))
                if account?.isSignedIn == true {
                    Bullet(copy("The Sign in with Apple link on this iPhone."))
                }
                if let note = DeleteAccountModel.iCloudNote(services.syncStatus(), copy: copy) { Bullet(note) }
            }
            SettingsGroup(copy("What stays")) {
                Bullet(copy("Events in your other calendars (iCloud, Google, work). Cal only shows them; they stay where they are."))
                if account?.isSignedIn == true {
                    Bullet(copy("To remove Cal from your Apple Account too, open Settings › your name › Sign-In & Security › Sign in with Apple."))
                }
            }

            HoldToConfirmButton(title: copy("Hold to delete everything"),
                                doneTitle: copy("Deleting…"),
                                haptics: prefsStore.prefs.haptics, isWorking: model.isDeleting, action: delete)
                .padding(.top, 28)
                .accessibilityAction { confirmVoiceOver = true }
                .accessibilityIdentifier(CalA11yID.deleteAccountHold)
                .accessibilityHint(copy("Double-tap to confirm."))

            Note(copy("Keep holding for two seconds. Let go to cancel."))
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.top, 10)
        }
        .alert(copy("Delete everything?"), isPresented: $confirmVoiceOver) {
            Button(copy("Delete"), role: .destructive, action: delete)
            Button(copy("Cancel"), role: .cancel) {}
        } message: {
            Text(copy("Your events, tasks, categories and settings in Cal are removed from all your devices."))
        }
    }

    private func delete() {
        model.delete(services: services, prefsStore: prefsStore, account: account, clock: clock,
                     showToast: showToast, onDeleted: onDeleted)
    }
}

private struct Bullet: View {
    var text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Circle().fill(CalColor.text3).frame(width: 5, height: 5).offset(y: -3)
            Text(text)
                .calFont(.body)
                .foregroundStyle(CalColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }
}

/// A danger capsule that fills while held; fires once full. Letting go early drains it.
struct HoldToConfirmButton: View {
    var title: String
    var doneTitle: String
    var duration: Double = 2
    var haptics: Bool
    /// The action is running (async): keeps the button full and inert.
    var isWorking = false
    var action: () -> Void
    /// 0…1; snapshots set it.
    @State var progress: CGFloat = 0
    @State private var done = false
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 56

    var body: some View {
        GeometryReader { proxy in
            let full = proxy.size.width
            let fill = progress > 0 ? max(proxy.size.height, full * progress) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(CalColor.danger.opacity(0.14))
                label(CalColor.dangerText).frame(width: full)
                // The filled part, with ink text lined up under the red text so it reads as one label.
                ZStack(alignment: .leading) {
                    Capsule().fill(CalColor.danger)
                    label(CalColor.onDanger).frame(width: full)
                }
                .frame(width: fill, alignment: .leading)
                .clipShape(Capsule())
            }
        }
        .frame(height: max(56, height))
        .contentShape(Capsule())
        .allowsHitTesting(!isWorking)
        .onChange(of: isWorking) { _, working in
            // A failed run hands the button back.
            if !working { done = false; withAnimation(.smooth(duration: 0.3)) { progress = 0 } }
        }
        .onLongPressGesture(minimumDuration: duration, maximumDistance: 40) {
            done = true
            CalHaptics.success(enabled: haptics)
            action()
        } onPressingChanged: { pressing in
            guard !done else { return }
            if pressing {
                CalHaptics.tap(enabled: haptics)
                withAnimation(.linear(duration: duration)) { progress = 1 }
            } else {
                withAnimation(.smooth(duration: 0.3)) { progress = 0 }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(done ? doneTitle : title)
        .accessibilityAddTraits(.isButton)
    }

    private func label(_ color: Color) -> some View {
        Text(done ? doneTitle : title)
            .calFont(.bodyStrong)
            .foregroundStyle(color)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 20)
    }
}

#Preview("Delete account") {
    NavigationStack { DeleteAccountPage(onDeleted: {}).settingsChrome() }
        .environment(\.clock, .preview)
        .environment(AccountStore.preview())
        .preferredColorScheme(.dark)
}
