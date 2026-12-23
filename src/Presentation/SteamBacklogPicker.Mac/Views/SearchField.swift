import SwiftUI

/// Finds games by name, studio, genre, tag or number.
struct SearchField: View {
    @EnvironmentObject private var store: AppStore
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(store.text("Workspace_Search"), text: $store.query.search)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .help(store.text("Workspace_Search"))
                .accessibilityIdentifier("Search")
                .accessibilityLabel(store.text("Workspace_Search"))

            if !store.query.search.isEmpty {
                Button {
                    store.query.search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(store.text("Search_Clear"))
                .accessibilityIdentifier("Search_Clear")
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 7)
        .frame(height: 30)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(isFocused ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: isFocused ? 2 : 1)
        }
        .onAppear(perform: answerRequest)
        .onChange(of: store.isSearchWanted) { _ in answerRequest() }
    }

    /// The request can come before this field is on screen, so it waits in the store.
    private func answerRequest() {
        guard store.isSearchWanted else { return }
        // The window only gives the focus to a view that it already contains.
        DispatchQueue.main.async {
            isFocused = true
            store.isSearchWanted = false
        }
    }
}
