import SwiftUI

/// Stands in for the games while there are none to show, and offers the way out.
struct EmptyLibrary: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        if store.isRefreshing {
            // The library is empty while it loads.
            ProgressView(store.text("Status_LoadingLibrary"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.library.isEmpty {
            message("Workspace_NoLibrary", action: "Workspace_Sync") {
                Task { await store.refreshLibrary() }
            }
        } else {
            message("Workspace_NoMatches", action: "Workspace_ClearFilters") {
                store.clearFilters()
            }
        }
    }

    private func message(_ key: String, action: String, perform: @escaping () -> Void) -> some View {
        VStack(spacing: 10) {
            Text(store.text(key))
                .font(.system(size: 26, weight: .semibold))
            Text(store.text(key + "Help"))
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(store.text(action), action: perform)
                .controlSize(.large)
                .padding(.top, 10)
                .accessibilityIdentifier("Empty_Action")
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("Empty")
    }
}
