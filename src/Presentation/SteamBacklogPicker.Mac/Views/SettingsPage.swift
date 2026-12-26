import SwiftUI

/// The account, where the games come from and how the app behaves.
struct SettingsPage: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 18) {
                    ConnectionCard()
                    ExportCard()
                    LanguageCard()
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 18) {
                    NetworkCard()
                    DrawCard()
                    LibraryCard()
                    ShortcutsCard()
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            // Room for the borders of the cards.
            .padding(1)
        }
        .toggleStyle(.checkbox)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("SettingsPage")
    }
}

/// Only Steam knows what belongs to the family, and it answers after the player approves a code on the phone.
private struct ConnectionCard: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        TitledCard(title: "Workspace_FamilyTitle", help: store.text("Workspace_FamilyHelp")) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    if store.isConnected {
                        Button(store.text("Workspace_Disconnect")) {
                            Task { await store.disconnectSteam() }
                        }
                        .accessibilityIdentifier("Settings_Disconnect")
                    } else {
                        Button(store.text("Workspace_Connect")) {
                            store.connectSteam()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!store.canConnect)
                        .accessibilityIdentifier("Settings_Connect")
                    }
                    if store.sync.isBusy {
                        Button(store.text("Workspace_Cancel")) {
                            store.cancelSynchronization()
                        }
                        .accessibilityIdentifier("Settings_Cancel")
                    }
                }
                .controlSize(.large)

                if let challenge = store.sync.challenge {
                    LoginCode(address: challenge, help: store.text("Workspace_QrHelp"))
                    Text(store.text("Workspace_QrHelp"))
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(store.syncSummary)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("Settings_SyncSummary")
                    if let problem = store.syncProblemSummary {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .accessibilityHidden(true)
                            Text(problem)
                                .accessibilityIdentifier("Settings_SyncProblem")
                        }
                    }
                }
            }
            .font(.system(size: 13))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
        }
    }
}

private struct ExportCard: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        TitledCard(title: "Workspace_ExportTitle", help: store.text("Workspace_ExportHelp")) {
            HStack(spacing: 10) {
                Button(store.text("Workspace_ExportCsv")) {
                    Task { await store.exportLibrary(as: .csv) }
                }
                .accessibilityIdentifier("Settings_ExportCsv")
                Button(store.text("Workspace_ExportJson")) {
                    Task { await store.exportLibrary(as: .json) }
                }
                .accessibilityIdentifier("Settings_ExportJson")
            }
            .controlSize(.large)
            .disabled(!store.canExport)
            .padding(.top, 12)
            if store.isSynchronizing {
                Text(store.text("Workspace_ExportWaits"))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("Settings_ExportWaits")
            }
        }
    }
}

private struct LanguageCard: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        TitledCard(title: "Workspace_Language", help: "") {
            Picker(store.text("Workspace_Language"), selection: $store.language) {
                Text(store.text("Language_Portuguese")).tag(AppLanguage.portuguese)
                Text(store.text("Language_English")).tag(AppLanguage.english)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .padding(.top, 4)
            .accessibilityIdentifier("Settings_Language")
        }
    }
}

private struct NetworkCard: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        TitledCard(title: "Workspace_Privacy", help: "") {
            Toggle(store.text("Workspace_Network"), isOn: $store.settings.isNetworkEnabled)
                .padding(.top, 4)
                .accessibilityIdentifier("Settings_Network")
            Text(store.text("Workspace_NetworkHelp"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct DrawCard: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        TitledCard(title: "Settings_DrawTitle", help: "") {
            Toggle(
                store.text("Workspace_AvoidRepeats"),
                isOn: Binding(get: { store.decisions.avoidRepeats }, set: store.setAvoidRepeats)
            )
            .padding(.top, 4)
            .accessibilityIdentifier("Settings_AvoidRepeats")
            Toggle(store.text("Settings_Reveal"), isOn: $store.settings.showsSuspense)
                .accessibilityIdentifier("Settings_Reveal")
        }
    }
}

/// How much of the library the app knows.
private struct LibraryCard: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        TitledCard(title: "Workspace_Diagnostics", help: store.accountSummary) {
            HStack(alignment: .top, spacing: 24) {
                figure(store.library.count, "Workspace_Total")
                figure(store.library.filter { $0.installState == .installed }.count, "Workspace_Installed")
                figure(store.missingNameCount, "Workspace_MissingNames")
            }
            .padding(.top, 10)
        }
    }

    private func figure(_ value: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(store.formatter.number(value))
                .font(.system(size: 24, weight: .semibold))
            Text(store.text(label))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(label)
    }
}

private struct ShortcutsCard: View {
    private struct Shortcut: Identifiable {
        let keys: String
        /// The key of the text that tells what it does.
        let action: String

        var id: String { action }
    }

    @EnvironmentObject private var store: AppStore

    private var shortcuts: [Shortcut] {
        [
            Shortcut(keys: "⌘D", action: "Shortcut_Draw"),
            Shortcut(keys: "⌘F", action: "Shortcut_Search"),
            Shortcut(keys: store.text("Shortcut_KeysPages"), action: "Shortcut_Pages"),
            Shortcut(keys: "⌘R", action: "Shortcut_Sync"),
            Shortcut(keys: "⌘E", action: "Workspace_ExportCsv"),
            Shortcut(keys: "⇧⌘E", action: "Workspace_ExportJson"),
            Shortcut(keys: "↩", action: "Shortcut_OpenRow"),
            Shortcut(keys: store.text("Shortcut_KeysClassify"), action: "Shortcut_ClassifyRow"),
            Shortcut(keys: "← →", action: "Shortcut_DuelPick"),
            Shortcut(keys: "⌫", action: "Shortcut_DuelUndo"),
            Shortcut(keys: "Esc", action: "Shortcut_Dismiss")
        ]
    }

    var body: some View {
        TitledCard(title: "Settings_ShortcutsTitle", help: "") {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 7) {
                ForEach(shortcuts) { shortcut in
                    GridRow {
                        Text(shortcut.keys)
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        Text(store.text(shortcut.action))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 8)
        }
    }
}
