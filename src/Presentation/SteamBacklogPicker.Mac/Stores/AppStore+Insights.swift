import Foundation

extension AppStore {
    /// Walks the whole library, so views should only build it while someone is looking at it.
    func makeReport() -> BacklogReport {
        BacklogReport(
            BacklogAnalyzer.analyze(library),
            followThrough: BacklogAnalyzer.followThrough(of: history, in: library),
            formatter: formatter
        )
    }

    /// The games behind a bar of the report, by title.
    func games(of group: GameGroup) -> [GameEntry] {
        BacklogAnalyzer.games(of: group, in: library)
    }

    /// Shows a game that the player picked by hand.
    func openGame(_ game: GameEntry) {
        selectedGame = game
        showEligibleCount()
        page = .discover
    }
}
