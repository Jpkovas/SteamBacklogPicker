import XCTest
@testable import SteamBacklogPickerMac

final class BacklogRuleTests: XCTestCase {
    // MARK: Weighted choices

    func testWeightedChoiceFollowsTheWeights() {
        let weights = [1.0, 3.0, 0.0, 6.0]

        XCTAssertEqual(WeightedChoice.index(in: weights, at: 0), 0)
        XCTAssertEqual(WeightedChoice.index(in: weights, at: 0.05), 0)
        XCTAssertEqual(WeightedChoice.index(in: weights, at: 0.11), 1)
        XCTAssertEqual(WeightedChoice.index(in: weights, at: 0.39), 1)
        XCTAssertEqual(WeightedChoice.index(in: weights, at: 0.41), 3)
        XCTAssertEqual(WeightedChoice.index(in: weights, at: 0.999_999), 3)
    }

    func testWeightedChoiceNeverPicksAZeroWeight() {
        XCTAssertEqual(WeightedChoice.index(in: [0, 0, 1, 0], at: 0), 2)
        XCTAssertEqual(WeightedChoice.index(in: [0, 0, 1, 0], at: 1), 2)
        XCTAssertNil(WeightedChoice.index(in: [0, 0], at: 0.5))
        XCTAssertNil(WeightedChoice.index(in: [], at: 0.5))
    }

    func testSampleReturnsDistinctItemsAndRespectsWeights() {
        var random = DotNetCompatibleRandom(seed: 7)
        let next = { random.nextDouble() }
        let items = Array(1...50)

        XCTAssertEqual(Set(WeightedChoice.sample(items, count: 8, weight: { _ in 1 }, random: next)).count, 8)
        XCTAssertEqual(WeightedChoice.sample(items, count: 80, weight: { _ in 1 }, random: next).sorted(), items)
        XCTAssertEqual(WeightedChoice.sample(items, count: 8, weight: { $0 == 3 ? 1 : 0 }, random: next), [3])
        XCTAssertEqual(WeightedChoice.sample(items, count: 8, weight: { _ in .nan }, random: next), [])
        XCTAssertEqual(WeightedChoice.sample(items, count: 0, weight: { _ in 1 }, random: next), [])

        let heavyFirst = (0..<2_000).filter { _ in
            WeightedChoice.sample(["light", "heavy"], count: 1, weight: { $0 == "heavy" ? 9 : 1 }, random: next) == ["heavy"]
        }.count
        XCTAssertTrue((1_720...1_880).contains(heavyFirst), "Nine out of ten draws should pick the heavier item, not \(heavyFirst) in 2000.")
    }

    func testOnlyTheCuratedModeChangesTheOdds() {
        let acclaimed = testGame(1, "Acclaimed", minutes: 0, metadata: GameMetadata(reviewPercentage: 97))
        for mode in DrawMode.allCases where mode != .curated {
            XCTAssertEqual(DrawPlanner.weight(mode, acclaimed, now: testNow), 1, mode.rawValue)
        }
        XCTAssertGreaterThan(DrawPlanner.weight(.curated, acclaimed, now: testNow), 2)
    }

    // MARK: Duel

    func testDuelUsesTheLargestPossibleBracket() {
        for (available, size) in [(0, 0), (1, 0), (2, 2), (3, 2), (4, 4), (7, 4), (8, 8), (500, 8)] {
            XCTAssertEqual(DuelBracket.size(for: available), size, "\(available) games")
        }
    }

    func testDuelAdvancesWinnersUntilAChampionRemains() throws {
        let games = (1...8).map { testGame(UInt32($0), "Game \($0)") }
        var bracket = try XCTUnwrap(DuelBracket(contenders: games))
        var progress: [String] = []

        while bracket.champion == nil {
            progress.append("\(bracket.contendersInRound): \(bracket.match)/\(bracket.matchesInRound)")
            // The higher number always wins.
            bracket = bracket.choosing(.right)
        }

        XCTAssertEqual(progress, ["8: 1/4", "8: 2/4", "8: 3/4", "8: 4/4", "4: 1/2", "4: 2/2", "2: 1/1"])
        XCTAssertEqual(bracket.champion?.title, "Game 8")
        XCTAssertEqual(bracket.decidedMatches, bracket.totalMatches)
        XCTAssertEqual(bracket.size, 8)
        XCTAssertNil(bracket.left)
        XCTAssertNil(bracket.right)
        XCTAssertEqual(bracket.choosing(.left), bracket, "A finished bracket has nothing left to choose.")
    }

    func testDuelKeepsThePreviousBracketAndForgetsTheLosers() throws {
        let games = (1...4).map { testGame(UInt32($0), "Game \($0)") }
        let start = try XCTUnwrap(DuelBracket(contenders: games))

        let next = start.choosing(.left)

        XCTAssertEqual([start.left?.title, start.right?.title], ["Game 1", "Game 2"])
        XCTAssertEqual([next.left?.title, next.right?.title], ["Game 3", "Game 4"])
        XCTAssertEqual(start.contenders.count, 4)
        XCTAssertEqual(next.contenders.map(\.title), ["Game 1", "Game 3", "Game 4"])
    }

    func testDuelRejectsInvalidBrackets() {
        let games = (1...3).map { testGame(UInt32($0), "Game \($0)") }
        XCTAssertNil(DuelBracket(contenders: []))
        XCTAssertNil(DuelBracket(contenders: games))
        XCTAssertNil(DuelBracket(contenders: [games[0], games[0]]))
    }

    // MARK: Report

    func testReportIsEmptyWithoutGames() {
        XCTAssertEqual(BacklogAnalyzer.analyze([]), BacklogInsights())
        XCTAssertEqual(BacklogAnalyzer.analyze([testGame(1, "Score", minutes: 0, category: .soundtrack)]), BacklogInsights())
    }

    func testReportAdmitsWhenThereIsNoActivityOnRecord() {
        let report = BacklogReport(
            BacklogAnalyzer.analyze([testGame(1, "Unknown")]), followThrough: FollowThrough(), formatter: testFormatter(.english)
        )
        XCTAssertFalse(report.hasActivityData)
    }

    func testReportDoesNotPromiseAnEndWithoutPaceOrPendingGames() {
        let stopped = BacklogAnalyzer.analyze([testGame(1, "Untouched", minutes: 0)])
        let finished = BacklogAnalyzer.analyze([testGame(1, "Played", minutes: 30, recentMinutes: 30)])
        let text = { BacklogReport($0, followThrough: FollowThrough(), formatter: testFormatter(.english)).projection }

        XCTAssertEqual(stopped.projection, BacklogProjection(games: 1, assumedMinutesPerGame: 600, duration: nil))
        XCTAssertTrue(text(stopped).hasSuffix("you will be done in never."), text(stopped))
        XCTAssertNil(finished.projection)
        XCTAssertEqual(text(finished), "The pile is empty. You may buy one more. Just one.")
    }

    func testReportKeepsExtremeProjectionsReadable() throws {
        var library = (1...2_000).map { testGame(UInt32($0), "Game \($0)", minutes: 0) }
        library.append(testGame(9_999, "One minute", minutes: 1, recentMinutes: 1))

        let duration = try XCTUnwrap(BacklogAnalyzer.analyze(library).projection?.duration)

        XCTAssertEqual(testFormatter(.english).forecast(duration), "999 years")
    }

    func testReportGroupsListTheGamesTheyCounted() {
        let library = [
            testGame(1, "zebra", minutes: 0, metadata: GameMetadata(genreIds: [1])),
            testGame(2, "Alpha", minutes: 0, metadata: GameMetadata(genreIds: [1, 3])),
            testGame(3, "Mid", minutes: 90, metadata: GameMetadata(genreIds: [3])),
            testGame(4, "Unknown", metadata: GameMetadata(genreIds: [1])),
            testGame(5, "Album", minutes: 0, category: .soundtrack, metadata: GameMetadata(genreIds: [1]))
        ]
        let insights = BacklogAnalyzer.analyze(library)

        XCTAssertEqual(BacklogAnalyzer.games(of: .playtime(.neverPlayed), in: library).map(\.title), ["Alpha", "zebra"])
        XCTAssertEqual(BacklogAnalyzer.games(of: .genre(1), in: library).map(\.title), ["Alpha", "Unknown", "zebra"])
        for band in insights.playtimeBands {
            XCTAssertEqual(BacklogAnalyzer.games(of: .playtime(band.band), in: library).count, band.games, band.band.rawValue)
        }
        for genre in insights.genres {
            XCTAssertEqual(BacklogAnalyzer.games(of: .genre(genre.genreId), in: library).count, genre.games, "\(genre.genreId)")
        }
    }

    func testFollowThroughCountsEachDrawnGameOnce() {
        let library = [
            testGame(1, "Obeyed", minutes: 60, idleDays: 1),
            testGame(2, "Ignored", minutes: 60, idleDays: 30),
            testGame(3, "Never opened", minutes: 0),
            testGame(4, "Unknown")
        ]
        func draw(_ appId: UInt32, daysAgo: Double) -> SelectionHistoryEntry {
            SelectionHistoryEntry(gameId: "steam:\(appId)", title: "", selectedAt: testNow.addingTimeInterval(-daysAgo * 86_400))
        }
        // The first draw of "Ignored" was obeyed, but only the latest one counts.
        let history = [
            draw(2, daysAgo: 40), draw(1, daysAgo: 5), draw(3, daysAgo: 4), draw(4, daysAgo: 3), draw(99, daysAgo: 2), draw(2, daysAgo: 1)
        ]

        XCTAssertEqual(BacklogAnalyzer.followThrough(of: history, in: library), FollowThrough(draws: 3, played: 1))
        XCTAssertEqual(BacklogAnalyzer.followThrough(of: [], in: library), FollowThrough())
    }

    func testFollowThroughLooksAtTheLatestTwentyGames() {
        let library = (1...30).map { testGame(UInt32($0), "Game \($0)", minutes: 60, idleDays: 0) }
        let history = library.map { SelectionHistoryEntry(gameId: $0.id, title: $0.title, selectedAt: testNow.addingTimeInterval(-3_600)) }

        XCTAssertEqual(BacklogAnalyzer.followThrough(of: history, in: library), FollowThrough(draws: 20, played: 20))
    }

    // MARK: Texts

    func testAgoComparesCalendarDaysInTheLocalTimeZone() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: -3 * 3_600))
        let formatter = GameTextFormatter(language: .english, calendar: calendar)
        let oneInTheMorning = Date(timeIntervalSince1970: 1_797_739_200) // 2026-12-20 01:00 at -03:00

        XCTAssertEqual(formatter.ago(oneInTheMorning.addingTimeInterval(-90 * 60), now: oneInTheMorning), "yesterday")
        XCTAssertEqual(formatter.ago(oneInTheMorning.addingTimeInterval(5 * 3_600), now: oneInTheMorning), "today")
    }

    func testFactsListOnlyWhatIsKnown() throws {
        var game = testGame(
            1, "Known", minutes: 5_022, idleDays: 1, installed: true, size: 77_880_000_000,
            metadata: GameMetadata(
                genreIds: [3, 1, 999, 25, 2], reviewPercentage: 96, metacriticScore: 96,
                releaseDate: Date(timeIntervalSince1970: 1_691_020_800), controllerSupport: .full, developer: "Larian Studios"
            )
        )
        game.achievements = AchievementProgress(unlocked: 23, total: 1_054)
        game.deckCompatibility = .verified

        let facts = testFormatter(.english).facts(game, now: testNow)

        XCTAssertEqual(facts.map { "\($0.label): \($0.value)" }, [
            "Playtime: 84 h", "Last session: yesterday", "Reviews: 96% positive", "Metacritic: 96", "Achievements: 23 of 1,054",
            "Genres: RPG, Action, Adventure", "Studio: Larian Studios", "Released: Aug 2023", "Controller: Full support",
            "Steam Deck: Verified", "On disk: 72.5\u{A0}GB"
        ])
        XCTAssertEqual(testFormatter(.english).facts(testGame(2, "Unknown", size: 10), now: testNow), [], "Unknown facts are not shown.")
        XCTAssertEqual(testFormatter(.portuguese).facts(testGame(3, "New", minutes: 0), now: testNow).map(\.value), ["Nunca aberto"])
    }

    // MARK: Saved preferences

    func testDrawModeSurvivesARoundTripAndUnknownModes() throws {
        var preferences = SelectionPreferences()
        preferences.drawMode = .secondChance
        preferences.historyLimit = 12
        let saved = try JSONEncoder().encode(preferences)
        XCTAssertEqual(try JSONDecoder().decode(SelectionPreferences.self, from: saved), preferences)

        let older = Data(#"{"historyLimit":12}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(SelectionPreferences.self, from: older).drawMode, .surprise)

        let newer = Data(#"{"historyLimit":12,"drawMode":"Horoscope"}"#.utf8)
        let decoded = try JSONDecoder().decode(SelectionPreferences.self, from: newer)
        XCTAssertEqual(decoded.drawMode, .surprise)
        XCTAssertEqual(decoded.historyLimit, 12, "One unknown value must not discard the others.")
    }
}
