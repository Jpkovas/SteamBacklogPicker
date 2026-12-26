import Foundation

/// A duel shows two games at a time until one is left.
extension AppStore {
    var isDuelRunning: Bool {
        duel != nil && duel?.champion == nil
    }

    var canStartDuel: Bool {
        !isDrawing && !isRefreshing && DuelBracket.size(for: drawCandidates().count) > 0
    }

    var canUndoDuel: Bool {
        isDuelRunning && !previousDuels.isEmpty
    }

    var duelIntro: String {
        let pool = drawCandidates().count
        let size = DuelBracket.size(for: pool)
        return size == 0
            ? text("Duel_NotEnough")
            : formatter.format("Duel_IntroHelp", gameCount(size), gameCount(pool))
    }

    func startDuel() {
        guard canStartDuel else { return }
        let now = now()
        let mode = preferences.drawMode
        let candidates = drawCandidates(at: now)
        let contenders = WeightedChoice.sample(
            candidates,
            count: DuelBracket.size(for: candidates.count),
            weight: { DrawPlanner.weight(mode, $0, status: status(of: $0), now: now) },
            random: randomDouble
        )
        guard let bracket = DuelBracket(contenders: contenders) else { return }
        previousDuels = []
        duel = bracket
    }

    func chooseContender(_ side: DuelBracket.Side) {
        guard let current = duel, current.champion == nil else { return }
        let next = current.choosing(side)
        previousDuels.append(current)
        duel = next
        if let champion = next.champion {
            crown(currentData(of: champion))
        }
    }

    func undoDuel() {
        guard canUndoDuel else { return }
        duel = previousDuels.removeLast()
    }

    func endDuel() {
        previousDuels = []
        duel = nil
    }

    /// The bracket keeps the games it was created with, and the library can change in the meantime.
    func currentData(of game: GameEntry) -> GameEntry {
        library.first { $0.id == game.id } ?? game
    }

    /// Keeps the bracket through library updates, unless a contender is gone.
    func endDuelIfOutdated() {
        guard let duel else { return }
        let ids = Set(library.map(\.id))
        if duel.contenders.contains(where: { !ids.contains($0.id) }) {
            endDuel()
        }
    }

    private func crown(_ champion: GameEntry) {
        previousDuels = []
        lastDraw = nil
        selectedGame = champion
        registerSelection(champion)
        setStatus(.duelWon(champion.title))
    }
}
