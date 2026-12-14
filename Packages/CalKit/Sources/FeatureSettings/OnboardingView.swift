import SwiftUI
import CalCore
import CalDesign

/// Three calm welcome screens: name, Sign in with Apple (skippable), a note that permissions are
/// asked in context. Finishing (or skipping through) calls `account.finishOnboarding()`.
public struct OnboardingView: View {
    typealias Step = OnboardingStep

    /// Step, typed name and direction (CalEngine).
    @State private var model: OnboardingModel
    @FocusState private var nameFocused: Bool
    @Environment(\.prefsStore) private var prefsStore
    @Environment(\.clock) private var clock
    @Environment(\.settingsStaticRender) private var staticRender
    @Environment(AccountStore.self) private var account: AccountStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.settingsServices) private var services

    public init() { _model = State(initialValue: OnboardingModel()) }
    init(step: Step, name: String = "") {
        _model = State(initialValue: OnboardingModel(step: step, name: name))
    }

    private var step: Step { model.step }

    public var body: some View {
        let copy = clock.copy
        Group {
            if staticRender {
                VStack(alignment: .leading, spacing: 0) {
                    content(copy)
                    Spacer(minLength: 24)
                    buttons(copy).padding(.bottom, 12)
                }
            } else {
                // Scrolls only when the words don't fit (large accessibility text); buttons stay put.
                ScrollView {
                    content(copy).frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.never)
                .safeAreaInset(edge: .bottom, spacing: 24) {
                    buttons(copy).padding(.bottom, 12)
                }
            }
        }
        .padding(.horizontal, CalMetrics.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { ScreenBackground(glow: true).ignoresSafeArea() }
        .onAppear {
            model.appear(prefs: prefsStore.prefs)
        }
        .task {
            guard step == .name, !staticRender else { return }
            // After the cross-fade in: a keyboard raised while the screen is still fading in (Delete
            // account brings it back mid-session) never lifted the Continue / Skip buttons above it.
            try? await Task.sleep(for: .milliseconds(400))
            nameFocused = true
        }
    }

    private func content(_ copy: Copy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            StepDots(count: Step.allCases.count, current: step.rawValue)
                .padding(.top, 20)
                .padding(.bottom, 44)
                .accessibilityLabel(copy("Step %1$lld of %2$lld", step.rawValue + 1, 3))

            Group {
                switch step {
                case .name: nameStep(copy)
                case .apple: appleStep(copy)
                case .permissions: permissionsStep(copy)
                }
            }
            .id(step)
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .move(edge: model.forward ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: model.forward ? .leading : .trailing).combined(with: .opacity)))
        }
    }

    // MARK: Steps

    private func nameStep(_ copy: Copy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SentenceHeadline([
                .words(copy("Hello.")), .lineBreak,
                .words(copy("What should we call you?"), .muted),
            ])
            InlineField(placeholder: copy("Your name"), text: Binding(
                get: { model.name }, set: { model.name = String($0.prefix(SettingsHomeModel.nameLimit)) }
            ), style: .headline, focus: $nameFocused, onCommit: { if model.canContinue { go(.apple) } })
                .textContentType(.givenName)
                .padding(.top, 28)
                .padding(.bottom, 10)
                .overlay(alignment: .bottom) { Rectangle().fill(CalColor.bg4).frame(height: 1) }
            Note(copy("Only for greetings, like “%@”", clock.format.greeting(.morning, name: model.trimmedName.isEmpty ? "Noor" : firstName)))
                .padding(.top, 12)
        }
    }

    private func appleStep(_ copy: Copy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SentenceHeadline([
                .words(firstName.isEmpty ? copy("Nice to meet you.")
                                         : copy("Nice to meet you, %@.", firstName)),
                .lineBreak,
                .words(copy("Sign in, if you like."), .muted),
            ])
            Text(Self.appleStepBody(copy, iCloud: Self.usesICloud(services.syncStatus())))
                .calFont(.body)
                .foregroundStyle(CalColor.text2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 24)
        }
    }

    private func permissionsStep(_ copy: Copy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SentenceHeadline([
                .words(copy("One more thing.")), .lineBreak,
                .words(copy("We’ll ask only when it helps."), .muted),
            ])
            VStack(alignment: .leading, spacing: 18) {
                AskRow(icon: "cal", text: copy("Calendar access, when you choose to show your other calendars."))
                AskRow(icon: "bell", text: copy("Notifications, when you add your first alert or turn on the morning summary."))
            }
            .padding(.top, 28)
            Note(copy("Nothing is asked up front. You can change both in Settings any time."))
                .padding(.top, 20)
        }
    }

    /// Whether plans go to iCloud on this iPhone (an iCloud account with iCloud on for Cal).
    static func usesICloud(_ status: SyncStatus) -> Bool { OnboardingModel.usesICloud(status) }

    /// "Sign in, if you like." body. Only claims iCloud when it's on. "Apple\u{2060}로": a word
    /// joiner keeps the Korean particle on the same line as the word (no "Apple / 로" break).
    static func appleStepBody(_ copy: Copy, iCloud: Bool) -> String { OnboardingModel.appleStepBody(copy, iCloud: iCloud) }

    // MARK: Buttons

    @ViewBuilder
    private func buttons(_ copy: Copy) -> some View {
        VStack(spacing: 8) {
            switch step {
            case .name:
                SunButton(title: copy("Continue"), action: { go(.apple) })
                    .accessibilityIdentifier(CalA11yID.onboardingContinue)
                    .frame(maxWidth: .infinity)
                    .opacity(model.canContinue ? 1 : 0.45)
                    .disabled(!model.canContinue)
                QuietButton(title: copy("Skip")) { model.skipName(); go(.apple) }
                    .accessibilityIdentifier(CalA11yID.onboardingSkip)
            case .apple:
                if let account, !account.isSignedIn {
                    AppleSignInButton(account: account, height: 52) { go(.permissions) }
                    QuietButton(title: copy("Not now")) { go(.permissions) }
                        .accessibilityIdentifier(CalA11yID.onboardingNotNow)
                } else {
                    SunButton(title: copy("Continue"), action: { go(.permissions) })
                        .accessibilityIdentifier(CalA11yID.onboardingContinue)
                }
            case .permissions:
                SunButton(title: copy("Start planning"), action: finish)
                    .accessibilityIdentifier(CalA11yID.onboardingStart)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var firstName: String { model.firstName }

    private func go(_ next: Step) {
        if step == .name { nameFocused = false }
        model.leave(to: next, prefsStore: prefsStore)
        CalHaptics.tap(enabled: prefsStore.prefs.haptics)
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .timingCurve(0.22, 0.78, 0.19, 1, duration: 0.36)) { model.apply(next) }
    }

    private func finish() {
        CalHaptics.success(enabled: prefsStore.prefs.haptics)
        withAnimation(.smooth(duration: 0.35)) { account?.finishOnboarding() }
    }
}

private struct StepDots: View {
    var count: Int
    var current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == current ? CalColor.sun : CalColor.bg4)
                    .frame(width: i == current ? 18 : 6, height: 6)
            }
        }
        .animation(.smooth(duration: 0.3), value: current)
        .accessibilityElement()
    }
}

private struct AskRow: View {
    var icon: String
    var text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            RowIcon(name: icon)
            Text(text)
                .calFont(.body)
                .foregroundStyle(CalColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 5)
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Shows the welcome screens over the app until `account.hasOnboarded`. Put it on the root view,
    /// inside the environment that provides `\.prefsStore` and `\.clock`.
    /// - Parameter ready: false while the data layer is still opening at launch; onboarding waits
    ///   for it (its permission steps go through the live services).
    public func onboarding(_ account: AccountStore, ready: Bool = true) -> some View {
        overlay {
            if ready, !account.hasOnboarded {
                OnboardingView()
                    .environment(account)
                    // EXPERIMENT .modifier(FarewellToast(account: account))
                    // Its own host: the app's toast host sits under this full-screen overlay.
                    // Keeps the keyboard's safe area: the Continue / Skip buttons ride above it.
                    .toastHost(bottom: OnboardingToast.bottom, keepsContentSafeArea: true)
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.35), value: account.hasOnboarded)
    }
}

enum OnboardingToast {
    /// Above the welcome screen's bottom buttons.
    static let bottom: CGFloat = 132
}

/// Shows `AccountStore.farewellMessage` (Delete account) once the welcome screen is up.
private struct FarewellToast: ViewModifier {
    let account: AccountStore
    @Environment(\.showToast) private var showToast

    func body(content: Content) -> some View {
        content.task {
            guard let message = account.farewellMessage else { return }
            account.farewellMessage = nil
            try? await Task.sleep(for: .milliseconds(450))   // after the cross-fade
            showToast(Toast(message))
        }
    }
}

#Preview("Onboarding") {
    CalColor.bg
        .onboarding(.preview(signedIn: false, onboarded: false))
        .environment(\.clock, .preview)
        .environment(\.prefsStore, PrefsStore())
        .preferredColorScheme(.dark)
}
