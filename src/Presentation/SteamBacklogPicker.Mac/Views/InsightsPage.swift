import SwiftUI

/// What the library says about its owner. It covers every game, whatever the filters.
struct InsightsPage: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        if store.isRefreshing {
            // The library is empty while it loads, and an empty report would be a lie.
            ProgressView(store.text("Status_LoadingLibrary"))
        } else {
            let report = store.makeReport()
            if report.hasActivityData {
                InsightsReport(report: report)
            } else {
                NoActivityCard()
            }
        }
    }
}

private struct InsightsReport: View {
    private static let spacing: CGFloat = 16

    @EnvironmentObject private var store: AppStore
    let report: BacklogReport

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Self.spacing) {
                Text(store.text("Workspace_insights_Subtitle"))
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)

                row {
                    hero
                    VStack(spacing: Self.spacing) {
                        HStack(spacing: Self.spacing) { tiles(report.tiles.prefix(2)) }
                        HStack(spacing: Self.spacing) { tiles(report.tiles.dropFirst(2)) }
                    }
                }

                row {
                    card(title: "Insights_PlaytimeTitle", help: store.text("Insights_PlaytimeHelp")) {
                        bars(report.playtimeBars)
                    }
                    if !report.genreBars.isEmpty {
                        card(title: "Insights_GenresTitle", help: store.text("Insights_GenresHelp")) {
                            bars(report.genreBars)
                        }
                    }
                }

                row {
                    card(title: "Insights_MostPlayedTitle", help: report.mostPlayedHelp) { games(report.mostPlayed) }
                    card(title: "Insights_GemsTitle", help: report.forgottenGemsHelp) { games(report.forgottenGems) }
                    card(title: "Insights_IdleTitle", help: report.idleHelp) { games(report.idleGames) }
                }

                row {
                    card(title: "Insights_ProjectionTitle", help: report.projection) { EmptyView() }
                    card(title: "Insights_FollowTitle", help: report.followThrough) { EmptyView() }
                }

                if let untracked = report.untracked {
                    Text(untracked)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            // Leaves the scroll bar its own lane.
            .padding(.trailing, 14)
        }
        .accessibilityIdentifier("Insights_Report")
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(report.headline)
                .font(.system(size: 64, weight: .semibold))
                .accessibilityIdentifier("Insights_Headline")
            Text(store.text("Insights_HeroCaption"))
                .font(.system(size: 17, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(report.quip)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .combine)
    }

    /// Cards side by side, all as tall as the tallest one.
    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: Self.spacing, content: content)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func tiles(_ tiles: ArraySlice<ReportTile>) -> some View {
        ForEach(tiles) { tile in
            VStack(alignment: .leading, spacing: 4) {
                Text(tile.label)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Text(tile.value)
                    .font(.system(size: 26, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .cardSurface()
            .accessibilityElement(children: .combine)
        }
    }

    private func card<Content: View>(title: String, help: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(store.text(title))
                .font(.system(size: 17, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(help)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(title)
    }

    private func bars(_ bars: [ReportBar]) -> some View {
        VStack(spacing: 0) {
            ForEach(bars) { bar in
                ReportBarRow(bar: bar)
            }
        }
        // The rows bring their own padding, and the texts should line up with the title.
        .padding(.horizontal, -RowButtonStyle.horizontalPadding)
        .padding(.top, 6)
    }

    private func games(_ games: [ReportGame]) -> some View {
        VStack(spacing: 0) {
            ForEach(games) { entry in
                Button {
                    store.openGame(entry.game)
                } label: {
                    GameRow(title: entry.game.title, value: entry.value)
                }
                .buttonStyle(RowButtonStyle())
            }
        }
        .padding(.horizontal, -RowButtonStyle.horizontalPadding)
        .padding(.top, 6)
    }
}

/// A bar that lists the games it counts.
private struct ReportBarRow: View {
    private static let labelWidth: CGFloat = 122
    private static let valueWidth: CGFloat = 48
    /// A count above zero is never invisible.
    private static let smallestBar: CGFloat = 2

    @EnvironmentObject private var store: AppStore
    @State private var isShowingGames = false
    let bar: ReportBar

    var body: some View {
        Button {
            isShowingGames = true
        } label: {
            HStack(spacing: 10) {
                Text(bar.label)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: Self.labelWidth, alignment: .leading)

                GeometryReader { geometry in
                    HStack(spacing: 8) {
                        UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4)
                            .fill(.blue)
                            .frame(width: length(in: geometry.size.width), height: 16)
                        Text(bar.value)
                            .font(.system(size: 12))
                            .monospacedDigit()
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: 20)
                .overlay(alignment: .leading) {
                    // The baseline crosses the padding of the row to meet the ones around it.
                    Rectangle()
                        .fill(.separator)
                        .frame(width: 1)
                        .padding(.vertical, -RowButtonStyle.verticalPadding)
                }
            }
            .font(.system(size: 13))
        }
        .buttonStyle(RowButtonStyle())
        .disabled(bar.fraction == 0)
        .help(bar.detail)
        .accessibilityLabel(bar.detail)
        .popover(isPresented: $isShowingGames, arrowEdge: .trailing) {
            GameList(title: bar.detail, games: store.games(of: bar.group), formatter: store.formatter) { game in
                isShowingGames = false
                store.openGame(game)
            }
        }
    }

    private func length(in available: CGFloat) -> CGFloat {
        bar.fraction <= 0 ? 0 : max(Self.smallestBar, (available - Self.valueWidth) * bar.fraction)
    }
}

private struct GameList: View {
    let title: String
    let games: [GameEntry]
    let formatter: GameTextFormatter
    let open: (GameEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
            Divider()
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(games) { game in
                        Button {
                            open(game)
                        } label: {
                            GameRow(title: game.title, value: playtime(of: game))
                        }
                        .buttonStyle(RowButtonStyle())
                    }
                }
                .padding(6)
            }
            .frame(maxHeight: 320)
        }
        .frame(width: 340)
    }

    private func playtime(of game: GameEntry) -> String {
        guard let minutes = game.playtimeMinutes, minutes > 0 else { return "" }
        return formatter.playtime(minutes: minutes)
    }
}

private struct GameRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .lineLimit(1)
                .help(title)
            Spacer(minLength: 0)
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .fixedSize()
        }
        .font(.system(size: 13))
    }
}

private struct NoActivityCard: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(store.text("Insights_NoDataTitle"))
                .font(.system(size: 26, weight: .semibold))
            Text(store.text("Insights_NoDataHelp"))
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Task { await store.refreshLibrary() }
            } label: {
                Label(store.text("Filters_RefreshButton"), systemImage: "arrow.clockwise")
            }
            .controlSize(.large)
            .disabled(!store.canRefresh)
            .padding(.top, 8)
            .accessibilityIdentifier("Insights_Refresh")
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("Insights_NoData")
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
