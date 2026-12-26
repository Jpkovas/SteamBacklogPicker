import Foundation
import XCTest
@testable import SteamBacklogPickerMac

final class BacklogStoreTests: XCTestCase {
    private static let account = "76561198000000000"
    private static let otherAccount = "76561198000000001"
    private var directory: URL!
    private var file: URL { directory.appendingPathComponent("catalog/backlog.json") }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("SteamBacklogPickerBacklog-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testDecisionsSurviveARestartAndStayWithTheirAccount() throws {
        var store = BacklogStore(url: file)
        try store.setStatus(.playing, of: 10, in: Self.account)
        try store.setStatus(.completed, of: 20, in: Self.account)
        try store.setStatus(.none, of: 20, in: Self.account)
        try store.recordDraw(of: testGame(10, "  First  "), at: testNow, in: Self.account)
        try store.recordDraw(of: testGame(30, " "), at: testNow.addingTimeInterval(0.25), in: Self.account)
        try store.setAvoidRepeats(false, in: Self.otherAccount)

        let restored = BacklogStore(url: file)

        XCTAssertEqual(restored.account(Self.account), BacklogStore.Account(
            avoidRepeats: true,
            games: [10: .playing],
            draws: [
                BacklogDraw(appId: 30, title: "App 30", selectedAt: testNow.addingTimeInterval(0.25)),
                BacklogDraw(appId: 10, title: "First", selectedAt: testNow)
            ]
        ))
        XCTAssertEqual(restored.account(Self.otherAccount), BacklogStore.Account(avoidRepeats: false))
        XCTAssertEqual(restored.account(SteamAccount.local), BacklogStore.Account())
    }

    func testReadsTheFileOfTheOtherAppsAndSkipsWhateverIsDamaged() throws {
        try AppFiles.write(Data("""
        {
          "76561198000000000": {
            "AvoidRepeats": false,
            "Games": { "10": 1, "20": 5, "30": 0, "40": 9, "x": 1, "0": 1, "50": "1" },
            "History": [
              { "AppId": 10, "Title": "Seven places", "SelectedAt": "2026-12-20T15:00:00.1234567+00:00" },
              { "AppId": 20, "Title": "Offset", "SelectedAt": "2026-12-20T12:00:00-03:00" },
              { "AppId": 0, "Title": "No game", "SelectedAt": "2026-12-20T15:00:00Z" },
              { "AppId": 30, "SelectedAt": "2026-12-20T15:00:00Z" },
              { "AppId": 40, "Title": "No date", "SelectedAt": "yesterday" },
              "not a draw"
            ],
            "Extra": true
          },
          "local": { "AvoidRepeats": "no", "Games": [], "History": {} },
          "../../escape": { "AvoidRepeats": false },
          "123": { "AvoidRepeats": false }
        }
        """.utf8), to: file)

        let store = BacklogStore(url: file)
        let account = store.account(Self.account)

        XCTAssertFalse(account.avoidRepeats)
        XCTAssertEqual(account.games, [10: .wantToPlay, 20: .later])
        XCTAssertEqual(account.draws.map(\.title), ["Seven places", "Offset"])
        XCTAssertEqual(account.draws[0].selectedAt.timeIntervalSince(testNow), 0.1234567, accuracy: 0.000_01)
        XCTAssertEqual(account.draws[1].selectedAt, testNow)
        XCTAssertEqual(store.account(SteamAccount.local), BacklogStore.Account())
    }

    func testWritesTheFormatOfTheOtherApps() throws {
        var store = BacklogStore(url: file)
        try store.setStatus(.wantToPlay, of: 10, in: Self.account)
        try store.recordDraw(of: testGame(10, "Game"), at: testNow, in: Self.account)

        let written = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? NSDictionary

        XCTAssertEqual(written, [
            Self.account: [
                "AvoidRepeats": true,
                "Games": ["10": 1],
                "History": [["AppId": 10, "Title": "Game", "SelectedAt": "2026-12-20T15:00:00+00:00"] as [String: Any]]
            ] as [String: Any]
        ])
    }

    func testDamagedFileDoesNotPreventTheAppFromOpening() throws {
        for text in ["", "{", "[]", "null", String(repeating: "[", count: 100_000)] {
            try AppFiles.write(Data(text.utf8), to: file)
            XCTAssertEqual(BacklogStore(url: file).account(Self.account), BacklogStore.Account())
        }
    }

    func testDecisionIsNotKeptWhenItCouldNotBeSaved() throws {
        // A directory in the place of the file refuses every write.
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        try Data().write(to: file.appendingPathComponent("occupied"))
        var store = BacklogStore(url: file)

        XCTAssertThrowsError(try store.setStatus(.playing, of: 10, in: Self.account))

        XCTAssertEqual(store.account(Self.account), BacklogStore.Account())
    }

    func testOnlyTheMostRecentDrawsAreKept() throws {
        var store = BacklogStore()
        for index in 1...205 {
            try store.recordDraw(of: testGame(UInt32(index), "Game \(index)"), at: testNow, in: Self.account)
        }

        let draws = store.account(Self.account).draws

        XCTAssertEqual(draws.count, BacklogStore.drawLimit)
        XCTAssertEqual(draws.first?.appId, 205)
        XCTAssertEqual(draws.last?.appId, 6)
        try store.clearDraws(in: Self.account)
        XCTAssertTrue(store.account(Self.account).draws.isEmpty)
    }

    func testFirstSavedAccountInheritsTheDrawsOfOlderVersions() throws {
        let older = [BacklogDraw(appId: 10, title: "Before accounts", selectedAt: testNow)]
        var store = BacklogStore(url: file, unclaimedDraws: older)
        XCTAssertEqual(store.account(Self.account).draws, older)
        XCTAssertEqual(store.account(Self.otherAccount).draws, older)

        try store.setStatus(.playing, of: 20, in: Self.account)

        XCTAssertEqual(store.account(Self.account).draws, older)
        XCTAssertTrue(store.account(Self.otherAccount).draws.isEmpty)
        XCTAssertTrue(BacklogStore(url: file, unclaimedDraws: older).account(Self.otherAccount).draws.isEmpty, "They are handed over only once.")
    }

    func testUnknownAccountsAndGamesAreIgnored() throws {
        var store = BacklogStore(url: file)
        for id in ["", "76561197960265728", "765611979602657290000", "1e3", " 76561198000000000", "../local"] {
            try store.setStatus(.playing, of: 10, in: id)
            XCTAssertEqual(store.account(id), BacklogStore.Account(), id)
        }
        try store.setStatus(.playing, of: 0, in: Self.account)
        var external = testGame(10, "External")
        external = GameEntry(storefront: .unknown, steamAppId: nil, title: external.title, ownershipType: .unknown, installState: .unknown,
                             productCategory: .game, sizeOnDisk: nil, lastPlayed: nil, tags: [], deckCompatibility: .unknown)
        try store.recordDraw(of: external, at: testNow, in: Self.account)

        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }
}
