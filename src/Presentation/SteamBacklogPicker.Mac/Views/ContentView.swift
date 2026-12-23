import SwiftUI

private enum LayoutMetrics {
    static let bodyHorizontalPadding: CGFloat = 24
    static let bodyVerticalPadding: CGFloat = 20
    static let contentMaxWidth: CGFloat = 1120
    static let sidebarWidth: CGFloat = 320
}

struct ContentView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(spacing: 0) {
            HeaderView()

            HStack(spacing: 24) {
                if showsFilters {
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
        .onChange(of: store.statusMessage) { ScreenReader.announce($0) }
    }

    /// The report ignores the filters, and a duel that started already has its games.
    private var showsFilters: Bool {
        switch store.page {
        case .discover:
            return true
        case .duel:
            return store.duel == nil
        case .insights:
            return false
        }
    }

    @ViewBuilder
    private var page: some View {
        switch store.page {
        case .discover:
            GameDetailView()
        case .duel:
            DuelPage()
        case .insights:
            InsightsPage()
        }
    }
}

private struct HeaderView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        // Two sides of the same width keep the page selector in the middle of the window.
        HStack(spacing: 14) {
            title
                .frame(maxWidth: .infinity, alignment: .leading)

            Picker(store.text("Menu_View"), selection: $store.page) {
                ForEach(AppPage.allCases) { page in
                    Text(store.text("Workspace_" + page.rawValue)).tag(page)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 240)
            .accessibilityIdentifier("PageSelector")

            Picker("", selection: $store.language) {
                Text("BR").tag(AppLanguage.portuguese)
                Text("US").tag(AppLanguage.english)
            }
            .pickerStyle(.segmented)
            .frame(width: 112)
            .help("\(store.text("Language_Portuguese")) / \(store.text("Language_English"))")
            .accessibilityIdentifier("LanguageSelector")
            .accessibilityLabel("\(store.text("Language_Portuguese")) / \(store.text("Language_English"))")
            .frame(maxWidth: .infinity, alignment: .trailing)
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

    private var title: some View {
        HStack(spacing: 14) {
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
    }
}

private struct FilterSidebarView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    DrawModePicker()

                    Text(store.text("Filters_Title"))
                        .font(.system(size: 20, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 14)
                        .padding(.bottom, 4)

                    Toggle(store.text("Filters_RequireInstalled"), isOn: $store.preferences.filters.requireInstalled)
                        .accessibilityIdentifier("Filters_RequireInstalled")
                    Toggle(store.text("Filters_ExcludeDeckUnsupported"), isOn: $store.preferences.filters.excludeDeckUnsupported)
                        .accessibilityIdentifier("Filters_ExcludeDeckUnsupported")
                    Toggle(store.text("Filters_RequireMacCompatible"), isOn: $store.preferences.filters.requireMacCompatible)
                        .accessibilityIdentifier("Filters_RequireMacCompatible")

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

                    SectionLabel(store.text("Filters_CollectionLabel"))
                        .padding(.top, 12)
                    CollectionMenu()
                }
                .toggleStyle(.checkbox)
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

            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(.green)
                    .frame(width: 8, height: 8)
                    .padding(.top, 5)
                Text(store.statusMessage)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(.separator.opacity(0.6))
            }
            .padding(.top, 14)
            .accessibilityIdentifier("StatusMessage")
            .accessibilityLabel(store.text("Status_Title"))
            .accessibilityValue(store.statusMessage)
        }
        .padding(20)
        .cardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("FiltersPanel")
        .accessibilityLabel(store.text("Filters_PanelAutomationName"))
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

private struct CollectionMenu: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let selection = store.selectedCollectionBinding()
        let currentSelection = selection.wrappedValue

        Menu {
            ForEach(store.collectionOptions, id: \.self) { option in
                Button {
                    selection.wrappedValue = option
                } label: {
                    if option == currentSelection {
                        Label(option, systemImage: "checkmark")
                    } else {
                        Text(option)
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
        .help(store.text("Filters_SelectCollection_HelpText"))
        .accessibilityIdentifier("Filters_SelectCollection")
        .accessibilityLabel(store.text("Filters_SelectCollection"))
        .accessibilityValue(currentSelection)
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
                HStack(alignment: .top) {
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
                        if let summary = store.drawSummary {
                            Text(summary)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("GameDetails_DrawSummary")
                        }
                    }

                    Spacer()

                    if store.selectedGame?.storefront == .steam {
                        Label(store.text("Storefront_Steam"), systemImage: "cloud")
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
                    }
                }

                Group {
                    if store.selectedGame == nil {
                        artwork
                            .frame(maxHeight: .infinity)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 18) {
                                artwork
                                    .frame(height: artworkHeight(for: geometry.size.height))
                                SelectionDetails()
                                TagCloud(tags: store.selectedGameTags)
                            }
                        }
                    }
                }
                .padding(.top, 18)

                HStack(spacing: 16) {
                    Text(installationState)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("GameDetails_InstallationStatus")
                        .accessibilityLabel(store.text("GameDetails_InstallationAutomation"))
                        .accessibilityValue(installationState)

                    Spacer()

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
                            Button {
                                store.openSelectedGame()
                            } label: {
                                Label(store.text("GameDetails_PlayButton"), systemImage: "play.fill")
                                    .frame(width: 106)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .accessibilityIdentifier("GameDetails_PlayButton")
                            .accessibilityLabel(store.text("GameDetails_PlayButton_Automation"))
                        } else {
                            Button {
                                store.openSelectedGame()
                            } label: {
                                Label(store.text("GameDetails_PlayButton"), systemImage: "play.fill")
                                    .frame(width: 106)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                            .disabled(true)
                            .accessibilityIdentifier("GameDetails_PlayButton")
                            .accessibilityLabel(store.text("GameDetails_PlayButton_Automation"))
                        }
                    }
                }
                .padding(.top, 18)
            }
        }
        .padding(20)
        .cardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("GameDetailsPanel")
        .accessibilityLabel(store.text("GameDetails_PanelAutomationName"))
    }

    private var artwork: some View {
        GameArtworkView(
            game: store.selectedGame,
            isDrawing: store.isDrawing,
            noSelectionTitle: store.text("GameDetails_NoSelectionTitle"),
            noCoverTitle: store.text("GameDetails_NoCoverTitle"),
            noCoverSubtitle: store.text("GameDetails_NoCoverSubtitle"),
            drawPrompt: store.text("GameDetails_DrawPrompt"),
            drawingText: store.text("Status_Drawing")
        )
    }

    /// Leaves room for the reasons and the facts, which matter as much as the picture.
    private func artworkHeight(for availableHeight: CGFloat) -> CGFloat {
        min(310, max(180, availableHeight * 0.42))
    }
}

private struct GameArtworkView: View {
    let game: GameEntry?
    let isDrawing: Bool
    let noSelectionTitle: String
    let noCoverTitle: String
    let noCoverSubtitle: String
    let drawPrompt: String
    let drawingText: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor).opacity(0.55))

            GameArtwork(urls: game?.artworkURLs ?? []) {
                placeholder
                    // The veil is not dark enough to hide a text behind another one.
                    .opacity(isDrawing ? 0 : 1)
            }
            .id(game?.id ?? "empty")

            if isDrawing {
                Rectangle()
                    .fill(.black.opacity(0.76))
                VStack(spacing: 16) {
                    ProgressView()
                        .controlSize(.large)
                    Text(drawingText)
                        .foregroundStyle(.secondary)
                        .font(.system(size: 15, weight: .medium))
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
