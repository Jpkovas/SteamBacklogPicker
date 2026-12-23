import SwiftUI

/// A button that tells what the player decided about a game, and changes it.
struct StatusMenu: View {
    @EnvironmentObject private var store: AppStore
    let game: GameEntry

    var body: some View {
        let status = store.status(of: game)

        Menu {
            StatusOptions(game: game)
        } label: {
            // A row without a status invites to pick one instead of repeating "unsorted" down the whole list.
            Text(status == .none ? store.text("Library_Classify") : store.statusName(status))
                .lineLimit(1)
        }
        .accessibilityLabel(store.formatter.format("Library_StatusAutomation", game.title))
        .accessibilityValue(store.statusName(status))
    }
}

/// The choices of a status menu, with a mark on the current one.
struct StatusOptions: View {
    @EnvironmentObject private var store: AppStore
    let game: GameEntry

    var body: some View {
        let current = store.status(of: game)

        ForEach(BacklogStatus.menuOrder, id: \.self) { status in
            if status == .none {
                Divider()
            }
            Button {
                store.classify(game, as: status)
            } label: {
                if status == current {
                    Label(store.statusName(status), systemImage: "checkmark")
                } else {
                    Text(store.statusName(status))
                }
            }
        }
    }
}
