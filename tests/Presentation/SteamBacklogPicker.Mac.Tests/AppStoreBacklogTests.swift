import XCTest
@testable import SteamBacklogPickerMac

/// What the player decides about the games and looks for among them.
@MainActor
final class AppStoreBacklogTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("AppStoreBacklogTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: Decisions

    func testClassificationIsSavedAndCanBeTakenBack() {
        let store = makeStore(games(3))
        let game = store.library[0]
        XCTAssertFalse(store.canUndo)

        store.classify(game, as: .wantToPlay)
        store.classify(game, as: .playing)

        XCTAssertEqual(store.status(of: game), .playing)
        XCTAssertEqual(store.statusMessage, store.text("Workspace_BacklogSaved"))
        XCTAssertEqual(makeStore(games(3)).status(of: game), .playing)
        store.undo()
        XCTAssertEqual(store.status(of: game), .wantToPlay, "Only the latest step comes back.")
        XCTAssertFalse(store.canUndo)
        XCTAssertEqual(makeStore(games(3)).status(of: game), .wantToPlay)
    }

    func testMenuBarClassifiesTheSelectedRowOrTheOpenGame() {
        let store = makeStore(games(3))
        store.page = .library
        XCTAssertNil(store.gameToClassify, "No row was chosen yet.")
        store.highlightedGameId = store.library[1].id
        XCTAssertEqual(store.gameToClassify?.title, "Game 2")

        store.openGame(store.library[2])
        XCTAssertEqual(store.gameToClassify?.title, "Game 3", "The page now shows another game.")

        store.page = .settings
        XCTAssertNil(store.gameToClassify, "Nothing on this page says which game would change.")
        store.page = .library
        store.classify(store.library[1], as: .hidden)
        XCTAssertNil(store.gameToClassify, "The row left the list.")
    }

    func testDecisionThatCannotBeSavedIsNotShown() async throws {
        let blocked = directory.appendingPathComponent("file")
        try Data().write(to: blocked)
        let store = makeStore(games(2), backlogURL: blocked.appendingPathComponent("backlog.json"))

        store.classify(store.library[0], as: .completed)

        XCTAssertEqual(store.status(of: store.library[0]), .none)
        XCTAssertFalse(store.canUndo)
        XCTAssertNotEqual(store.statusMessage, store.text("Workspace_BacklogSaved"))
        XCTAssertEqual(store.eligibleGames().count, 2)
    }

    func testFinishedGameLeavesTheDrawAndTheSelection() {
        let store = makeStore(games(2))
        store.openGame(store.library[0])

        store.classify(store.library[0], as: .completed)

        XCTAssertNil(store.selectedGame)
        XCTAssertEqual(store.drawCandidates().map(\.title), ["Game 2"])
        store.query.status = .only(.completed)
        XCTAssertEqual(store.visibleGames.map(\.title), ["Game 1"])
        XCTAssertTrue(store.isFiltering)
        store.clearFilters()
        XCTAssertEqual(store.visibleGames.map(\.title), ["Game 2"])
        XCTAssertFalse(store.isFiltering)
    }

    // MARK: Draws

    func testEveryGameComesUpBeforeAnyRepeats() async {
        let store = makeStore(games(3))

        var titles: [String?] = []
        for _ in 0..<4 {
            await store.drawGame()
            titles.append(store.selectedGame?.title)
        }

        XCTAssertEqual(titles, ["Game 1", "Game 2", "Game 3", "Game 1"])
        store.setAvoidRepeats(false)
        await store.drawGame()
        XCTAssertEqual(store.selectedGame?.title, "Game 1")
        XCTAssertFalse(makeStore(games(3)).decisions.avoidRepeats)
    }

    func testHistoryTellsWhatBecameOfEachDraw() async {
        let store = makeStore([
            testGame(1, "Played since", minutes: 90, idleDays: 0),
            testGame(2, "Forgotten", minutes: 0),
            testGame(3, "Without a record")
        ])
        for _ in 0..<3 {
            await store.drawGame()
        }

        // Steam noticed the first one an hour after the draw.
        store.library[0].lastPlayed = testNow.addingTimeInterval(3_600)

        XCTAssertEqual(store.historyRows.map(\.title), ["Without a record", "Forgotten", "Played since"])
        XCTAssertEqual(store.historyRows.map(\.wasPlayed), [nil, false, true])
        XCTAssertEqual(store.historyRows.map(\.id), [0, 1, 2])
        store.page = .history
        store.openGame(from: store.historyRows[1])
        XCTAssertEqual(store.selectedGame?.title, "Forgotten")
        XCTAssertEqual(store.page, .discover)

        store.library.removeFirst()
        store.page = .history
        store.openGame(from: store.historyRows[2])
        XCTAssertEqual(store.page, .history, "The game is not here anymore.")

        store.clearHistory()
        XCTAssertTrue(store.historyRows.isEmpty)
        XCTAssertTrue(makeStore(games(1)).historyRows.isEmpty)
    }

    func testSuspenseEndsOnTheGameThatWasDrawn() async {
        let store = makeStore(games(5))
        store.isMotionAllowed = { true }
        let draw = Task { await store.drawGame() }
        var shown: [String] = []
        await waitUntil {
            if let title = store.suspenseTitle, title != shown.last {
                shown.append(title)
                XCTAssertEqual(store.decisions.draws.count, 1, "The game is chosen and saved before the show.")
                XCTAssertTrue(store.isDrawing)
            }
            return store.selectedGame != nil
        }
        await draw.value

        XCTAssertGreaterThan(shown.count, 3)
        XCTAssertEqual(shown.last, store.selectedGame?.title)
        XCTAssertNil(store.suspenseTitle)

        store.settings.showsSuspense = false
        let start = Date()
        await store.drawGame()
        XCTAssertLessThan(Date().timeIntervalSince(start), 0.5)
    }

    // MARK: Search and filters

    func testSuggestionsStayDuringTheDayAndLeaveTheSelectionOut() {
        let store = makeStore(games(12))
        store.previewSuggestion()
        let first = store.selectedGame
        let others = store.suggestions

        XCTAssertNotNil(first)
        XCTAssertEqual(others.count, 3)
        XCTAssertFalse(others.contains { $0.id == first?.id })
        XCTAssertEqual(store.suggestions, others)
        store.openGame(others[0])
        XCTAssertEqual(Set(store.suggestions.map(\.id)), Set(([first].compactMap { $0 } + others.dropFirst()).map(\.id)))

        store.classify(others[1], as: .completed)
        XCTAssertEqual(store.suggestions.count, 3, "The next game of the day takes its place.")
        XCTAssertFalse(store.suggestions.contains { $0.id == others[1].id })
    }

    func testSearchOpensTheLibraryAndLimitsEverything() {
        let store = makeStore(games(12))

        store.search()
        store.query.search = "game 1"

        XCTAssertEqual(store.page, .library)
        XCTAssertTrue(store.isSearchWanted)
        XCTAssertEqual(store.visibleGames.count, 4, "1, 10, 11 and 12.")
        XCTAssertEqual(store.drawCandidates().count, 4)
        XCTAssertEqual(store.statusMessage, "4 games available after applying filters (of 12 games).")
        store.query.search = "nothing like it"
        XCTAssertFalse(store.canDraw)
    }

    func testEscapeGivesUpOneThingAtATime() {
        let store = makeStore(games(2))
        XCTAssertFalse(store.canDismiss)
        store.query.search = "game"
        store.showsAdvancedFilters = true
        store.sync.isCompleting = true

        store.dismiss()
        XCTAssertEqual(store.query.search, "")
        XCTAssertTrue(store.showsAdvancedFilters)
        store.dismiss()
        XCTAssertFalse(store.showsAdvancedFilters)
        XCTAssertFalse(store.sync.isBusy)
        XCTAssertFalse(store.canDismiss)

        store.query.search = "game"
        store.showsAdvancedFilters = true
        store.page = .history
        XCTAssertFalse(store.canDismiss, "The search is not on this page.")
        store.page = .library
        XCTAssertFalse(store.showsAdvancedFilters, "Another page starts with its list in sight.")
    }

    func testFiltersFollowTheLanguageOfTheInterface() {
        let store = makeStore([
            testGame(1, "Translated", metadata: GameMetadata(languages: ["english", "brazilian"])),
            testGame(2, "Only English", metadata: GameMetadata(languages: ["english"]))
        ])
        store.requiresInterfaceLanguage.wrappedValue = true
        XCTAssertEqual(store.visibleGames.count, 2)

        store.language = .portuguese

        XCTAssertEqual(store.preferences.filters.requiredLanguage, "brazilian")
        XCTAssertEqual(store.visibleGames.map(\.title), ["Translated"])
        store.requiresInterfaceLanguage.wrappedValue = false
        XCTAssertEqual(store.visibleGames.count, 2)
    }

    func testTermsListGenresThenTagsWithTheirGames() {
        let store = makeStore([
            testGame(1, "Action RPG", metadata: GameMetadata(genreIds: [1, 3], storeTagIds: [122, 1716])),
            testGame(2, "Shooter", metadata: GameMetadata(genreIds: [1], storeTagIds: [1716])),
            testGame(3, "No data")
        ])
        XCTAssertEqual(store.termOptions.map(\.label), ["All", "Action (2)", "RPG (1)", "Roguelike (2)"], "The RPG tag would only repeat the genre.")

        store.preferences.filters.term = .tag(29_482)
        XCTAssertEqual(store.termOptions.last?.label, "Souls-like (0)", "A choice from before is still a choice.")
        XCTAssertEqual(store.reviewOptions, [nil, 70, 80, 90, 95])
        store.preferences.filters.minimumReviewPercentage = 88
        XCTAssertEqual(store.reviewOptions, [nil, 70, 80, 88, 90, 95])
    }

    func testSettingsAreRemembered() {
        let defaults = MemoryDefaults()
        let store = makeStore(games(1), userDefaults: defaults)
        store.settings.librarySort = .mostPlayed
        store.settings.showsSuspense = false
        store.settings.isNetworkEnabled = false
        store.query.search = "game"

        let reopened = makeStore(games(1), userDefaults: defaults)

        XCTAssertEqual(reopened.settings, store.settings)
        XCTAssertEqual(reopened.query, LibraryQuery(), "What the player looked for ends with the app.")
        defaults.set(Data(#"{"librarySort":"FromTheFuture","isNetworkEnabled":false}"#.utf8), forKey: "SteamBacklogPicker.Settings")
        let older = makeStore(games(1), userDefaults: defaults).settings
        XCTAssertEqual(older.librarySort, .title)
        XCTAssertFalse(older.isNetworkEnabled)
        XCTAssertTrue(older.showsSuspense)
    }

    func testFiltersOnlyShowWhereTheyCount() {
        let store = makeStore(games(2))
        let shown = AppPage.allCases.filter { page in
            store.page = page
            return store.showsFilters
        }
        XCTAssertEqual(shown, [.discover, .duel, .library])
        store.page = .duel
        store.startDuel()
        XCTAssertFalse(store.showsFilters, "The duel already has its games.")
    }

    // MARK: Helpers

    private func games(_ count: Int) -> [GameEntry] {
        (1...count).map { testGame(UInt32($0), "Game \($0)", minutes: 0) }
    }

    private func makeStore(_ library: [GameEntry], backlogURL: URL? = nil, userDefaults: UserDefaults? = nil) -> AppStore {
        let store = AppStore(
            loadLibrary: { library },
            backlogURL: backlogURL ?? directory.appendingPathComponent("backlog.json"),
            openURL: { _ in true },
            notificationSender: NullGameNotificationService(),
            diagnosticLogger: NullDiagnosticLogger(),
            randomDouble: { 0 },
            initialLanguage: .english,
            persistState: userDefaults != nil,
            userDefaults: userDefaults ?? .standard,
            now: { testNow }
        )
        store.library = library
        return store
    }
}
