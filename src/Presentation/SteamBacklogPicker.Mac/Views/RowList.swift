import SwiftUI

/// A list whose rows open something: with a click, or with the arrows and Return.
struct RowList<Item: Identifiable, Row: View, RowMenu: View>: View {
    @EnvironmentObject private var store: AppStore
    let items: [Item]
    let open: (Item) -> Void
    @ViewBuilder let row: (Item) -> Row
    /// What a right click on a row offers.
    @ViewBuilder let menu: (Item) -> RowMenu
    @State private var selection: Item.ID?
    @FocusState private var isFocused: Bool

    var body: some View {
        List(items, selection: $selection) { item in
            row(item)
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .contextMenu(forSelectionType: Item.ID.self) { ids in
            if let item = item(in: ids) {
                menu(item)
            }
        } primaryAction: { ids in
            if let item = item(in: ids) {
                open(item)
            }
        }
        .focused($isFocused)
        .onAppear(perform: takeFocus)
    }

    private func item(in ids: Set<Item.ID>) -> Item? {
        items.first { ids.contains($0.id) }
    }

    /// The arrows should work as soon as the page opens, unless the player came here to type.
    private func takeFocus() {
        guard !store.isSearchWanted else { return }
        DispatchQueue.main.async { isFocused = true }
    }
}
