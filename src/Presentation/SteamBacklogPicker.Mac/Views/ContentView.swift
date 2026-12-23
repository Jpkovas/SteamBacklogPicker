import SwiftUI

private enum LayoutMetrics {
    static let bodyHorizontalPadding: CGFloat = 24
    static let bodyVerticalPadding: CGFloat = 20
    static let contentMaxWidth: CGFloat = 1120
    static let sidebarWidth: CGFloat = 320
    static let statusBarHeight: CGFloat = 32
}

struct ContentView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            HeaderView()

            HStack(spacing: 24) {
                if store.showsFilters {
                    FilterSidebarView()
                        .frame(width: LayoutMetrics.sidebarWidth)
                }

                page
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .frame(maxWidth: LayoutMetrics.contentMaxWidth, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, LayoutMetrics.bodyHorizontalPadding)
            .padding(.vertical, LayoutMetrics.bodyVerticalPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            StatusBar()
        }
        .background(
            LinearGradient(
                colors: [
                    Color(nsColor: .windowBackgroundColor),
                    Color(nsColor: .controlBackgroundColor)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background {
            // Escape has to work wherever the focus is.
            Button("", action: store.dismiss)
                .keyboardShortcut(.cancelAction)
                .disabled(!store.canDismiss)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .onChange(of: store.statusMessage) { ScreenReader.announce($0) }
    }

    @ViewBuilder
    private var page: some View {
        switch store.page {
        case .discover:
            DiscoverPage()
        case .duel:
            DuelPage()
        case .library:
            LibraryPage()
        case .insights:
            InsightsPage()
        case .history:
            HistoryPage()
        case .settings:
            SettingsPage()
        }
    }
}

private struct HeaderView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        // Six pages leave no room for the name in a small window.
        ViewThatFits(in: .horizontal) {
            row(showsName: true)
            row(showsName: false)
        }
        .frame(maxWidth: LayoutMetrics.contentMaxWidth)
        .padding(.horizontal, LayoutMetrics.bodyHorizontalPadding)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(.separator)
                .frame(height: 1)
        }
    }

    private func row(showsName: Bool) -> some View {
        HStack(spacing: 14) {
            icon
            if showsName {
                name
            }
            Spacer(minLength: 0)
            PageSelector()
            Spacer(minLength: 0)
            languages
        }
    }

    private var icon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [.cyan, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))

            Circle()
                .fill(.white)
                .frame(width: 6.5, height: 6.5)
                .offset(x: -10, y: -10)
            Circle()
                .fill(.white)
                .frame(width: 6.5, height: 6.5)
            Circle()
                .fill(.white)
                .frame(width: 6.5, height: 6.5)
                .offset(x: 10, y: 10)
        }
        .frame(width: 42, height: 42)
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Steam Backlog Picker")
                .font(.system(size: 22, weight: .semibold))
                .lineLimit(1)
            Text(store.text("Header_Tagline"))
                .foregroundStyle(.secondary)
                .font(.system(size: 13))
                .lineLimit(1)
        }
    }

    private var languages: some View {
        Picker("", selection: $store.language) {
            Text("BR").tag(AppLanguage.portuguese)
            Text("US").tag(AppLanguage.english)
        }
        .pickerStyle(.segmented)
        .frame(width: 112)
        .help("\(store.text("Language_Portuguese")) / \(store.text("Language_English"))")
        .accessibilityIdentifier("LanguageSelector")
        .accessibilityLabel("\(store.text("Language_Portuguese")) / \(store.text("Language_English"))")
    }
}

/// What just happened and how far the library got, on every page.
private struct StatusBar: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if store.isRefreshing || store.sync.isBusy {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Circle()
                        .fill(store.sync.problem == nil ? .green : .orange)
                        .frame(width: 8, height: 8)
                }
            }
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)

            Text(store.statusMessage)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(store.statusMessage)
                .accessibilityIdentifier("StatusMessage")
                .accessibilityLabel(store.text("Status_Title"))
                .accessibilityValue(store.statusMessage)

            if store.classificationToUndo != nil {
                Button(store.text("Workspace_Undo")) {
                    store.undoClassification()
                }
                .controlSize(.small)
                .accessibilityIdentifier("Status_Undo")
            }

            Spacer(minLength: 14)

            Text(progress)
                .foregroundStyle(store.sync.problem == nil ? Color.secondary : Color.orange)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(progress)
                .accessibilityIdentifier("SyncProgress")
        }
        .font(.system(size: 12))
        .frame(maxWidth: LayoutMetrics.contentMaxWidth)
        .padding(.horizontal, LayoutMetrics.bodyHorizontalPadding)
        .frame(height: LayoutMetrics.statusBarHeight)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(.separator)
                .frame(height: 1)
        }
    }

    private var progress: String {
        if store.sync.isBusy {
            return store.syncSummary
        }
        return store.syncProblemSummary ?? store.lastSyncSummary
    }
}

private struct FilterSidebarView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SearchField()
                .padding(.bottom, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // The library shows every eligible game, whatever the way to choose among them.
                    if store.page != .library {
                        DrawModePicker()
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        MainFilters()
                        AdvancedFilters()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 4)
                .padding(.bottom, 10)
            }

            Divider()
                .padding(.top, 14)
                .padding(.bottom, 12)

            Button {
                Task { await store.refreshLibrary() }
            } label: {
                Label(store.text("Filters_RefreshButton"), systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(!store.canRefresh)
            .accessibilityIdentifier("Filters_RefreshButton")
            .accessibilityLabel(store.text("Filters_RefreshButton_Automation"))

            // The duel has its own way to start.
            if store.page == .discover {
                Button {
                    Task { await store.drawGame() }
                } label: {
                    Label(store.text("Filters_DrawButton"), systemImage: "shuffle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!store.canDraw)
                .padding(.top, 10)
                .help(store.text("Filters_DrawButton_HelpText"))
                .accessibilityIdentifier("Filters_DrawButton")
                .accessibilityLabel(store.text("Filters_DrawButton_Automation"))
            }
        }
        .padding(20)
        .cardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("FiltersPanel")
        .accessibilityLabel(store.text("Filters_PanelAutomationName"))
    }
}

/// The filters that start hidden, behind a button that tells how many of them are in use.
private struct AdvancedFilters: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            toggleButton
            if store.showsAdvancedFilters {
                choices
                contentTypes
            }
        }
    }

    private var toggleButton: some View {
        let count = store.preferences.filters.advancedCount

        return Button {
            store.showsAdvancedFilters.toggle()
        } label: {
            HStack(spacing: 8) {
                Text(store.text("Workspace_Advanced"))
                    .font(.system(size: 13, weight: .semibold))
                if count > 0 {
                    Text(store.formatter.number(count))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 1)
                        .background(Color.accentColor, in: Capsule())
                }
                Spacer(minLength: 0)
                Image(systemName: store.showsAdvancedFilters ? "chevron.up" : "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(RowButtonStyle())
        // The row brings its own padding, and the text should line up with the filters around it.
        .padding(.horizontal, -RowButtonStyle.horizontalPadding)
        .accessibilityIdentifier("Filters_Advanced")
        .accessibilityLabel(store.text("Workspace_Advanced"))
        .accessibilityValue(count > 0 ? store.formatter.number(count) : "")
        .accessibilityAddTraits(store.showsAdvancedFilters ? .isSelected : [])
    }

    private var choices: some View {
        Group {
            Toggle(store.text("Filters_RequireMacCompatible"), isOn: $store.preferences.filters.requireMacCompatible)
                .accessibilityIdentifier("Filters_RequireMacCompatible")
            Toggle(store.text("Filters_ExcludeDeckUnsupported"), isOn: $store.preferences.filters.excludeDeckUnsupported)
                .accessibilityIdentifier("Filters_ExcludeDeckUnsupported")
            Toggle(store.text("Filters_Controller"), isOn: $store.preferences.filters.requireControllerSupport)
                .accessibilityIdentifier("Filters_Controller")
            Toggle(store.text("Filters_InterfaceLanguage"), isOn: store.requiresInterfaceLanguage)
                .accessibilityIdentifier("Filters_InterfaceLanguage")

            SectionLabel(store.text("Filters_PlaytimeLabel"))
                .padding(.top, 12)
            ChoiceMenu(label: "Filters_PlaytimeLabel", choices: playtimeChoices, selection: $store.preferences.filters.playtime)
                .accessibilityIdentifier("Filters_Playtime")

            SectionLabel(store.text("Filters_TermLabel"))
                .padding(.top, 12)
            ChoiceMenu(label: "Filters_TermLabel", choices: termChoices, selection: $store.preferences.filters.term)
                .accessibilityIdentifier("Filters_Term")

            SectionLabel(store.text("Filters_PlayersLabel"))
                .padding(.top, 12)
            ChoiceMenu(label: "Filters_PlayersLabel", choices: playerChoices, selection: $store.preferences.filters.players)
                .accessibilityIdentifier("Filters_Players")

            SectionLabel(store.text("Filters_ReviewLabel"))
                .padding(.top, 12)
            ChoiceMenu(label: "Filters_ReviewLabel", choices: reviewChoices, selection: $store.preferences.filters.minimumReviewPercentage)
                .accessibilityIdentifier("Filters_Review")

            SectionLabel(store.text("Filters_CollectionLabel"))
                .padding(.top, 12)
            CollectionMenu()
        }
        .toggleStyle(.checkbox)
    }

    private var contentTypes: some View {
        Group {
            SectionLabel(store.text("Filters_ContentTypesLabel"))
                .padding(.top, 12)
            Toggle(store.text("Filters_IncludeGames"), isOn: store.bindingForCategory(.game))
                .accessibilityIdentifier("Filters_IncludeGames")
            Toggle(store.text("Filters_IncludeSoundtracks"), isOn: store.bindingForCategory(.soundtrack))
                .accessibilityIdentifier("Filters_IncludeSoundtracks")
            Toggle(store.text("Filters_IncludeSoftware"), isOn: store.bindingForCategory(.software))
                .accessibilityIdentifier("Filters_IncludeSoftware")
            Toggle(store.text("Filters_IncludeTools"), isOn: store.bindingForCategory(.tool))
                .accessibilityIdentifier("Filters_IncludeTools")
            Toggle(store.text("Filters_IncludeVideos"), isOn: store.bindingForCategory(.video))
                .accessibilityIdentifier("Filters_IncludeVideos")
            Toggle(store.text("Filters_IncludeOther"), isOn: store.bindingForCategory(.other))
                .accessibilityIdentifier("Filters_IncludeOther")

            SectionLabel(store.text("Filters_StorefrontsLabel"))
                .padding(.top, 12)
            Toggle(store.text("Filters_IncludeSteam"), isOn: steamStorefrontBinding)
                .accessibilityIdentifier("Filters_IncludeSteam")
        }
        .toggleStyle(.checkbox)
    }

    private var playtimeChoices: [Choice<PlaytimeBand?>] {
        [Choice(value: nil, name: store.text("Filters_PlaytimeAny"))]
            + PlaytimeBand.allCases.map { Choice(value: $0, name: store.formatter.playtimeBand($0)) }
    }

    private var termChoices: [Choice<StoreTerm>] {
        store.termOptions.map { Choice(value: $0.term, name: $0.label) }
    }

    private var playerChoices: [Choice<PlayerMode>] {
        PlayerMode.allCases.map { Choice(value: $0, name: store.text("Players_" + $0.rawValue)) }
    }

    private var reviewChoices: [Choice<Int?>] {
        store.reviewOptions.map { Choice(value: $0, name: store.reviewLabel($0)) }
    }

    private var steamStorefrontBinding: Binding<Bool> {
        Binding(
            get: {
                !store.preferences.filters.filterByStorefront || store.preferences.filters.includedStorefronts.contains(.steam)
            },
            set: { value in
                store.preferences.filters.filterByStorefront = true
                if value {
                    store.preferences.filters.includedStorefronts.insert(.steam)
                } else {
                    store.preferences.filters.includedStorefronts.remove(.steam)
                }
            }
        )
    }
}

/// The filters that everybody uses.
private struct MainFilters: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(store.text("Filters_Title"))
                    .font(.system(size: 20, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if store.isFiltering {
                    Button(store.text("Workspace_ClearFilters")) {
                        store.clearFilters()
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 12))
                    .accessibilityIdentifier("Filters_Clear")
                }
            }

            Picker(store.text("Workspace_library"), selection: $store.query.owner) {
                ForEach(LibraryQuery.Owner.allCases) { owner in
                    Text(store.text("Workspace_" + owner.rawValue)).tag(owner)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("Filters_Owner")

            ChoiceMenu(label: "Workspace_Backlog", choices: statusChoices, selection: $store.query.status)
                .accessibilityIdentifier("Filters_Status")

            Toggle(store.text("Filters_RequireInstalled"), isOn: $store.preferences.filters.requireInstalled)
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("Filters_RequireInstalled")
        }
    }

    private var statusChoices: [Choice<LibraryQuery.Status>] {
        LibraryQuery.Status.options.map { Choice(value: $0, name: store.text($0.textKey)) }
    }
}

private struct CollectionMenu: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        ChoiceMenu(
            label: "Filters_SelectCollection",
            choices: store.collectionOptions.map { Choice(value: $0, name: $0) },
            selection: store.selectedCollectionBinding()
        )
        .help(store.text("Filters_SelectCollection_HelpText"))
        .accessibilityIdentifier("Filters_SelectCollection")
    }
}

private struct Choice<Value: Hashable>: Identifiable {
    let value: Value
    let name: String

    var id: Value { value }
}

/// One choice among several, with the current one on the button.
private struct ChoiceMenu<Value: Hashable>: View {
    @EnvironmentObject private var store: AppStore
    let label: String
    let choices: [Choice<Value>]
    @Binding var selection: Value

    var body: some View {
        let currentSelection = choices.first { $0.value == selection }?.name ?? ""

        Menu {
            ForEach(choices) { choice in
                Button {
                    selection = choice.value
                } label: {
                    if choice.value == selection {
                        Label(choice.name, systemImage: "checkmark")
                    } else {
                        Text(choice.name)
                    }
                }
            }
        } label: {
            HStack(spacing: 10) {
                Text(currentSelection)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 8)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .stroke(.separator.opacity(0.35))
        }
        .accessibilityLabel(store.text(label))
        .accessibilityValue(currentSelection)
    }
}

/// The next game to play, or a hint about how to find one.
private struct DiscoverPage: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        Group {
            if store.library.isEmpty || (store.eligibleGames().isEmpty && !store.isDrawing) {
                EmptyLibrary()
            } else {
                GameDetailView()
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .cardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("GameDetailsPanel")
        .accessibilityLabel(store.text("GameDetails_PanelAutomationName"))
    }
}

private struct GameDetailView: View {
    @EnvironmentObject private var store: AppStore

    private var title: String {
        store.selectedGame?.title ?? store.text("GameDetails_NoSelectionTitle")
    }

    private var installationState: String {
        store.selectedGame.map(store.installStateText) ?? store.text("GameDetails_InstallState_Unknown")
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 0) {
                heading

                Group {
                    if store.selectedGame == nil && store.isDrawing {
                        artwork
                            .frame(maxHeight: .infinity)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 18) {
                                artwork
                                    .frame(height: artworkHeight(for: geometry.size.height))
                                if store.selectedGame != nil {
                                    SelectionDetails()
                                    TagCloud(tags: store.selectedGameTags)
                                }
                                SuggestionCards()
                            }
                        }
                    }
                }
                .padding(.top, 18)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        installationStatus
                        Spacer(minLength: 0)
                        steamButtons
                        playButtons
                    }
                    VStack(alignment: .trailing, spacing: 10) {
                        HStack(spacing: 16) {
                            installationStatus
                            Spacer(minLength: 0)
                            steamButtons
                        }
                        playButtons
                    }
                }
                .padding(.top, 18)
            }
        }
    }

    private var heading: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(store.text("GameDetails_NextGameTitle"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.system(size: 34, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityIdentifier("GameDetails_SelectedTitle")
                    .accessibilityLabel(store.text("GameDetails_SelectedTitleAutomation"))
                    .accessibilityValue(title)
                if store.selectedGame != nil {
                    Text(store.selectionOrigin)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("GameDetails_Origin")
                }
                if let summary = store.drawSummary {
                    Text(summary)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("GameDetails_DrawSummary")
                }
            }

            Spacer(minLength: 0)

            if let game = store.selectedGame {
                StatusMenu(game: game)
                    .controlSize(.large)
                    .fixedSize()
                    .accessibilityIdentifier("GameDetails_Status")
            }
        }
    }

    private var installationStatus: some View {
        Text(installationState)
            .font(.system(size: 14, weight: .semibold))
            .lineLimit(2)
            .accessibilityIdentifier("GameDetails_InstallationStatus")
            .accessibilityLabel(store.text("GameDetails_InstallationAutomation"))
            .accessibilityValue(installationState)
    }

    private var steamButtons: some View {
        HStack(spacing: 10) {
            Button(store.text("GameDetails_StoreButton")) {
                store.openStorePage()
            }
            .accessibilityIdentifier("GameDetails_StoreButton")
            .accessibilityLabel(store.text("GameDetails_StoreButton_Automation"))
            Button(store.text("GameDetails_LibraryButton")) {
                store.showInSteamLibrary()
            }
            .accessibilityIdentifier("GameDetails_LibraryButton")
            .accessibilityLabel(store.text("GameDetails_LibraryButton_Automation"))
        }
        .controlSize(.large)
        .disabled(!store.canShowSelectedGameInSteam)
        .fixedSize()
    }

    private var playButtons: some View {
        HStack(spacing: 10) {
            Button {
                store.installSelectedGame()
            } label: {
                Text(store.text("GameDetails_InstallButton"))
                    .frame(width: 84)
            }
            .controlSize(.large)
            .disabled(!store.canInstallSelectedGame)
            .accessibilityIdentifier("GameDetails_InstallButton")
            .accessibilityLabel(store.text("GameDetails_InstallButton_Automation"))

            if store.canLaunchSelectedGame {
                playButton
                    .buttonStyle(.borderedProminent)
            } else {
                playButton
                    .buttonStyle(.bordered)
                    .disabled(true)
            }
        }
        .fixedSize()
    }

    private var playButton: some View {
        Button {
            store.openSelectedGame()
        } label: {
            Label(store.text("GameDetails_PlayButton"), systemImage: "play.fill")
                .frame(width: 106)
        }
        .controlSize(.large)
        .accessibilityIdentifier("GameDetails_PlayButton")
        .accessibilityLabel(store.text("GameDetails_PlayButton_Automation"))
    }

    private var artwork: some View {
        GameArtworkView(
            game: store.selectedGame,
            pictures: store.selectedGame.map(store.pictures) ?? [],
            isDrawing: store.isDrawing,
            noSelectionTitle: store.text("GameDetails_NoSelectionTitle"),
            noCoverTitle: store.text("GameDetails_NoCoverTitle"),
            noCoverSubtitle: store.text("GameDetails_NoCoverSubtitle"),
            drawPrompt: store.text("GameDetails_DrawPrompt"),
            drawingText: store.text("Status_Drawing"),
            suspenseTitle: store.suspenseTitle
        )
    }

    /// Leaves room for the reasons and the facts, which matter as much as the picture.
    private func artworkHeight(for availableHeight: CGFloat) -> CGFloat {
        min(310, max(180, availableHeight * 0.42))
    }
}

private struct GameArtworkView: View {
    let game: GameEntry?
    let pictures: [URL]
    let isDrawing: Bool
    let noSelectionTitle: String
    let noCoverTitle: String
    let noCoverSubtitle: String
    let drawPrompt: String
    let drawingText: String
    let suspenseTitle: String?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor).opacity(0.55))

            GameArtwork(urls: pictures) {
                placeholder
                    // The veil is not dark enough to hide a text behind another one.
                    .opacity(isDrawing ? 0 : 1)
            }
            .id(game?.id ?? "empty")

            if isDrawing {
                Rectangle()
                    .fill(.black.opacity(0.76))
                VStack(spacing: 16) {
                    if let suspenseTitle {
                        Text(drawingText)
                            .foregroundStyle(.secondary)
                            .font(.system(size: 13, weight: .medium))
                        Text(suspenseTitle)
                            .font(.system(size: 32, weight: .semibold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                            .padding(.horizontal, 24)
                    } else {
                        ProgressView()
                            .controlSize(.large)
                        Text(drawingText)
                            .foregroundStyle(.secondary)
                            .font(.system(size: 15, weight: .medium))
                    }
                }
                // The veil is dark in both appearances.
                .environment(\.colorScheme, .dark)
                .accessibilityIdentifier("GameDetails_DrawingOverlay")
                .accessibilityLabel(drawingText)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.separator.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
    }

    private var placeholder: some View {
        VStack(spacing: 10) {
            Text(game == nil ? noSelectionTitle : noCoverTitle)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(game == nil ? drawPrompt : noCoverSubtitle)
                .font(.system(size: 14))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
        }
        .padding(24)
    }
}

private struct TagCloud: View {
    let tags: [String]

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(visibleTags, id: \.self) { tag in
                Text(tag)
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
            }

            if hiddenCount > 0 {
                Text("+\(hiddenCount)")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
            }
        }
        .frame(maxHeight: 68, alignment: .topLeading)
        .clipped()
    }

    private var visibleTags: [String] {
        Array(tags.prefix(4))
    }

    private var hiddenCount: Int {
        max(0, tags.count - visibleTags.count)
    }
}
