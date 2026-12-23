import XCTest
@testable import SteamBacklogPickerMac

/// What the player does on each page, from the state behind the screens.
@MainActor
final class AppStoreTests: XCTestCase {
    // MARK: Draw modes

    func testDrawOnlyPicksGamesThatFitTheMode() async {
        let store = makeStore([
            testGame(1, "Finished", minutes: 900, idleDays: 200),
            testGame(2, "Untouched", minutes: 0),
            testGame(3, "Recent", minutes: 300, idleDays: 1),
            testGame(4, "Also untouched", minutes: 0)
        ])
        store.preferences.drawMode = .neverPlayed
        store.setAvoidRepeats(false)

        var titles = Set<String>()
        for value in [0.0, 0.49, 0.5, 0.999] {
            random = { value }
            await store.drawGame()
            titles.insert(store.selectedGame?.title ?? "nothing")
        }

        XCTAssertEqual(titles, ["Untouched", "Also untouched"])
        XCTAssertEqual(store.drawSummary, "Drawn from 2 games.")
        XCTAssertEqual(store.history.count, 4)
        XCTAssertEqual(store.history.last?.selectedAt, testNow)
    }

    func testCuratedDrawFollowsTheWeightsAndTellsTheOdds() async {
        let store = makeStore([
            testGame(1, "Worn out", minutes: 9_000, idleDays: 400, metadata: GameMetadata(reviewPercentage: 40)),
            testGame(2, "Untouched gem", minutes: 0, metadata: GameMetadata(reviewPercentage: 97))
        ])
        store.preferences.drawMode = .curated
        store.setAvoidRepeats(false)
        let weights = store.library.map { DrawPlanner.weight(.curated, $0, now: testNow) }
        let firstShare = weights[0] / (weights[0] + weights[1])

        random = { firstShare * 0.9 }
        await store.drawGame()
        XCTAssertEqual(store.selectedGame?.title, "Worn out")

        random = { firstShare * 1.1 }
        await store.drawGame()
        XCTAssertEqual(store.selectedGame?.title, "Untouched gem")
        XCTAssertEqual(store.drawSummary, "Drawn from 2 games, with a \(store.formatter.odds(1 - firstShare)) chance.")
        XCTAssertGreaterThan(1 - firstShare, 0.85)
    }

    func testModeCountsRespectTheFilters() {
        let store = makeStore([
            testGame(1, "Installed", minutes: 0, installed: true),
            testGame(2, "Available", minutes: 0),
            testGame(3, "Recent", minutes: 60, idleDays: 2, installed: true),
            testGame(4, "Editor", minutes: 0, installed: true, category: .tool)
        ])
        XCTAssertEqual(store.drawModeCounts[.surprise], 3)
        XCTAssertEqual(store.drawModeCounts[.neverPlayed], 2)
        XCTAssertEqual(store.drawModeCounts[.keepGoing], 1)
        XCTAssertEqual(store.drawModeCounts.count, DrawMode.allCases.count)

        store.preferences.filters.requireInstalled = true

        XCTAssertEqual(store.drawModeCounts[.surprise], 2)
        XCTAssertEqual(store.drawModeCounts[.neverPlayed], 1)
    }

    func testStatusCountsWhatTheModeCanDraw() {
        let store = makeStore([
            testGame(1, "Untouched", minutes: 0),
            testGame(2, "Recent", minutes: 60, idleDays: 2),
            testGame(3, "Old", minutes: 600, idleDays: 300)
        ])

        store.preferences.drawMode = .neverPlayed
        XCTAssertEqual(store.statusMessage, "1 game available after applying filters (of 3 games).")
        XCTAssertTrue(store.canDraw)

        store.preferences.drawMode = .acclaimed
        XCTAssertEqual(store.statusMessage, "No games match the current filters (0 of 3 games).")
        XCTAssertFalse(store.canDraw)
        XCTAssertFalse(store.canStartDuel)

        store.preferences.drawMode = .surprise
        XCTAssertEqual(store.statusMessage, "3 games available to draw.")
    }

    func testEmptyModeDoesNotBlameTheFiltersForMissingStoreData() {
        let missing = "Reviews and genres from the store are missing. Open Steam on this computer, then refresh the library."
        let noMatch = "No game fits this mode and the current filters."
        let store = makeStore([testGame(1, "Untouched", minutes: 0)])

        store.preferences.drawMode = .acclaimed
        XCTAssertEqual(store.describeSelectedMode(store.drawModeCounts), missing)
        store.preferences.drawMode = .quickSession
        XCTAssertEqual(store.describeSelectedMode(store.drawModeCounts), missing)
        store.preferences.drawMode = .keepGoing
        XCTAssertEqual(store.describeSelectedMode(store.drawModeCounts), noMatch, "Playtime comes from the profile.")
        store.preferences.drawMode = .neverPlayed
        XCTAssertEqual(store.describeSelectedMode(store.drawModeCounts), store.drawModeHelp(.neverPlayed))

        store.library[0].metadata.genreIds = [1]
        store.preferences.drawMode = .quickSession
        XCTAssertEqual(store.describeSelectedMode(store.drawModeCounts), noMatch)
    }

    func testChangingTheModeKeepsTheSelectedGame() {
        let game = testGame(1, "Recent", minutes: 60, idleDays: 2)
        let store = makeStore([game, testGame(2, "Untouched", minutes: 0)])
        store.selectedGame = game

        store.preferences.drawMode = .neverPlayed

        XCTAssertEqual(store.selectedGame, game, "The mode only matters for the next draw.")
    }

    func testDrawReturnsToTheDiscoverPage() async {
        let store = makeStore([testGame(1, "Only one")])
        store.page = .insights

        await store.drawGame()

        XCTAssertEqual(store.page, .discover)
        XCTAssertEqual(store.selectedGame?.title, "Only one")
    }

    func testModeIsRemembered() {
        let userDefaults = MemoryDefaults()

        makeStore([], userDefaults: userDefaults).preferences.drawMode = .quickSession

        XCTAssertEqual(makeStore([], userDefaults: userDefaults).preferences.drawMode, .quickSession)
    }

    // MARK: The selected game

    func testReasonsAndFactsDescribeTheSelectedGame() {
        let store = makeStore([])
        XCTAssertEqual(store.selectionReasons, [])
        XCTAssertEqual(store.selectionFacts, [])
        XCTAssertNil(store.drawSummary)

        store.selectedGame = testGame(
            1, "Gem", minutes: 45, idleDays: 200, metadata: GameMetadata(genreIds: [4], reviewPercentage: 96, developer: "Two Moths")
        )

        XCTAssertEqual(store.selectionReasons, [
            "Untouched for 6 months", "Only 45 min played so far", "Acclaimed: 96% positive reviews", "Suits a short session"
        ])
        XCTAssertEqual(store.selectionFacts.first, GameFact(label: "Playtime", value: "45 min"))
        XCTAssertTrue(store.selectionFacts.contains(GameFact(label: "Studio", value: "Two Moths")))
        XCTAssertNil(store.drawSummary, "Nobody drew it.")

        store.language = .portuguese
        XCTAssertEqual(store.selectionReasons.first, "Parado há 6 meses")
        XCTAssertEqual(store.selectionFacts.first, GameFact(label: "Tempo de jogo", value: "45 min"))
    }

    func testOpeningAGameReplacesTheResultOfTheDraw() async {
        let other = testGame(2, "Other", minutes: 0)
        let store = makeStore([testGame(1, "Drawn", minutes: 0), other])
        await store.drawGame()
        XCTAssertEqual(store.drawSummary, "Drawn from 2 games.")
        store.page = .insights

        store.openGame(other)

        XCTAssertEqual(store.page, .discover)
        XCTAssertEqual(store.selectedGame, other)
        XCTAssertNil(store.drawSummary)
        XCTAssertEqual(store.statusMessage, "2 games available to draw.", "The status should stop announcing the drawn game.")
    }

    // MARK: Duel

    func testDuelReducesEightGamesToOneChampion() {
        let store = makeStore(games(20))
        store.page = .duel
        XCTAssertNil(store.duel)
        XCTAssertEqual(store.duelIntro, "The bracket draws 8 games from 20 games. You only choose between two at a time.")

        store.startDuel()
        for match in 0..<7 {
            XCTAssertTrue(store.isDuelRunning)
            XCTAssertEqual(store.duel?.decidedMatches, match)
            store.chooseContender(.right)
        }

        guard let champion = store.duel?.champion else {
            return XCTFail("Seven choices should leave one game.")
        }
        XCTAssertFalse(store.isDuelRunning)
        XCTAssertEqual(store.selectedGame, champion, "Launching should be one click away.")
        XCTAssertEqual(store.statusMessage, "Duel winner: \(champion.title)")
        XCTAssertEqual(store.history.map(\.gameId), [champion.id])
        XCTAssertNil(store.drawSummary)
        XCTAssertFalse(store.canUndoDuel, "The result is already in the history.")
        XCTAssertTrue(store.canStartDuel)
    }

    func testUndoWalksBackThroughTheRounds() {
        let store = makeStore(games(4))
        store.startDuel()
        XCTAssertFalse(store.canUndoDuel)
        let opening = store.duel

        store.chooseContender(.left)
        store.chooseContender(.left)
        XCTAssertEqual(store.duel?.contendersInRound, 2)
        store.undoDuel()
        XCTAssertEqual(store.duel?.contendersInRound, 4)
        XCTAssertEqual(store.duel?.match, 2)
        store.undoDuel()

        XCTAssertEqual(store.duel, opening)
        XCTAssertFalse(store.canUndoDuel)
        store.undoDuel()
        XCTAssertEqual(store.duel, opening)
        store.endDuel()
        XCTAssertNil(store.duel)
    }

    func testDuelRespectsTheModeAndTheFilters() {
        let store = makeStore(games(6) + [
            testGame(50, "Played", minutes: 600, idleDays: 2, installed: true),
            testGame(51, "Also played", minutes: 700, idleDays: 3)
        ])
        store.preferences.drawMode = .keepGoing
        store.startDuel()
        XCTAssertEqual(Set([store.duel?.left?.title, store.duel?.right?.title]), ["Played", "Also played"])
        store.endDuel()

        store.preferences.filters.requireInstalled = true

        XCTAssertFalse(store.canStartDuel)
        XCTAssertTrue(store.duelIntro.hasPrefix("Not enough fighters"))
        store.startDuel()
        XCTAssertNil(store.duel)
    }

    func testDuelSurvivesUpdatesButNotAMissingContender() async {
        let store = makeStore(games(2))
        store.startDuel()

        steam.games = games(2).map { game in
            var renamed = game
            renamed.title += " Remastered"
            return renamed
        }
        await store.refreshLibrary()
        XCTAssertEqual(store.duel?.left.map(store.currentData)?.title.hasSuffix("Remastered"), true)

        store.chooseContender(.left)
        XCTAssertEqual(store.selectedGame?.title.hasSuffix("Remastered"), true, "The result should use the current data.")
        store.startDuel()

        steam.games = games(1)
        await store.refreshLibrary()
        XCTAssertNil(store.duel)
    }

    func testDuelResultEndsWithThePageWhileARunningDuelWaits() {
        let store = makeStore(games(4))
        store.page = .duel
        store.startDuel()
        store.chooseContender(.left)
        store.page = .insights
        store.page = .duel
        XCTAssertEqual(store.duel?.match, 2, "Looking something up should not cost the bracket.")

        store.chooseContender(.left)
        store.chooseContender(.left)
        let champion = store.selectedGame
        store.page = .discover

        XCTAssertNotNil(champion)
        XCTAssertEqual(store.selectedGame, champion)
        XCTAssertNil(store.duel)
    }

    func testDuelResultEndsWhenAnotherGameIsSelected() async {
        let store = makeStore(games(4))
        store.startDuel()
        while store.isDuelRunning {
            store.chooseContender(.left)
        }
        XCTAssertNotNil(store.duel?.champion)

        store.selectedGame = store.library.first { $0.id != store.duel?.champion?.id }

        XCTAssertNil(store.duel, "The play button of the result would launch the other game.")
    }

    // MARK: Report

    func testReportCountsTheLibraryAndTheFollowThrough() {
        let store = makeStore(
            [
                testGame(1, "Obeyed", minutes: 60, idleDays: 1),
                testGame(2, "Ignored", minutes: 0),
                testGame(3, "Editor", minutes: 10, category: .tool)
            ],
            history: [
                SelectionHistoryEntry(gameId: "steam:1", title: "Obeyed", selectedAt: testNow.addingTimeInterval(-3 * 86_400)),
                SelectionHistoryEntry(gameId: "steam:2", title: "Ignored", selectedAt: testNow.addingTimeInterval(-2 * 86_400))
            ]
        )
        // The report is a mirror, so filters and modes do not flatter it.
        store.preferences.filters.requireInstalled = true
        store.preferences.drawMode = .acclaimed

        let report = store.makeReport()

        XCTAssertEqual(report.headline, "50%")
        XCTAssertEqual(report.tiles.map(\.value), ["2", "1", "1 h", "0 min"])
        XCTAssertEqual(report.followThrough, "Of the latest games drawn, you played 1 of 2.")
    }

    func testReportNumbersOpenTheGamesTheyCounted() {
        let store = makeStore([
            testGame(2, "Alpha", minutes: 0, metadata: GameMetadata(genreIds: [1, 3])),
            testGame(3, "Mid", minutes: 90, metadata: GameMetadata(genreIds: [3])),
            testGame(4, "Unknown", metadata: GameMetadata(genreIds: [1])),
            testGame(5, "Album", minutes: 0, category: .soundtrack, metadata: GameMetadata(genreIds: [1])),
            testGame(1, "zebra", minutes: 0, metadata: GameMetadata(genreIds: [1]))
        ])
        // Nothing that the player chose before may hide a game that the report counted.
        store.preferences.filters.requireInstalled = true
        store.query = LibraryQuery(search: "mid", owner: .family)
        store.classify(store.library[0], as: .completed)
        store.page = .insights

        store.openGroup(.playtime(.neverPlayed))

        XCTAssertEqual(store.page, .library)
        XCTAssertEqual(store.visibleGames.map(\.title), ["Alpha", "zebra"])
        store.openGroup(.genre(1))
        XCTAssertEqual(store.visibleGames.map(\.title), ["Alpha", "Unknown", "zebra"])
        let insights = BacklogAnalyzer.analyze(store.library)
        for band in insights.playtimeBands {
            store.openGroup(.playtime(band.band))
            XCTAssertEqual(store.visibleGames.count, band.games, band.band.rawValue)
        }
        for genre in insights.genres {
            store.openGroup(.genre(genre.genreId))
            XCTAssertEqual(store.visibleGames.count, genre.games, "\(genre.genreId)")
        }
    }

    // MARK: Helpers

    private let steam = FakeSteam()
    private var random: () -> Double = { 0 }

    private func games(_ count: Int) -> [GameEntry] {
        (1...count).map { testGame(UInt32($0), "Game \($0)", minutes: 0) }
    }

    private func makeStore(
        _ library: [GameEntry],
        history: [SelectionHistoryEntry] = [],
        userDefaults: UserDefaults? = nil
    ) -> AppStore {
        let steam = steam
        let store = AppStore(
            loadLibrary: { steam.games },
            openURL: { _ in true },
            notificationSender: NullGameNotificationService(),
            diagnosticLogger: NullDiagnosticLogger(),
            randomDouble: { [unowned self] in random() },
            drawDelayNanoseconds: 0,
            initialHistory: history,
            initialLanguage: .english,
            persistState: userDefaults != nil,
            userDefaults: userDefaults ?? .standard,
            now: { testNow }
        )
        store.library = library
        return store
    }

    private final class FakeSteam: @unchecked Sendable {
        var games: [GameEntry] = []
    }
}
