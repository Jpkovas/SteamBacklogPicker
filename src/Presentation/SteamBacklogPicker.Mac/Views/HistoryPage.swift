import SwiftUI

/// What the app drew so far, and whether it was worth it.
struct HistoryPage: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        let rows = store.historyRows

        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(store.text("Workspace_history_Subtitle"))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if !rows.isEmpty {
                    Button(store.text("Workspace_ClearHistory")) {
                        store.clearHistory()
                    }
                    .accessibilityIdentifier("History_Clear")
                }
            }
            .frame(minHeight: 24)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            if rows.isEmpty {
                Text(store.text("Workspace_NoHistory"))
                    .font(.system(size: 17))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("History_Empty")
            } else {
                RowList(items: rows, open: store.openGame(from:)) { row in
                    HistoryRowView(row: row)
                } menu: { _ in
                    EmptyView()
                }
                .accessibilityIdentifier("History_List")
                .accessibilityLabel(store.text("Workspace_history"))
            }
        }
        .cardSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("HistoryPage")
    }
}

private struct HistoryRowView: View {
    @EnvironmentObject private var store: AppStore
    let row: HistoryRow

    var body: some View {
        let outcome = row.wasPlayed.map { store.text($0 ? "History_Played" : "History_Waiting") }

        Button {
            store.openGame(from: row)
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.title)
                        .font(.system(size: 14, weight: .semibold))
                    if let outcome {
                        HStack(spacing: 4) {
                            if row.wasPlayed == true {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                            Text(outcome)
                                .foregroundStyle(.secondary)
                        }
                        .font(.system(size: 12))
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                Text(row.time)
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 7)
        .accessibilityLabel(row.title)
        .accessibilityValue([outcome, row.time].compactMap { $0 }.joined(separator: ", "))
        .accessibilityIdentifier("History_Row_\(row.id)")
    }
}
