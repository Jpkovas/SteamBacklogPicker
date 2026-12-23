import Foundation

/// What the player can choose before a draw, the draw itself, and what the app can say about the result.
extension AppStore {
    private static let suspenseFrames = 12
    private static let suspenseEnds = 0.22

    var canDraw: Bool {
        !isDrawing && !isRefreshing && !drawCandidates().isEmpty
    }

    /// Eligible games that also fit the selected mode.
    func drawCandidates(at now: Date) -> [GameEntry] {
        eligibleGames().filter { DrawPlanner.matches(preferences.drawMode, $0, status: status(of: $0), now: now) }
    }

    func drawCandidates() -> [GameEntry] {
        drawCandidates(at: now())
    }

    func drawGame() async {
        guard !isDrawing, !isRefreshing else { return }

        page = .discover
        if library.isEmpty {
            await refreshLibrary()
            guard !library.isEmpty else { return }
        }

        isDrawing = true
        defer { isDrawing = false }

        selectedGame = nil
        setStatus(.drawing)

        if drawDelayNanoseconds > 0 {
            try? await Task.sleep(nanoseconds: drawDelayNanoseconds)
        }

        let now = now()
        let account = account
        let candidates = withoutRepeats(drawCandidates(at: now))
        guard !candidates.isEmpty else {
            updateEligibilitySummary()
            return
        }

        let (selected, odds) = chooseGame(from: candidates, at: now)
        registerSelection(selected)
        await showSuspense(for: selected, among: candidates)

        guard account == self.account else { return }
        // The library and the filters can change during the suspense. The result stands while the game still fits.
        guard let game = library.first(where: { $0.id == selected.id }), isWanted(game) else {
            updateEligibilitySummary()
            return
        }
        lastDraw = DrawOutcome(gameId: game.id, candidates: candidates.count, odds: odds)
        selectedGame = game
        setStatus(.drawn(game.title))
        notificationSender.showGameSelected(game, title: text("Notifications_GameDrawn"))
    }

    private func chooseGame(from candidates: [GameEntry], at now: Date) -> (game: GameEntry, odds: Double?) {
        let value = max(0, min(nextRandomDouble(), 0.999_999_999_999))
        if preferences.drawMode == .curated {
            let weights = candidates.map { DrawPlanner.weight(.curated, $0, status: status(of: $0), now: now) }
            if let index = WeightedChoice.index(in: weights, at: value) {
                return (candidates[index], weights[index] / weights.reduce(0, +))
            }
        }

        let index = min(candidates.count - 1, Int((value * Double(candidates.count)).rounded(.down)))
        return (candidates[index], nil)
    }

    /// Runs a few titles past the player, slowing down, before the result. The game is already chosen and saved
    /// at this point, so the suspense cannot change the outcome.
    private func showSuspense(for winner: GameEntry, among candidates: [GameEntry]) async {
        guard settings.showsSuspense, isMotionAllowed(), candidates.count > 1 else { return }
        defer { suspenseTitle = nil }
        for frame in 0..<Self.suspenseFrames {
            let title = candidates[Int.random(in: 0..<candidates.count)].title
            suspenseTitle = title == suspenseTitle ? candidates[Int.random(in: 0..<candidates.count)].title : title
            let progress = Double(frame) / Double(Self.suspenseFrames - 1)
            try? await Task.sleep(nanoseconds: UInt64((0.045 + 0.13 * progress * progress) * 1_000_000_000))
        }
        suspenseTitle = winner.title
        try? await Task.sleep(nanoseconds: UInt64(Self.suspenseEnds * 1_000_000_000))
    }

    /// How many eligible games fit each mode.
    var drawModeCounts: [DrawMode: Int] {
        let now = now()
        let eligible = eligibleGames().map { (game: $0, status: status(of: $0)) }
        return Dictionary(uniqueKeysWithValues: DrawMode.allCases.map { mode in
            (mode, eligible.reduce(0) { $0 + (DrawPlanner.matches(mode, $1.game, status: $1.status, now: now) ? 1 : 0) })
        })
    }

    /// Why the selected game makes sense right now. An empty list is an honest answer.
    var selectionReasons: [String] {
        guard let selectedGame else { return [] }
        let now = now()
        return DrawPlanner.explain(selectedGame, status: status(of: selectedGame), now: now).map { formatter.reason($0, now: now) }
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
