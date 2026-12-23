import XCTest
@testable import SteamBacklogPickerMac

/// The library of an account: how it is read, completed by Steam and exported.
@MainActor
final class AppStoreLibraryTests: XCTestCase {
    private let steam = FakeSteam()
    private var folder: SteamFolder!
    private var directory: URL!

    override func setUp() async throws {
        folder = try SteamFolder()
        try folder.writeManifest(10)
        try folder.writeActivity(#"""
            "10" { "name" "Installed 10" "AppType" "game" "Playtime" "90" }
            "20" { "name" "Bought" "AppType" "game" "Playtime" "0" }
            """#)
        steam.on(.familyApps, .apps([
            .init(id: 10, name: "Installed 10", owners: [FakeSteam.me]),
            .init(id: 20, name: "Bought", owners: [FakeSteam.me, FakeSteam.relative]),
            .init(id: 30, name: "Borrowed", owners: [FakeSteam.relative]),
            .init(id: 40, name: "Album", type: 8192, owners: [FakeSteam.relative]),
            .init(id: 50, name: "Kept by Its Publisher", owners: [FakeSteam.relative], excluded: 3)
        ]))
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("AppStoreLibraryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        folder.remove()
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: Export

    func testExportCarriesTheGamesOfTheFamilyAfterTheConnection() async throws {
        let store = makeStore()
        await store.refreshLibrary()
        await settle(store)
        XCTAssertEqual(store.library.map(\.title), ["Bought", "Installed 10"])
        XCTAssertEqual(Set(store.library.map(\.ownershipType)), [.unknown], "The files of Steam do not say whose a game is.")

        store.connectSteam()
        await settle(store)
        let url = directory.appendingPathComponent("library.json")
        store.chooseExportFile = { name, format in
            XCTAssertEqual(format, .json)
            XCTAssertTrue(name.hasPrefix("steam-library-2026") && name.hasSuffix(".json"), name)
            return url
        }
        await store.exportLibrary(as: .json)

        let file = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        XCTAssertEqual(file["account"] as? String, FakeSteam.me)
        XCTAssertEqual(["gameCount", "ownedCount", "familySharedCount", "installedCount"].map { file[$0] as? Int }, [4, 2, 2, 1])
        let games = try XCTUnwrap(file["games"] as? [[String: Any]])
        XCTAssertEqual(games.map { $0["title"] as? String }, ["Album", "Borrowed", "Bought", "Installed 10"])
        XCTAssertEqual(games.map { $0["ownership"] as? String }, ["FamilyShared", "FamilyShared", "Owned", "Owned"])
        XCTAssertEqual(games.map { $0["category"] as? String }, ["Soundtrack", "Game", "Game", "Game"])
        XCTAssertEqual(store.statusMessage, "Exported 4 games to \(url.path)")
    }

    func testExportWaitsForTheFamilyUnlessThePlayerGivesUp() async throws {
        let store = makeStore()
        var gamesMeanwhile: Int?
        var exportsMeanwhile: Bool?
        steam.during(.familyApps) {
            await MainActor.run {
                gamesMeanwhile = store.library.count
                exportsMeanwhile = store.canExport
            }
        }
        store.connectSteam()
        await settle(store)
        XCTAssertEqual(gamesMeanwhile, 2)
        XCTAssertEqual(exportsMeanwhile, false, "A file without the family would look complete.")
        XCTAssertTrue(store.canExport)

        steam.during(.familyApps) { await MainActor.run { store.cancelSynchronization() } }
        await store.refreshLibrary()
        await settle(store)
        XCTAssertEqual(store.sync.message, .canceled)
        XCTAssertEqual(store.library.count, 4, "What Steam said before still counts.")
        XCTAssertTrue(store.canExport)
    }

    func testExportIgnoresTheFiltersAndTheSearch() async throws {
        let store = makeStore()
        await store.refreshLibrary()
        await settle(store)
        store.classify(store.library[0], as: .playing)
        store.preferences.filters.requireInstalled = true
        store.query.search = "nothing like it"
        XCTAssertTrue(store.visibleGames.isEmpty)
        let url = directory.appendingPathComponent("library.csv")
        store.chooseExportFile = { _, _ in url }

        await store.exportLibrary(as: .csv)

        let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\r\n")
        XCTAssertEqual(lines.count, 4, "The header, two games and the end of the last line.")
        XCTAssertTrue(lines[1].contains("Bought") && lines[1].contains("Playing"), lines[1])
    }

    func testExportKeepsTheLibraryOfTheMomentItStarted() async throws {
        let store = makeStore()
        await store.refreshLibrary()
        await settle(store)
        let url = directory.appendingPathComponent("library.json")
        store.chooseExportFile = { [unowned store] _, _ in
            XCTAssertFalse(store.canExport, "One window for the file is enough.")
            store.library = []
            return url
        }

        await store.exportLibrary(as: .json)

        let file = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        XCTAssertEqual(file["gameCount"] as? Int, 2)
        XCTAssertFalse(store.canExport, "There is nothing left to export.")
    }

    func testExportTellsWhenThereIsNoFile() async throws {
        let store = makeStore()
        await store.refreshLibrary()
        await settle(store)

        await store.exportLibrary(as: .json)
        XCTAssertEqual(store.statusMessage, store.text("Workspace_ExportCanceled"))

        let taken = directory!
        store.chooseExportFile = { _, _ in taken }
        await store.exportLibrary(as: .json)
        XCTAssertTrue(store.statusMessage.hasPrefix("Could not export"), store.statusMessage)
        XCTAssertTrue(store.canExport)
    }

    // MARK: Connection

    func testCodeIsOnScreenOnlyWhileItWaits() async throws {
        steam.on(.pollLogin, .waiting, .newCode("https://s.team/q/1/2", client: "77"), .approval(of: FakeSteam.me))
        let store = makeStore()
        let seen = Collected<String?>()
        steam.during(.pollLogin) { await MainActor.run { seen.append(store.sync.challenge?.lastPathComponent) } }
        XCTAssertTrue(store.canConnect)

        store.connectSteam()
        XCTAssertFalse(store.canConnect)
        await settle(store)

        XCTAssertEqual(seen.all, ["1", "1", "2"])
        XCTAssertNil(store.sync.challenge)
        XCTAssertTrue(store.isConnected)
        XCTAssertEqual(store.sync.message, .ready)
        XCTAssertNil(store.sync.problem)
        XCTAssertEqual(store.accountSummary, "Steam account \(FakeSteam.me)")
        XCTAssertEqual(store.lastSyncSummary, "Updated at " + store.formatter.time(testNow))
    }

    func testGivingUpOnTheCodeKeepsTheLibrary() async throws {
        let store = makeStore()
        await store.refreshLibrary()
        await settle(store)
        steam.on(.pollLogin, .waiting)
        steam.during(.pollLogin) { await MainActor.run { store.cancelSynchronization() } }

        store.connectSteam()
        await settle(store)

        XCTAssertFalse(store.isConnected)
        XCTAssertTrue(store.canConnect)
        XCTAssertNil(store.sync.challenge)
        XCTAssertNil(store.sync.problem)
        XCTAssertEqual(store.sync.message, .canceled)
        XCTAssertEqual(store.library.count, 2)
    }

    func testLoginThatFailedSaysWhyAndCanBeRepeated() async throws {
        let log = FakeDiagnosticLogger()
        let store = makeStore(log: log)
        steam.on(.beginLogin, .status(500))
        store.connectSteam()
        await settle(store)
        XCTAssertEqual(store.sync.problem, .loginFailed)
        XCTAssertEqual(store.syncProblemSummary, store.text("Sync_Problem_LoginFailed"))
        XCTAssertEqual(log.errorMessages, ["Steam synchronization: LoginFailed (answered(500))."], "The player reads a sentence. The number is for whoever looks into it.")

        steam.on(.beginLogin, .code("https://s.team/q/1/1"))
        store.connectSteam()
        await settle(store)
        XCTAssertNil(store.sync.problem)
        XCTAssertTrue(store.isConnected)
    }

    func testAccessThatEndedLeavesTheLocalLibrary() async throws {
        let log = FakeDiagnosticLogger()
        let store = makeStore(log: log)
        store.connectSteam()
        await settle(store)
        XCTAssertEqual(store.library.count, 4)
        steam.on(.familyGroup, .status(401))

        await store.refreshLibrary()
        await settle(store)

        XCTAssertFalse(store.isConnected)
        XCTAssertEqual(store.sync.problem, .accessEnded)
        XCTAssertEqual(store.sync.message, .partial)
        XCTAssertEqual(log.errorMessages, ["Steam synchronization: AccessEnded (refused(401))."])
        XCTAssertEqual(store.library.map(\.title), ["Bought", "Installed 10"])
        XCTAssertFalse(store.library.contains { $0.ownershipType == .familyShared })
    }

    func testRefreshKeepsTheFamilyInPlaceWhileSteamAnswers() async throws {
        let store = makeStore()
        store.connectSteam()
        await settle(store)
        store.openGame(try XCTUnwrap(store.library.first { $0.title == "Borrowed" }))
        store.drawnCycle = Set(store.library.map(\.id))
        var meanwhile: (titles: [String], open: String?) = ([], nil)
        steam.during(.familyApps) {
            await MainActor.run { meanwhile = (store.library.map(\.title), store.selectedGame?.title) }
        }

        await store.refreshLibrary()
        await settle(store)

        XCTAssertEqual(meanwhile.titles, ["Album", "Borrowed", "Bought", "Installed 10"])
        XCTAssertEqual(meanwhile.open, "Borrowed")
        XCTAssertEqual(store.selectedGame?.title, "Borrowed")
        XCTAssertEqual(store.drawnCycle, Set(store.library.map(\.id)), "The next draws still know what already came up.")
    }

    func testEveryAccountHasItsOwnGamesAndDecisions() async throws {
        let store = makeStore()
        await store.refreshLibrary()
        await settle(store)
        store.classify(store.library[0], as: .playing)
        await store.drawGame()
        XCTAssertEqual(store.historyRows.count, 1)
        steam.on(.pollLogin, .approval(of: FakeSteam.relative))
        steam.on(.familyApps, .apps([.init(id: 20, name: "Bought", owners: [FakeSteam.me])]))

        store.connectSteam()
        await settle(store)

        XCTAssertEqual(store.account, FakeSteam.relative)
        XCTAssertEqual(store.library.map(\.title), ["Bought", "Installed 10"])
        XCTAssertEqual(store.library.map(\.ownershipType), [.familyShared, .unknown])
        XCTAssertEqual(store.library.map(\.playtimeMinutes), [nil, nil], "The activity belongs to the profile.")
        XCTAssertTrue(store.decisions.games.isEmpty)
        XCTAssertTrue(store.historyRows.isEmpty)
        XCTAssertFalse(store.canUndo)

        await store.disconnectSteam()
        await settle(store)

        XCTAssertEqual(store.account, FakeSteam.me)
        XCTAssertFalse(store.isConnected)
        XCTAssertEqual(store.decisions.games, [20: .playing])
        XCTAssertEqual(store.historyRows.count, 1)
        XCTAssertEqual(store.library.map(\.playtimeMinutes), [0, 90])
    }

    func testConnectionDuringAReadingReadsAgain() async throws {
        steam.on(.pollLogin, .approval(of: FakeSteam.relative))
        let connected = Collected<Bool>()
        let store = makeStore { _ in
            // The files take as long as the login.
            let end = Date().addingTimeInterval(5)
            while connected.all.isEmpty, Date() < end { usleep(1_000) }
            return FakeStoreNames()
        }
        let reading = Task { await store.refreshLibrary() }
        await waitUntil { store.isRefreshing }

        store.connectSteam()
        await store.login?.value
        XCTAssertTrue(store.isRefreshing)
        connected.append(true)
        await reading.value
        await settle(store)

        XCTAssertEqual(store.account, FakeSteam.relative, "The files were being read for the profile of this computer.")
        XCTAssertTrue(store.library.contains { $0.title == "Borrowed" })
        XCTAssertFalse(store.isRefreshing)
    }

    // MARK: Network and language

    func testWithoutTheNetworkNobodyIsAsked() async throws {
        let names = FakeStoreNames(knowing: { SteamAppDescription(name: "Name \($0)", type: "game") })
        try folder.writeActivity(#""60" { "Playtime" "5" }"#)
        let store = makeStore { _ in names }
        store.settings.isNetworkEnabled = false

        await store.refreshLibrary()
        await settle(store)

        XCTAssertTrue(names.asked.all.isEmpty)
        XCTAssertEqual(store.sync.message, .localOnly)
        XCTAssertEqual(store.missingNameCount, 1)
        XCTAssertFalse(store.pictures(of: store.library[0]).isNetworkAllowed)

        store.settings.isNetworkEnabled = true
        await settle(store)
        XCTAssertEqual(store.missingNameCount, 0)
        XCTAssertEqual(store.sync.message, .ready)

        store.settings.isNetworkEnabled = false
        store.connectSteam()
        XCTAssertTrue(store.settings.isNetworkEnabled, "Asking for the connection is asking for the network.")
        await settle(store)
    }

    func testLanguageChangeNamesTheGamesAgain() async throws {
        try folder.writeActivity(#""60" { "Playtime" "5" }"#)
        let looked = Collected<Bool>()
        let store = makeStore { language in
            FakeStoreNames(knowing: {
                // The answer in the other language takes until the test has seen the screen.
                let end = Date().addingTimeInterval(5)
                while language != "english", looked.all.isEmpty, Date() < end { usleep(1_000) }
                return SteamAppDescription(name: "Name \($0) in \(language)", type: "game")
            })
        }
        await store.refreshLibrary()
        await settle(store)
        let game = try XCTUnwrap(store.library.first { $0.steamAppId == 60 })
        XCTAssertEqual(game.title, "Name 60 in english")
        store.openGame(game)

        store.language = .portuguese
        await waitUntil { if case .names = store.sync.message { return true } else { return false } }
        XCTAssertEqual(store.selectedGame?.title, "Name 60 in english", "Any name is better than a number.")
        looked.append(true)
        await settle(store)

        XCTAssertEqual(store.selectedGame?.title, "Name 60 in brazilian")
        XCTAssertTrue(store.library.contains { $0.title == "Name 60 in brazilian" })
    }

    // MARK: Helpers

    private func makeStore(
        names: @escaping @Sendable (String) -> SteamAppNameResolving = { _ in FakeStoreNames() },
        log: DiagnosticLogging = NullDiagnosticLogger()
    ) -> AppStore {
        let clock = FakeClock()
        let session = SteamFamilySession(client: steam.client, now: { clock.now }, pause: { clock.advance(by: $0) })
        return AppStore(
            synchronizer: LibrarySynchronizer(session: session, steamDirectory: folder.url, makeResolver: { language, _ in names(language) }, now: { testNow }),
            backlogURL: directory.appendingPathComponent("backlog.json"),
            openURL: { _ in true },
            notificationSender: NullGameNotificationService(),
            diagnosticLogger: log,
            randomDouble: { 0 },
            initialLanguage: .english,
            persistState: false,
            now: { testNow }
        )
    }

    /// Waits for the login, for the reading that follows it and for the answers of Steam.
    private func settle(_ store: AppStore) async {
        await store.login?.value
        await store.completion?.value
    }
}
