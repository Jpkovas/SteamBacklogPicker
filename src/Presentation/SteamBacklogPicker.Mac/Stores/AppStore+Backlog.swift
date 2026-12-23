import Foundation

/// A game that was drawn, and what became of it.
struct HistoryRow: Identifiable, Equatable {
    /// The same game can come up again, so its number does not tell rows apart.
    let id: Int
    let appId: UInt32
    let title: String
    let time: String
    /// Nil when the game is gone or Steam keeps no record of it.
    let wasPlayed: Bool?
}

/// What the player decided about the games, and what the app drew for them.
extension AppStore {
    func status(of game: GameEntry) -> BacklogStatus {
        game.steamAppId.flatMap { decisions.games[$0] } ?? .none
    }

    func statusName(_ status: BacklogStatus) -> String {
        text("Backlog_" + status.name)
    }

    func classify(_ game: GameEntry, as status: BacklogStatus) {
        guard let appId = game.steamAppId, status != self.status(of: game) else { return }
        let previous = self.status(of: game)
        guard change({ try backlog.setStatus(status, of: appId, in: account) }) else { return }
        classificationToUndo = Classification(appId: appId, previous: previous)
        updateEligibilitySummary()
        setStatus(.classified)
    }

    /// The game that the menu bar classifies: the selected row of the library, or the game on the first page.
    var gameToClassify: GameEntry? {
        switch page {
        case .discover:
            return selectedGame
        case .library:
            return visibleGames.first { $0.id == highlightedGameId }
        case .duel, .insights, .history, .settings:
            return nil
        }
    }

    func undoClassification() {
        guard let undo = classificationToUndo, change({ try backlog.setStatus(undo.previous, of: undo.appId, in: account) }) else { return }
        classificationToUndo = nil
        updateEligibilitySummary()
    }

    /// Whether there is a step to take back: a choice of the duel on screen, or else the latest classification.
    var canUndo: Bool {
        (page == .duel && canUndoDuel) || classificationToUndo != nil
    }

    func undo() {
        if page == .duel, canUndoDuel {
            undoDuel()
        } else {
            undoClassification()
        }
    }

    func setAvoidRepeats(_ value: Bool) {
        change { try backlog.setAvoidRepeats(value, in: account) }
    }

    /// Shows a decision only after it was saved, and tells when that failed.
    @discardableResult
    private func change(_ save: () throws -> Void) -> Bool {
        do {
            try save()
            decisions = backlog.account(account)
            return true
        } catch {
            setStatus(.raw(error.localizedDescription))
            return false
        }
    }

    // MARK: Draws

    /// Records the result of a draw or of a duel.
    func registerSelection(_ game: GameEntry) {
        let date = now()
        drawnCycle.insert(game.id)
        remember(game, at: date)
        change { try backlog.recordDraw(of: game, at: date, in: account) }
    }

    /// Leaves out the games that already came up. When there is no other one, this pool starts over,
    /// and games drawn from other pools still count as seen.
    func withoutRepeats(_ candidates: [GameEntry]) -> [GameEntry] {
        guard decisions.avoidRepeats else { return candidates }
        let unseen = candidates.filter { !drawnCycle.contains($0.id) }
        guard unseen.isEmpty else { return unseen }
        drawnCycle.subtract(candidates.map(\.id))
        return candidates
    }

    func clearHistory() {
        guard change({ try backlog.clearDraws(in: account) }) else { return }
        drawnCycle = []
        forgetHistory()
    }

    /// The draws of this account, latest first.
    var historyRows: [HistoryRow] {
        let formatter = formatter
        let games = Dictionary(library.compactMap { game in game.steamAppId.map { ($0, game) } }, uniquingKeysWith: { first, _ in first })
        return decisions.draws.enumerated().map { index, draw in
            HistoryRow(
                id: index,
                appId: draw.appId,
                title: draw.title,
                time: formatter.dateAndTime(draw.selectedAt),
                wasPlayed: games[draw.appId].flatMap { BacklogAnalyzer.wasPlayed($0, after: draw) }
            )
        }
    }

    /// Opens a drawn game, if it is still here.
    func openGame(from row: HistoryRow) {
        guard let game = library.first(where: { $0.steamAppId == row.appId }) else { return }
        openGame(game)
    }
}
