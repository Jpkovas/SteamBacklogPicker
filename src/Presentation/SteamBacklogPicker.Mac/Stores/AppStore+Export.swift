import Foundation

/// The library as a file for other programs: every known game, whatever the filters.
extension AppStore {
    var canExport: Bool {
        !library.isEmpty && !isExporting
    }

    func exportLibrary(as format: LibraryExportFormat) async {
        guard canExport else { return }
        isExporting = true
        defer { isExporting = false }

        // The library can change while the player chooses the folder.
        let exporter = LibraryExporter(games: library, account: account, exportedAt: now(), statuses: decisions.games)
        let name = LibraryExporter.suggestedFileName(for: format, at: exporter.exportedAt)
        guard let url = await chooseExportFile(name, format) else {
            setStatus(.exportCanceled)
            return
        }
        do {
            try await Task.detached(priority: .userInitiated) {
                try exporter.data(as: format).write(to: url, options: .atomic)
            }.value
            setStatus(.exported(games: exporter.games.count, path: url.path))
        } catch {
            setStatus(.exportFailed(error.localizedDescription))
        }
    }
}
