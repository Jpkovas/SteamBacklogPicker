import XCTest
@testable import SteamBacklogPickerMac

/// How games are filtered, searched, sorted and suggested, and what becomes of the answer about a Steam family.
/// The other half is LibraryRuleTests.cs.
@MainActor
final class LibraryRuleTests: XCTestCase {
    func testQueriesMatchTheSharedCases() async throws {
        let rules = try LibraryRules.load()
        XCTAssertFalse(rules.queries.isEmpty)
        for query in rules.queries {
            let store = try makeStore(rules, query)
            XCTAssertEqual(store.visibleGames.compactMap(\.steamAppId), query.games, "\(query)")
        }
    }

    func testSuggestionsMatchTheSharedCases() async throws {
        let rules = try LibraryRules.load()
        XCTAssertFalse(rules.suggestions.isEmpty)
        let games = rules.games.map { $0.game(now: rules.now) }
        let statuses = try rules.statuses()
        for day in rules.suggestions {
            let timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: Int(day.utcOffsetHours * 3_600)))
            let picks = DailyPicks.choose(from: games, count: games.count, now: day.now, timeZone: timeZone) { statuses[$0.id] ?? .none }
            XCTAssertEqual(picks.compactMap(\.steamAppId), day.games, "\(day)")
        }
    }

    func testTypesOfAppsMatchTheSharedCases() async throws {
        let types = try LibraryRules.load().types
        XCTAssertFalse(types.isEmpty)
        let folder = try SteamFolder()
        defer { folder.remove() }
        try folder.writeActivity(types.enumerated().map { index, type in
            #""\#(index + 1)" { "name" "App" "AppType" "\#(type.name)" }"#
        }.joined(separator: "\n"))

        let games = SteamLibraryService(steamDirectory: folder.url, appNameResolver: FakeStoreNames()).loadLibrary()

        let categories = Dictionary(uniqueKeysWithValues: games.compactMap { game in game.steamAppId.map { ($0, game.productCategory) } })
        for (index, type) in types.enumerated() {
            XCTAssertEqual(categories[UInt32(index + 1)], type.category, type.name)
        }
    }

    func testFamilyLibrariesMatchTheSharedCases() async throws {
        let rules = try LibraryRules.load()
        XCTAssertFalse(rules.families.isEmpty)
        for expected in rules.families {
            let steam = FakeSteam()
            steam.on(.familyGroup, expected.withoutFamily == true ? .noFamily : .family)
            steam.on(.familyApps, .apps(expected.answer.map(\.app)))
            let family = try await steam.client.family(of: steam.session(), language: "english")
            var library = LibrarySnapshot()
            library.profile = expected.anotherProfile == true ? FakeSteam.relative : FakeSteam.me
            library.account = library.profile
            library.games = expected.library.map { $0.game(now: rules.now) }
            library = library.seen(by: FakeSteam.me)

            _ = library.merge(expected.outdated == true ? .outdated(family, .familyOutdated) : .current(family))

            XCTAssertEqual(library.games.map(LibraryRules.Result.init), expected.result, expected.why)
        }
    }

    private func makeStore(_ rules: LibraryRules, _ query: LibraryRules.Query) throws -> AppStore {
        let store = AppStore(
            loadLibrary: { [] },
            openURL: { _ in false },
            notificationSender: NullGameNotificationService(),
            diagnosticLogger: NullDiagnosticLogger(),
            initialLanguage: try XCTUnwrap(AppLanguage(rawValue: query.language ?? "en-US")),
            persistState: false,
            now: { rules.now }
        )
        store.library = rules.games.map { $0.game(now: rules.now) }
        let statuses = try rules.statuses()
        for game in store.library {
            store.classify(game, as: statuses[game.id] ?? .none)
        }
        store.preferences.filters = query.filters?.filters ?? SelectionFilters()
        store.settings.librarySort = query.sort ?? .title
        store.query = try query.query()
        return store
    }
}

private struct LibraryRules: Decodable {
    struct Query: Decodable {
        let why: String?
        let filters: Filters?
        let search: String?
        let language: String?
        let owner: String?
        let status: String?
        let sort: LibrarySort?
        let games: [UInt32]

        func query() throws -> LibraryQuery {
            LibraryQuery(search: search ?? "", owner: try XCTUnwrap(LibraryQuery.Owner(rawValue: owner ?? "All")), status: try wantedStatus())
        }

        private func wantedStatus() throws -> LibraryQuery.Status {
            switch status {
            case nil:
                return .active
            case "All":
                return .all
            case let name?:
                return .only(try LibraryRules.status(named: name))
            }
        }
    }

    struct Filters: Decodable {
        let installed: Bool?
        let deck: Bool?
        let mac: Bool?
        let collection: String?
        let categories: Set<ProductCategory>?
        let playtime: PlaytimeBand?
        let players: PlayerMode?
        let genre: Int?
        let tag: Int?
        let reviews: Int?
        let gameLanguage: String?
        let controller: Bool?

        var filters: SelectionFilters {
            var filters = SelectionFilters()
            filters.requireInstalled = installed ?? false
            filters.excludeDeckUnsupported = deck ?? false
            filters.requireMacCompatible = mac ?? false
            filters.requiredCollection = collection
            filters.includedCategories = categories ?? filters.includedCategories
            filters.playtime = playtime
            filters.players = players ?? .any
            filters.term = genre.map(StoreTerm.genre) ?? tag.map(StoreTerm.tag) ?? .any
            filters.minimumReviewPercentage = reviews
            filters.requiredLanguage = gameLanguage
            filters.requireControllerSupport = controller ?? false
            return filters
        }
    }

    struct Day: Decodable {
        let now: Date
        let utcOffsetHours: Double
        let games: [UInt32]
    }

    struct Family: Decodable {
        let why: String
        let outdated: Bool?
        let withoutFamily: Bool?
        let anotherProfile: Bool?
        let library: [SharedFacts]
        let answer: [App]
        let result: [Result]
    }

    struct AppType: Decodable {
        let name: String
        let category: ProductCategory
    }

    struct App: Decodable {
        let id: UInt32
        let name: String
        let type: Int
        let owners: [String]
        let excluded: Int?

        var app: FakeSteam.App {
            FakeSteam.App(
                id: id, name: name, type: type,
                owners: owners.map { $0 == "me" ? FakeSteam.me : FakeSteam.relative }, excluded: excluded ?? 0
            )
        }
    }

    struct Result: Decodable, Equatable {
        let id: UInt32
        let title: String
        let owner: OwnershipType
        let category: ProductCategory
        let installed: Bool?
        let minutes: Int?

        init(_ game: GameEntry) {
            id = game.steamAppId ?? 0
            title = game.title
            owner = game.ownershipType
            category = game.productCategory
            installed = game.installState == .installed ? true : nil
            minutes = game.playtimeMinutes
        }
    }

    let now: Date
    let games: [SharedFacts]
    let queries: [Query]
    let suggestions: [Day]
    let types: [AppType]
    let families: [Family]

    static func load() throws -> LibraryRules {
        try SharedCases.load("library-rules.json")
    }

    static func status(named name: String) throws -> BacklogStatus {
        try XCTUnwrap(BacklogStatus.allCases.first { $0.name == name }, name)
    }

    func statuses() throws -> [GameEntry.ID: BacklogStatus] {
        var statuses: [GameEntry.ID: BacklogStatus] = [:]
        for facts in games {
            statuses[facts.game(now: now).id] = try facts.status.map(Self.status)
        }
        return statuses
    }
}
