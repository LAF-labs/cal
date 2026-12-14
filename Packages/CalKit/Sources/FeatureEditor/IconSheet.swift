import SwiftUI
import CalCore
import CalDesign

/// The icon picker, as its own large Liquid Glass sheet over the item sheet:
/// ✕ · "Choose an icon" on top, a search field, then Auto and every icon in groups
/// (five 56 pt circles a row). Tapping an icon (or Auto) applies it and goes straight back;
/// ✕ or a swipe down goes back without changing anything. Either way the item sheet underneath
/// comes back as it was: title, date, open panel.
struct IconSheet: View {
    @Bindable var model: EditorModel
    /// What the sheet shows as picked: nil = Auto. Starts as the draft's icon.
    @State private var choice: String?
    @State private var query = ""
    @State private var closing = false
    @FocusState private var searchFocused: Bool
    @Environment(\.editorStaticRender) private var staticRender
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: EditorModel) {
        self.model = model
        _choice = State(initialValue: model.draft.iconIsAuto ? nil : model.draft.iconName)
    }

    init(model: EditorModel, query: String) {
        self.init(model: model)
        _query = State(initialValue: query)
    }

    static let columns = 5
    static let circle: CGFloat = 56

    private var results: [String]? { IconCatalog.search(query) }

    var body: some View {
        VStack(spacing: 0) {
            topRow
                .padding(.horizontal, CalMetrics.gutter)
                .padding(.top, 16)
            searchField
                .padding(.horizontal, CalMetrics.gutter)
                .padding(.top, 14)
                .padding(.bottom, 4)
            if staticRender {
                content
                Spacer(minLength: 0)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        content
                    }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.immediately)
                    .onAppear {
                        // The picked icon's group (a direct row of the lazy stack, so it can be found
                        // before it has been built).
                        if let choice, let group = IconCatalog.groups.first(where: { $0.icons.contains(choice) }) {
                            proxy.scrollTo(group.id, anchor: .center)
                        }
                    }
                }
            }
        }
        .foregroundStyle(CalColor.text)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { close() }
    }

    private var topRow: some View {
        ZStack {
            Text(L.chooseIcon)
                .editorFont(.bodyStrong, maxScale: 1.4)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 56)
                .accessibilityAddTraits(.isHeader)
            HStack {
                CircleButton("x", label: L.cancel) { close() }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, -4)
    }

    // MARK: Search

    @ViewBuilder private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(CalColor.text3)
                .accessibilityHidden(true)
            if staticRender {
                Text(query.isEmpty ? L.searchIcons : query)
                    .editorFont(.option, maxScale: 1.6)
                    .foregroundStyle(query.isEmpty ? CalColor.text3 : CalColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(text: $query, prompt: Text(L.searchIcons).foregroundStyle(CalColor.text3)) {
                    Text(L.searchIcons)
                }
                .editorFont(.option, maxScale: 1.6)
                .foregroundStyle(CalColor.text)
                .tint(CalColor.sun)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit {
                    // Return with exactly one match picks it.
                    if let only = results, only.count == 1 { pick(only[0]) }
                }
            }
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    CalIcon("x", size: 14, stroke: 2)
                        .foregroundStyle(CalColor.text2)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -12)
                .accessibilityLabel(L.clearSearch)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 16)
        .frame(minHeight: 44)
        .background(Capsule().fill(CalColor.bg2))
        .contentShape(Capsule())
        .onTapGesture { searchFocused = true }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        // Lazy in the app (groups below the fold are built when scrolled to); ImageRenderer
        // snapshots need every row built up front.
        Group {
            if staticRender {
                VStack(alignment: .leading, spacing: 0) { rows }
            } else {
                LazyVStack(alignment: .leading, spacing: 0) { rows }
            }
        }
        .padding(.horizontal, CalMetrics.gutter)
        .padding(.bottom, 48)
    }

    @ViewBuilder private var rows: some View {
        if let results {
            if results.isEmpty {
                Text(L.noIconsFound)
                    .editorFont(.body)
                    .foregroundStyle(CalColor.text2)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .multilineTextAlignment(.center)
                    .padding(.top, 40)
            } else {
                grid(results).padding(.top, 20)
            }
        } else {
            autoTile.padding(.top, 16)
            ForEach(IconCatalog.groups) { group in
                VStack(alignment: .leading, spacing: 0) {
                    Text(group.localizedTitle)
                        .editorFont(.metaStrong, maxScale: 1.4)
                        .foregroundStyle(CalColor.text3)
                        .padding(.leading, 4)
                        .padding(.top, 28)
                        .padding(.bottom, 12)
                        .accessibilityAddTraits(.isHeader)
                    grid(group.icons)
                }
                .id(group.id)
            }
        }
    }

    // MARK: Auto

    private var autoTile: some View {
        let on = choice == nil
        let color = model.category.color
        let guess = IconGuesser.guess(title: model.draft.title, category: model.draft.categoryID)
        return Button { pick(nil) } label: {
            HStack(spacing: 14) {
                CalIcon(guess, size: 22, stroke: 1.8)
                    .foregroundStyle(on ? CalColor.onCategory : color)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(on ? color : EditorFill.tint(color)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L.auto)
                        .editorFont(.bodyStrong, maxScale: 1.5)
                        .foregroundStyle(CalColor.text)
                    Text(L.autoIconNote)
                        .editorFont(.meta, maxScale: 1.5)
                        .foregroundStyle(CalColor.text2)
                }
                .lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.leading, 10)
            .padding(.trailing, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(Capsule().fill(on ? CalColor.bg4 : CalColor.bg2))
            .overlay { Capsule().strokeBorder(color, lineWidth: 1.5).opacity(on ? 1 : 0) }
            .contentShape(Capsule())
        }
        .buttonStyle(CalPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.autoIcon(IconCatalog.name(guess)))
        .accessibilityHint(L.autoIconNote)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: Grid

    private func grid(_ icons: [String]) -> some View {
        let color = model.category.color
        let tint = EditorFill.tint(color)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: Self.columns), spacing: 12) {
            ForEach(icons, id: \.self) { name in
                let on = name == choice
                Button { pick(name) } label: {
                    CalIcon(name, size: 24, stroke: 1.8)
                        .foregroundStyle(on ? CalColor.onCategory : color)
                        .frame(width: Self.circle, height: Self.circle)
                        .background(Circle().fill(on ? color : tint))
                        .overlay { Circle().strokeBorder(CalColor.text, lineWidth: 2).padding(-4).opacity(on ? 1 : 0) }
                        .frame(maxWidth: .infinity, minHeight: Self.circle + 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(CalPressStyle(scale: 0.9))
                .accessibilityLabel(IconCatalog.name(name))
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
    }

    // MARK: Actions

    /// Marks the pick, applies it to the draft and goes back to the item sheet a beat later
    /// (so the ring is seen landing).
    private func pick(_ name: String?) {
        guard !closing else { return }
        closing = true
        CalHaptics.tap(enabled: model.prefs.haptics)
        searchFocused = false
        if reduceMotion { choice = name } else {
            withAnimation(.easeOut(duration: 0.16)) { choice = name }
        }
        if let name { model.draft.setIcon(name) } else { model.draft.setAutoIcon() }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 80 : 220))
            close()
        }
    }

    private func close() {
        model.isIconSheetOpen = false
    }
}

/// Presentation of the icon sheet: full height, the item sheet's corner radius, no grabber.
struct IconSheetPresentation: ViewModifier {
    @Bindable var model: EditorModel

    func body(content: Content) -> some View {
        content.sheet(isPresented: $model.isIconSheetOpen) {
            IconSheet(model: model)
                .presentationDetents([.large])
                .presentationCornerRadius(CalRadius.sheet)
                .presentationDragIndicator(.hidden)
                .presentationContentInteraction(.scrolls)
        }
    }
}
