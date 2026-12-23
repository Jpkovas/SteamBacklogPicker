import SwiftUI

/// A list whose rows open something: with a click, or with the arrows and Return.
struct RowList<Item: Identifiable, Row: View, RowMenu: View>: View {
    @EnvironmentObject private var store: AppStore
    let items: [Item]
    let open: (Item) -> Void
    /// Hears which row the arrows or a click reached.
    var highlight: (Item.ID?) -> Void = { _ in }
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
        .background {
            // The system opens a row with a double click. Return is up to the app.
            Button("", action: openSelection)
                .keyboardShortcut(.defaultAction)
                .disabled(selectedItem == nil)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .onChange(of: selection, perform: highlight)
        .onChange(of: items.map(\.id)) { [items] ids in keepPlace(from: items, to: ids) }
        .onAppear {
            highlight(nil)
            takeFocus()
        }
    }

    private var selectedItem: Item? {
        items.first { $0.id == selection }
    }

    private func item(in ids: Set<Item.ID>) -> Item? {
        items.first { ids.contains($0.id) }
    }

    /// Return also reaches the search field, where it opens nothing.
    private func openSelection() {
        guard let selectedItem, !(NSApplication.shared.keyWindow?.firstResponder is NSText) else { return }
        open(selectedItem)
    }

    /// A row leaves the list when its new status is not on show. The next one takes its place, so the arrows go on from there.
    private func keepPlace(from earlier: [Item], to ids: [Item.ID]) {
        guard
            let selection, !ids.isEmpty, ids.count == earlier.count - 1, !ids.contains(selection),
            let place = earlier.firstIndex(where: { $0.id == selection })
        else { return }
        self.selection = ids[min(place, ids.count - 1)]
    }

    /// The arrows should work as soon as the page opens, unless the player came here to type.
    private func takeFocus() {
        guard !store.isSearchWanted else { return }
        DispatchQueue.main.async { isFocused = true }
    }
}
