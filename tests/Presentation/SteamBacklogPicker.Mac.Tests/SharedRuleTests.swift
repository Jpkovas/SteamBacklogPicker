import XCTest
@testable import SteamBacklogPickerMac

/// The Windows and Linux apps are written in C# and have the same rules. Both sides read the same cases, so a rule
/// cannot change on one side only. The other half is SharedRuleTests.cs.
final class SharedRuleTests: XCTestCase {
    func testGameRulesMatchTheSharedCases() throws {
        let shared = try SharedRules.load()
        XCTAssertFalse(shared.games.isEmpty)
        for expected in shared.games {
            let game = expected.facts.game(id: 1, now: shared.now)
            let title = expected.facts.title

            XCTAssertEqual(game.playtimeBand?.rawValue, expected.band, title)
            let modes = DrawMode.allCases.filter { ![.surprise, .curated].contains($0) && DrawPlanner.matches($0, game, now: shared.now) }
            XCTAssertEqual(modes.map(\.rawValue), expected.modes, title)
            XCTAssertEqual(DrawPlanner.weight(.curated, game, now: shared.now), expected.affinity, accuracy: 1e-6, title)
            for (code, words) in expected.says {
                let formatter = testFormatter(try XCTUnwrap(AppLanguage(rawValue: code)))
                let reasons = DrawPlanner.explain(game, now: shared.now).map { formatter.reason($0, now: shared.now) }
                XCTAssertEqual(reasons, words.reasons, title)
                XCTAssertEqual(formatter.activity(game, now: shared.now), words.activity ?? "", title)
                XCTAssertEqual(formatter.description(game), words.description ?? "", title)
            }
        }
    }

    func testReportMatchesTheSharedCases() throws {
        let shared = try SharedRules.load()
        let library = shared.games.enumerated().map { $0.element.facts.game(id: UInt32($0.offset + 1), now: shared.now) }
        XCTAssertEqual(shared.report.count, AppLanguage.allCases.count)
        for (code, expected) in shared.report {
            let formatter = testFormatter(try XCTUnwrap(AppLanguage(rawValue: code)))
            let report = BacklogReport(BacklogAnalyzer.analyze(library), followThrough: FollowThrough(), formatter: formatter)

            XCTAssertTrue(report.hasActivityData)
            XCTAssertEqual(report.headline, expected.headline)
            XCTAssertEqual(report.quip, expected.quip)
            XCTAssertEqual(report.tiles.map { "\($0.label): \($0.value)" }, expected.tiles)
            XCTAssertEqual(report.playtimeBars.map(\.detail), expected.playtimeBars)
            XCTAssertEqual(report.genreBars.map(\.detail), expected.genreBars)
            XCTAssertEqual(report.mostPlayed.map(describe), expected.mostPlayed)
            XCTAssertEqual(report.mostPlayedHelp, expected.mostPlayedHelp)
            XCTAssertEqual(report.forgottenGems.map(describe), expected.forgottenGems)
            XCTAssertEqual(report.forgottenGemsHelp, expected.forgottenGemsHelp)
            XCTAssertEqual(report.idleGames.map(describe), expected.idleGames)
            XCTAssertEqual(report.idleHelp, expected.idleHelp)
            XCTAssertEqual(report.projection, expected.projection)
            XCTAssertEqual(report.untracked, expected.untracked)
        }
    }

    func testDuelsMatchTheSharedCases() throws {
        let shared = try SharedRules.load()
        XCTAssertFalse(shared.duelSizes.isEmpty)
        for pair in shared.duelSizes {
            XCTAssertEqual(DuelBracket.size(for: pair[0]), pair[1], "\(pair[0]) games")
        }
        XCTAssertFalse(shared.duels.isEmpty)
        for expected in shared.duels {
            let games = expected.contenders.enumerated().map { testGame(UInt32($0.offset + 1), String($0.element)) }
            var bracket = try XCTUnwrap(DuelBracket(contenders: games))
            var matches: [String] = []
            for choice in expected.choices {
                let left = try XCTUnwrap(bracket.left).title
                let right = try XCTUnwrap(bracket.right).title
                let alive = bracket.contenders.map(\.title).joined()
                matches.append("\(bracket.contendersInRound), \(bracket.match) of \(bracket.matchesInRound): \(left) x \(right) (\(alive))")
                bracket = bracket.choosing(choice == "L" ? .left : .right)
            }

            XCTAssertEqual(matches, expected.matches)
            XCTAssertEqual(bracket.champion?.title, expected.champion)
        }
    }

    func testTextsMatchTheSharedCases() throws {
        let shared = try SharedRules.load()
        XCTAssertFalse(shared.texts.isEmpty)
        for expected in shared.texts {
            XCTAssertEqual(try write(expected, with: testFormatter(.english)), expected.english, "\(expected.kind) \(expected.value)")
            XCTAssertEqual(try write(expected, with: testFormatter(.portuguese)), expected.portuguese, "\(expected.kind) \(expected.value)")
        }
    }

    func testQuickSessionTagsMatchTheSharedCases() throws {
        let shared = try SharedRules.load()
        let roguelike = 1716
        func fits(_ tags: Int...) -> Bool {
            DrawPlanner.fitsQuickSession(testGame(1, "Tagged", metadata: GameMetadata(storeTagIds: tags)))
        }

        let tags = try StoreVocabularyFile.identifiers(of: "tag")

        XCTAssertEqual(tags.filter { fits($0) }, shared.quickSessionTags)
        XCTAssertEqual(tags.filter { !fits(roguelike, $0) }, shared.longCommitmentTags)
    }

    func testStoreNamesMatchTheVocabularyOfTheOtherApps() throws {
        for (kind, names) in [("genre", StoreVocabulary.genres), ("tag", StoreVocabulary.tags)] {
            let terms = try StoreVocabularyFile.terms(of: kind)
            XCTAssertFalse(terms.isEmpty)
            XCTAssertEqual(names.count, terms.count)
            for term in terms {
                XCTAssertEqual(names[term.id], StoreVocabulary.Term(english: term.english, portuguese: term.portuguese), "\(kind) \(term.id)")
            }
        }
        XCTAssertNil(StoreVocabulary.genreName(999, language: .english))
        XCTAssertNil(StoreVocabulary.tagName(1, language: .english))
    }

    private func describe(_ game: ReportGame) -> String {
        "\(game.game.title): \(game.value)"
    }

    private func write(_ text: SharedRules.Text, with formatter: GameTextFormatter) throws -> String {
        switch text.kind {
        case "playtime":
            return formatter.playtime(minutes: Int(text.value))
        case "span":
            return formatter.span(text.value * 86_400)
        case "forecast":
            return formatter.forecast(text.value * 86_400)
        case "size":
            return formatter.size(Int64(text.value))
        case "percentage":
            return formatter.percentage(ofRatio: text.value)
        case "quip":
            return formatter.quip(neverPlayedRatio: text.value)
        case "odds":
            return formatter.odds(text.value)
        case "number":
            return formatter.number(Int(text.value))
        default:
            throw NSError(domain: "SharedRuleTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unknown text kind \(text.kind)"])
        }
    }
}

private struct SharedRules: Decodable {
    struct Game: Decodable {
        let facts: Facts
        let band: String?
        let modes: [String]
        let affinity: Double
        let says: [String: Words]
    }

    struct Words: Decodable {
        let reasons: [String]
        let activity: String?
        let description: String?
    }

    struct Facts: Decodable {
        let title: String
        let minutes: Int?
        let recentMinutes: Int?
        let idleDays: Double?
        let installed: Bool?
        let size: Int64?
        let category: ProductCategory?
        let genres: [Int]?
        let tags: [Int]?
        let reviews: Int?
        let reviewScore: Int?
        let metacritic: Int?
        let developer: String?

        func game(id: UInt32, now: Date) -> GameEntry {
            var game = testGame(
                id, title, minutes: minutes, recentMinutes: recentMinutes, installed: installed ?? false, size: size,
                category: category ?? .game,
                metadata: GameMetadata(
                    genreIds: genres ?? [], storeTagIds: tags ?? [], reviewPercentage: reviews, reviewScore: reviewScore,
                    metacriticScore: metacritic, developer: developer
                )
            )
            game.lastPlayed = idleDays.map { now.addingTimeInterval(-$0 * 86_400) }
            return game
        }
    }

    struct Report: Decodable {
        let headline: String
        let quip: String
        let tiles: [String]
        let playtimeBars: [String]
        let genreBars: [String]
        let mostPlayed: [String]
        let mostPlayedHelp: String
        let forgottenGems: [String]
        let forgottenGemsHelp: String
        let idleGames: [String]
        let idleHelp: String
        let projection: String
        let untracked: String
    }

    struct Duel: Decodable {
        let contenders: String
        let choices: String
        let matches: [String]
        let champion: String
    }

    struct Text: Decodable {
        let kind: String
        let value: Double
        let english: String
        let portuguese: String

        enum CodingKeys: String, CodingKey {
            case kind
            case value
            case english = "en-US"
            case portuguese = "pt-BR"
        }
    }

    let now: Date
    let games: [Game]
    let report: [String: Report]
    let texts: [Text]
    let duelSizes: [[Int]]
    let duels: [Duel]
    let quickSessionTags: [Int]
    let longCommitmentTags: [Int]

    static func load() throws -> SharedRules {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let file = URL(fileURLWithPath: "tests/TestUtilities/SharedCases/backlog-rules.json")
        return try decoder.decode(SharedRules.self, from: Data(contentsOf: file))
    }
}

/// The names that the other apps embed.
private enum StoreVocabularyFile {
    static func terms(of kind: String) throws -> [(id: Int, english: String, portuguese: String)] {
        let file = "src/Presentation/SteamBacklogPicker.AppCore/Services/Store/store-vocabulary.tsv"
        return try String(contentsOfFile: file, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map { $0.split(separator: "\t").map(String.init) }
            .filter { $0.count == 4 && $0[0] == kind }
            .map { (try XCTUnwrap(Int($0[1])), $0[2], $0[3]) }
    }

    static func identifiers(of kind: String) throws -> [Int] {
        try terms(of: kind).map(\.id).sorted()
    }
}
