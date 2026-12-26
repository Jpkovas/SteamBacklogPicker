import SwiftUI

/// Games worth a look today, besides the selected one.
struct SuggestionCards: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let suggestions = store.suggestions

        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.text("Workspace_Suggestions"))
                    .font(.system(size: 17, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3),
                    alignment: .leading,
                    spacing: 12
                ) {
                    ForEach(suggestions) { game in
                        SuggestionCard(game: game)
                    }
                }
            }
            .padding(.top, 6)
            // Room for the border of a card under the pointer.
            .padding([.horizontal, .bottom], 1)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("Suggestions")
        }
    }
}

private struct SuggestionCard: View {
    @EnvironmentObject private var store: AppStore
    let game: GameEntry

    var body: some View {
        let highlight = store.highlight(of: game)
        let description = store.formatter.description(game)

        Button {
            store.openGame(game)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                GameArtwork(pictures: store.pictures(of: game)) {
                    ArtworkPlaceholder(symbolSize: 24)
                }
                .aspectRatio(ArtworkMetrics.headerRatio, contentMode: .fit)
                .clipped()

                VStack(alignment: .leading, spacing: 3) {
                    Text(game.title)
                        .font(.system(size: 13, weight: .semibold))
                    Text(highlight)
                        .foregroundStyle(.secondary)
                    // Keeps cards with and without it at the same height.
                    Text(description.isEmpty ? " " : description)
                        .foregroundStyle(.secondary)
                }
                .font(.system(size: 11))
                .lineLimit(1)
                .padding(10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(CardButtonStyle())
        .help("\(game.title)\n\(highlight)")
        .accessibilityLabel(game.title)
        .accessibilityValue(highlight)
        .accessibilityIdentifier("Suggestion_\(game.id)")
    }
}
