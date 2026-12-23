import XCTest
@testable import SteamBacklogPickerMac

/// The files of this computer first, then what only Steam can tell.
final class LibrarySynchronizerTests: XCTestCase {
    private let steam = FakeSteam()
    private let clock = FakeClock()
    private let lastLibraries = AccountFiles<[GameEntry]>(directory: nil)
    private var folder: SteamFolder!
    private var names = FakeStoreNames()

    override func setUpWithError() throws {
        folder = try SteamFolder()
        try folder.writeManifest(10)
        try folder.writeActivity(#"""
            "10" { "name" "Installed 10" "AppType" "game" "Playtime" "90" }
            "20" { "name" "Bought" "AppType" "game" "is_owned" "1" "Playtime" "5" }
            """#)
        steam.on(.familyApps, .apps([
            .init(id: 10, name: "Installed 10", owners: [FakeSteam.me]),
            .init(id: 30, name: "Borrowed", owners: [FakeSteam.relative]),
            .init(id: 40, type: nil, owners: [FakeSteam.relative])
        ]))
    }

    override func tearDown() {
        folder.remove()
    }

    func testLastLibraryIsKeptForWhenSteamIsAway() async throws {
        let synchronizer = makeSynchronizer()
        let before = try await synchronizer.readLocal(language: "english")
        XCTAssertEqual(before.games.map(\.title), ["Bought", "Installed 10"])
        XCTAssertEqual(before.profile, FakeSteam.me)
        try loseGames()

        let after = try await synchronizer.readLocal(language: "english")

        XCTAssertEqual(after.games.map(\.title), ["Bought", "Installed 10"])
        XCTAssertEqual(Set(after.games.map(\.installState)), [.unknown])
        XCTAssertEqual(Set(after.games.map(\.ownershipType)), [.unknown])
        XCTAssertEqual(after.games.last?.playtimeMinutes, 90)
    }

    func testLastLibraryTakesTheNamesThatCameAfterIt() async throws {
        try folder.writeActivity(#""50" { "Playtime" "5" } "60" { "Playtime" "5" }"#)
        let first = try await makeSynchronizer().readLocal(language: "english")
        XCTAssertEqual(first.games.map(\.title), ["App 50", "App 60", "Installed 10"])
        try loseGames()
        names = FakeStoreNames(
            remembering: { $0 == 50 ? SteamAppDescription(name: "Remembered", type: "software") : nil },
            knowing: { $0 == 60 ? SteamAppDescription(name: "Told Later", type: "game") : nil }
        )
        let synchronizer = makeSynchronizer()

        let library = try await synchronizer.readLocal(language: "english")
        let updates = await self.updates(of: synchronizer, from: library)

        XCTAssertEqual(library.games.map(\.title), ["App 60", "Installed 10", "Remembered"])
        XCTAssertEqual(library.games.last?.productCategory, .software)
        XCTAssertEqual(updates.last(where: \.isLibrary)?.summary, "Installed 10, Remembered, Told Later")
    }

    func testConnectionOfSomeoneElseSeesOnlyTheInstalledGames() async throws {
        steam.on(.pollLogin, .approval(of: FakeSteam.relative))
        let synchronizer = makeSynchronizer()
        _ = try await synchronizer.session.connect { _ in }

        let library = try await synchronizer.readLocal(language: "english")

        XCTAssertEqual(library.account, FakeSteam.relative)
        XCTAssertEqual(library.profile, FakeSteam.me)
        XCTAssertEqual(library.games.map(\.title), ["Installed 10"])
        XCTAssertNil(library.games.first?.playtimeMinutes)
        XCTAssertEqual(lastLibraries.read(FakeSteam.me)?.content.count, 2, "The profile keeps its own library.")
    }

    func testFamilyComesFirstAndThenTheMissingNames() async throws {
        names = FakeStoreNames(knowing: { $0 == 40 ? SteamAppDescription(name: "Named by the Store", type: "music") : nil })
        let synchronizer = makeSynchronizer()
        _ = try await synchronizer.session.connect { _ in }

        let updates = await self.updates(of: synchronizer)

        XCTAssertEqual(updates.map(\.summary), [
            "App 40, Borrowed, Bought, Installed 10", "names 0 of 1", "Borrowed, Bought, Installed 10, Named by the Store", "finished"
        ])
        XCTAssertEqual(names.asked.all, [[40]])
        let games = Dictionary(uniqueKeysWithValues: (updates.last(where: \.isLibrary)?.games ?? []).map { ($0.steamAppId ?? 0, $0) })
        XCTAssertEqual(games.mapValues(\.ownershipType), [10: .owned, 20: .owned, 30: .familyShared, 40: .familyShared])
        XCTAssertEqual(games[30]?.playtimeMinutes, 0, "This profile records what it opened, so silence means never.")
        XCTAssertEqual(games[40]?.productCategory, .soundtrack)
        XCTAssertFalse(games[30]?.coverURLs.isEmpty ?? true)
    }

    func testStoreDataThatSteamKeepsHereDescribesTheGamesOfTheFamily() async throws {
        try AppInfoFixtureFactory.makeAppInfoFixture(entries: [
            AppInfoFixtureEntry(appId: 40, name: "Named by the Files", type: "game", common: [("genres", .list([3])), ("review_percentage", .number(91))])
        ]).write(to: folder.makeURL("appcache/appinfo.vdf"))
        let synchronizer = makeSynchronizer()
        _ = try await synchronizer.session.connect { _ in }

        let updates = await self.updates(of: synchronizer)

        let game = updates.last(where: \.isLibrary)?.games.first { $0.steamAppId == 40 }
        XCTAssertEqual(game?.title, "Named by the Files")
        XCTAssertEqual(game?.metadata.genreIds, [3])
        XCTAssertEqual(game?.metadata.reviewPercentage, 91)
        XCTAssertTrue(names.asked.all.isEmpty)
    }

    func testWithoutTheNetworkOnlyEarlierAnswersHelp() async throws {
        try folder.writeActivity(#""50" { "Playtime" "5" }"#)
        names = FakeStoreNames(remembering: { $0 == 50 ? SteamAppDescription(name: "Remembered", type: "game") : nil })
        let synchronizer = makeSynchronizer()
        var library = try await synchronizer.readLocal(language: "english")
        XCTAssertTrue(library.games.contains { $0.title == "Remembered" })
        for index in library.games.indices where library.games[index].steamAppId == 50 {
            library.games[index].title = "Lembrado"
        }

        let updates = await self.updates(of: synchronizer, from: library, online: false)

        XCTAssertEqual(updates.map(\.summary), ["Installed 10, Lembrado", "Installed 10, Remembered", "finished"], "The language changed in between.")
        XCTAssertTrue(names.asked.all.isEmpty)
        XCTAssertTrue(steam.questions(.familyGroup).isEmpty)
    }

    func testProblemWithTheFamilyIsToldAtTheEnd() async throws {
        steam.on(.familyGroup, .silence)
        let synchronizer = makeSynchronizer()
        _ = try await synchronizer.session.connect { _ in }

        let updates = await self.updates(of: synchronizer)

        XCTAssertEqual(updates.map(\.summary), ["Bought, Installed 10", "finished FamilyUnavailable"])
    }

    func testEveryAnswerAboutTheFamilyReplacesTheLastOne() async throws {
        let synchronizer = makeSynchronizer()
        _ = try await synchronizer.session.connect { _ in }
        _ = await self.updates(of: synchronizer)
        let files = try await synchronizer.readLocal(language: "english")

        let known = await synchronizer.addLastKnownFamily(to: files, language: "english")
        XCTAssertEqual(known.games.map(\.title), ["App 40", "Borrowed", "Bought", "Installed 10"])
        XCTAssertEqual(steam.questions(.familyGroup).count, 1, "What is already known needs no question.")

        steam.on(.familyGroup, .noFamily)
        let updates = await self.updates(of: synchronizer, from: files)
        XCTAssertEqual(updates.last(where: \.isLibrary)?.summary, "Bought, Installed 10", "The account left its family.")
    }

    func testNamesThatNobodyAnsweredAreToldAtTheEnd() async throws {
        names = FakeStoreNames(isReachable: false)
        let synchronizer = makeSynchronizer()
        _ = try await synchronizer.session.connect { _ in }

        let updates = await self.updates(of: synchronizer)
        XCTAssertEqual(updates.map(\.summary), ["App 40, Borrowed, Bought, Installed 10", "names 0 of 1", "finished NamesUnavailable"])

        steam.on(.familyGroup, .silence)
        steam.on(.pollLogin, .approval(of: FakeSteam.relative))
        _ = try await synchronizer.session.connect { _ in }
        let both = await self.updates(of: synchronizer)
        XCTAssertEqual(both.last?.summary, "finished FamilyUnavailable", "The family matters more than a few names.")
    }

    func testManyNamesComeInGroups() async throws {
        try folder.writeActivity((1000..<1450).map { #""\#($0)" { "Playtime" "5" }"# }.joined(separator: " "))
        names = FakeStoreNames(knowing: { SteamAppDescription(name: "Name \($0)", type: "game") })

        let updates = await self.updates(of: makeSynchronizer())

        // The type of the installed game is missing too, and it goes first.
        XCTAssertEqual(updates.map(\.summary).filter { $0.hasPrefix("names") }, ["names 0 of 451", "names 200 of 451", "names 400 of 451"])
        XCTAssertEqual(names.asked.all.map(\.count), [200, 200, 51])
        XCTAssertEqual(names.asked.all.first?.contains(10), true)
        XCTAssertEqual(updates.last(where: \.isLibrary)?.games.filter { $0.title.hasPrefix("App ") }.count, 0)
    }

    func testNobodyInsistsWhenSteamIsAway() async throws {
        try folder.writeActivity((1000..<1450).map { #""\#($0)" { "Playtime" "5" }"# }.joined(separator: " "))
        names = FakeStoreNames(isReachable: false)

        let updates = await self.updates(of: makeSynchronizer())

        XCTAssertEqual(names.asked.all.map(\.count), [200], "The other groups would wait for the same silence.")
        XCTAssertEqual(updates.last?.summary, "finished NamesUnavailable")
    }

    func testNobodyIsAskedForAReaderWhoLeft() async throws {
        try folder.writeActivity((1000..<1450).map { #""\#($0)" { "Playtime" "5" }"# }.joined(separator: " "))
        let left = expectation(description: "The reader left.")
        let asked = Collected<Bool>()
        let synchronizer = LibrarySynchronizer(steamDirectory: folder.url, lastLibraries: lastLibraries, makeResolver: { _, isCancelled in
            FakeStoreNames(knowing: {
                // Holds the first group until the reader is gone, as a slow network would.
                let end = Date().addingTimeInterval(5)
                while !isCancelled(), Date() < end { usleep(1_000) }
                asked.append(isCancelled())
                return SteamAppDescription(name: "Name \($0)", type: "game")
            })
        })
        let library = try await synchronizer.readLocal(language: "english")

        let reader = Task {
            for await update in synchronizer.complete(library, language: "english", online: true) {
                if case .names = update { break }
            }
            left.fulfill()
        }
        await fulfillment(of: [left], timeout: 10)
        await reader.value
        try await Task.sleep(nanoseconds: 200_000_000)

        XCTAssertLessThanOrEqual(asked.all.count, 200, "Only the group that was already on its way.")
        XCTAssertFalse(asked.all.contains(false))
    }

    // MARK: Helpers

    /// Steam still knows who plays here, but its games are gone.
    private func loseGames() throws {
        folder.remove()
        try folder.write(#""users" { "\#(SteamFolder.user)" { "MostRecent" "1" } }"#, to: "config/loginusers.vdf")
    }

    private func makeSynchronizer() -> LibrarySynchronizer {
        let clock = clock
        let names = names
        return LibrarySynchronizer(
            session: SteamFamilySession(client: steam.client, now: { clock.now }, pause: { clock.advance(by: $0) }),
            steamDirectory: folder.url,
            lastLibraries: lastLibraries,
            makeResolver: { _, _ in names },
            now: { clock.now }
        )
    }

    private func updates(of synchronizer: LibrarySynchronizer, from library: LibrarySnapshot? = nil, online: Bool = true) async -> [LibrarySynchronizer.Update] {
        var updates: [LibrarySynchronizer.Update] = []
        do {
            let known: LibrarySnapshot
            if let library {
                known = library
            } else {
                known = try await synchronizer.readLocal(language: "english")
            }
            for await update in synchronizer.complete(known, language: "english", online: online) {
                updates.append(update)
            }
        } catch {
            XCTFail("\(error)")
        }
        return updates
    }
}

private extension LibrarySynchronizer.Update {
    var games: [GameEntry] {
        if case let .library(library, _) = self { return library.games } else { return [] }
    }

    var isLibrary: Bool { !games.isEmpty }

    var summary: String {
        switch self {
        case let .library(library, _):
            return library.games.map(\.title).joined(separator: ", ")
        case let .names(done, total):
            return "names \(done) of \(total)"
        case let .finished(problem):
            return ["finished", problem?.rawValue].compactMap { $0 }.joined(separator: " ")
        }
    }
}
