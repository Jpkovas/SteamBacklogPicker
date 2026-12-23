import Foundation

/// What the player can choose before a draw, and what the app can say about the result.
extension AppStore {
    /// How many eligible games fit each mode.
    var drawModeCounts: [DrawMode: Int] {
        let now = now()
        let eligible = eligibleGames()
        return Dictionary(uniqueKeysWithValues: DrawMode.allCases.map { mode in
            (mode, eligible.reduce(0) { $0 + (DrawPlanner.matches(mode, $1, now: now) ? 1 : 0) })
        })
    }

    /// Why the selected game makes sense right now. An empty list is an honest answer.
    var selectionReasons: [String] {
        guard let selectedGame else { return [] }
        let now = now()
        return DrawPlanner.explain(selectedGame, now: now).map { formatter.reason($0, now: now) }
    }

    var selectionFacts: [GameFact] {
        selectedGame.map { formatter.facts($0, now: now()) } ?? []
    }

    /// How the selected game was drawn. Nil for games the player opened directly.
    var drawSummary: String? {
        guard let lastDraw, lastDraw.gameId == selectedGame?.id else { return nil }
        let candidates = gameCount(lastDraw.candidates)
        if let odds = lastDraw.odds {
            return formatter.format("Draw_SummaryOdds", candidates, formatter.odds(odds))
        }
        return formatter.format("Draw_Summary", candidates)
    }

    func drawModeName(_ mode: DrawMode) -> String {
        text("Draw_Mode_" + mode.rawValue)
    }

    func drawModeHelp(_ mode: DrawMode) -> String {
        text("Draw_Mode_" + mode.rawValue + "_Help")
    }

    /// What the selected mode does, or why it has no games while other modes do.
    func describeSelectedMode(_ counts: [DrawMode: Int]) -> String {
        let mode = preferences.drawMode
        guard counts[mode] == 0, (counts[.surprise] ?? 0) > 0 else { return drawModeHelp(mode) }
        // Without the store data of any game, the filters are not to blame.
        let isStoreDataMissing = (mode == .acclaimed || mode == .quickSession) && library.allSatisfy { $0.metadata == GameMetadata() }
        return text(isStoreDataMissing ? "Draw_ModeNeedsStoreData" : "Draw_ModeEmpty")
    }
}
