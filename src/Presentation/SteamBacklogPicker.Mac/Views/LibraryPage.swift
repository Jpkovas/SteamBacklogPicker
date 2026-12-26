import SwiftUI

/// Every eligible game, to browse and to classify.
struct LibraryPage: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let games = store.visibleGames

        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(store.formatter.format("Workspace_CountSummary", games.count, store.library.count))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("Library_Count")
                Spacer(minLength: 0)
                Picker(store.text("Library_SortLabel"), selection: $store.settings.librarySort) {
                    ForEach(LibrarySort.allCases) { sort in
                        Text(store.text("Sort_" + sort.rawValue)).tag(sort)
                    }
                }
                .fixedSize()
                .accessibilityIdentifier("Library_Sort")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            if games.isEmpty {
                EmptyLibrary()
            } else {
                RowList(items: games, open: store.openGame, highlight: { store.highlightedGameId = $0 }) { game in
                    LibraryRow(game: game)
                } menu: { game in
                    StatusOptions(game: game)
                }
                .accessibilityIdentifier("Library_List")
                .accessibilityLabel(store.text("Workspace_library"))
            }
        }
        .cardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("LibraryPage")
    }
}

private struct LibraryRow: View {
    private static let artworkSize = CGSize(width: 118, height: 55)

    @EnvironmentObject private var store: AppStore
    let game: GameEntry

    var body: some View {
        let formatter = store.formatter
        let activity = formatter.activity(game, now: store.now())
        let subtitle = activity.isEmpty ? store.presence(of: game) : activity
        let description = formatter.description(game)

        HStack(spacing: 12) {
            Button {
                store.openGame(game)
            } label: {
                HStack(spacing: 14) {
                    GameArtwork(pictures: store.pictures(of: game)) {
                        ArtworkPlaceholder(symbolSize: 18)
                    }
                    .frame(width: Self.artworkSize.width, height: Self.artworkSize.height)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(game.title)
                            .font(.system(size: 14, weight: .semibold))
                        Text(subtitle)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        if !description.isEmpty {
                            Text(description)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(game.title)
            .accessibilityValue(subtitle)
            .accessibilityIdentifier("Library_Row_\(game.id)")

            StatusMenu(game: game)
                .menuInRow()
                .accessibilityIdentifier("Library_Status_\(game.id)")
                .frame(width: 124, alignment: .trailing)
        }
        .padding(.vertical, 4)
    }
}
