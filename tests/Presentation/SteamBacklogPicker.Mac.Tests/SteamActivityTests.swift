import XCTest
@testable import SteamBacklogPickerMac

/// What the library learns from the activity that Steam keeps on disk.
final class SteamActivityTests: XCTestCase {
    private static let userId: UInt64 = 76_561_198_000_000_000
    private var steam: URL!

    override func setUpWithError() throws {
        steam = FileManager.default.temporaryDirectory
            .appendingPathComponent("SteamActivityTests-\(UUID().uuidString)", isDirectory: true)
        try write(#""LibraryFolders" { "0" { "path" "\#(steam.path)" } }"#, to: "steamapps/libraryfolders.vdf")
        try write(#""users" { "\#(Self.userId)" { "MostRecent" "1" } }"#, to: "config/loginusers.vdf")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: steam)
    }

    func testLoadLibraryReadsPlaytimeSessionsAndAchievements() throws {
        try writeActivity("""
            "10" { "name" "Played" "Playtime" "754" "Playtime2wks" "90" "LastPlayed" "\(timestamp(daysAgo: 2))" }
            "20" { "name" "Untouched" "is_owned" "1" }
            """)
        try writeAchievements(#"{"nVersion":2,"mapCache":[[10,{"appid":10,"unlocked":7,"total":20}],[20,{"unlocked":30,"total":12}],[99,{"unlocked":1,"total":1}]]}"#)

        let games = try loadGames()

        XCTAssertEqual(Set(games.keys), [10, 20])
        XCTAssertEqual(games[10]?.playtimeMinutes, 754)
        XCTAssertEqual(games[10]?.recentPlaytimeMinutes, 90)
        XCTAssertEqual(games[10]?.lastPlayed, testNow.addingTimeInterval(-2 * 86_400))
        XCTAssertEqual(games[10]?.achievements, AchievementProgress(unlocked: 7, total: 20))
        XCTAssertEqual(games[20]?.playtimeMinutes, 0)
        XCTAssertNil(games[20]?.lastPlayed)
        XCTAssertEqual(games[20]?.achievements, AchievementProgress(unlocked: 12, total: 12))
        XCTAssertEqual(games[20]?.ownershipType, .owned)
    }

    func testLoadLibraryKeepsPlaytimeUnknownWhenTheAccountHasNoActivityAtAll() throws {
        try writeActivity(#""10" { "name" "First" } "20" { "name" "Second" "LastPlayed" "0" "Playtime" "0" }"#)

        let games = try loadGames()

        XCTAssertEqual(games.count, 2)
        XCTAssertNil(games[10]?.playtimeMinutes)
        XCTAssertEqual(games[20]?.playtimeMinutes, 0)
    }

    func testLoadLibraryTreatsTheUnknownDateMarkerAsPlayedWithoutDate() throws {
        try writeActivity(#"""
            "10" { "Playtime" "42" "LastPlayed" "86400" }
            "20" { "LastPlayed" "86400" }
            "30" { "name" "Untouched" }
            """#)
        try writeManifest(20, #""LastPlayed" "86400" "UserConfig" { "LastPlayed" "0" }"#)

        let games = try loadGames()

        XCTAssertEqual(games[10]?.playtimeMinutes, 42)
        XCTAssertNil(games[10]?.lastPlayed)
        XCTAssertNil(games[20]?.playtimeMinutes)
        XCTAssertNil(games[20]?.lastPlayed)
        XCTAssertEqual(games[30]?.playtimeMinutes, 0)
    }

    func testLoadLibraryIgnoresAStaleTwoWeekCounter() throws {
        try writeActivity("""
            "10" { "Playtime" "600" "Playtime2wks" "120" "LastPlayed" "\(timestamp(daysAgo: 15))" }
            "20" { "Playtime" "600" "Playtime2wks" "120" "LastPlayed" "\(timestamp(daysAgo: 14))" }
            """)

        let games = try loadGames()

        XCTAssertNil(games[10]?.recentPlaytimeMinutes)
        XCTAssertEqual(games[20]?.recentPlaytimeMinutes, 120)
    }

    func testLoadLibraryDiscardsImpossibleActivityValues() throws {
        try writeActivity(#"""
            "10" { "LastPlayed" "-5" "Playtime" "-30" }
            "20" { "LastPlayed" "99999999999999999" "Playtime" "99999999999999999" }
            "30" { "LastPlayed" "soon" "Playtime" "a lot" }
            "40" { "Playtime" "50" }
            """#)

        let games = try loadGames()

        XCTAssertEqual([10, 20, 30, 40].map { games[$0]?.playtimeMinutes }, [0, 0, 0, 50])
        XCTAssertNil(games[10]?.lastPlayed)
        XCTAssertNil(games[20]?.lastPlayed)
    }

    func testLoadLibraryFindsPlayedAppsOutsideTheLargestAppsNode() throws {
        let settings = (100..<120).map { #""\#($0)" { "name" "Configured \#($0)" }"# }.joined(separator: "\n")
        try write("""
            "UserLocalConfigStore" {
                "Software" { "Valve" { "Steam" { "apps" {
                    "7" { "Playtime" "30" "LastPlayed" "1700000000" }
                    "8" { "Playtime" "0" }
                    "105" { "Playtime" "5" }
                } } } }
                "apps" { \(settings) }
            }
            """, to: "userdata/\(Self.userId)/config/localconfig.vdf")

        let games = try loadGames()

        XCTAssertEqual(games.count, 21)
        XCTAssertEqual(games[7]?.playtimeMinutes, 30)
        XCTAssertEqual(games[105]?.playtimeMinutes, 5)
        XCTAssertEqual(games[105]?.title, "Configured 105")
        XCTAssertEqual(games[106]?.playtimeMinutes, 0)
        XCTAssertNil(games[8], "A record without a single minute is not evidence that the game belongs to the library.")
    }

    func testLoadLibraryMergesBothFoldersOfTheAccount() throws {
        try writeActivity(#""10" { "Playtime" "100" "LastPlayed" "1700000000" }"#)
        try writeActivity(#""10" { "Playtime" "40" "LastPlayed" "1750000000" } "20" { "Playtime" "7" }"#, user: Self.userId & 0xFFFF_FFFF)

        let games = try loadGames()

        XCTAssertEqual(games[10]?.playtimeMinutes, 100)
        XCTAssertEqual(games[10]?.lastPlayed, Date(timeIntervalSince1970: 1_750_000_000))
        XCTAssertEqual(games[20]?.playtimeMinutes, 7)
    }

    func testLoadLibraryTakesTheNewestSessionOfManifestAndProfile() throws {
        try writeActivity(#""10" { "LastPlayed" "1700000000" } "20" { "LastPlayed" "1700000000" } "30" { "LastPlayed" "1700000000" }"#)
        try writeManifest(10, #""LastPlayed" "1710000000""#)
        try writeManifest(20, #""LastPlayed" "0" "UserConfig" { "LastPlayed" "1720000000" }"#)
        try writeManifest(30, #""LastPlayed" "1690000000""#)

        let games = try loadGames()

        XCTAssertEqual(games[10]?.lastPlayed, Date(timeIntervalSince1970: 1_710_000_000))
        XCTAssertEqual(games[20]?.lastPlayed, Date(timeIntervalSince1970: 1_720_000_000))
        XCTAssertEqual(games[30]?.lastPlayed, Date(timeIntervalSince1970: 1_700_000_000))
    }

    func testLoadLibraryDescribesInstalledGamesOutsideTheProfile() throws {
        try writeActivity(#""10" { "Playtime" "5" }"#)
        try writeManifest(20, "")
        try AppInfoFixtureFactory.makeAppInfoFixture(entries: [
            AppInfoFixtureEntry(appId: 10, name: "Mine", type: "game"),
            AppInfoFixtureEntry(appId: 20, name: "From someone else", type: "game", common: [
                ("genres", .list([3])), ("review_percentage", .number(91)), ("review_score", .number(8))
            ])
        ]).write(to: makeURL("appcache/appinfo.vdf"))

        for hasAccount in [true, false] {
            if !hasAccount { try FileManager.default.removeItem(at: makeURL("config/loginusers.vdf")) }
            let game = try loadGames()[20]

            XCTAssertEqual(game?.title, "From someone else")
            XCTAssertEqual(game?.metadata, GameMetadata(genreIds: [3], reviewPercentage: 91, reviewScore: 8))
            XCTAssertNil(game?.playtimeMinutes)
            XCTAssertEqual(game?.ownershipType, .unknown)
        }
    }

    func testLoadLibrarySurvivesUnexpectedAchievementFiles() throws {
        try writeActivity(#""10" { "Playtime" "5" }"#)
        for json in [
            "[]",
            #"{"mapCache":{}}"#,
            #"{"mapCache":[1,"x",[10],[10,3],["10",{"total":1,"unlocked":1}],[10,{"total":0,"unlocked":0}],[10,{"total":"9","unlocked":1}]]}"#,
            #"{"mapCache":[[10,{"total":true,"unlocked":true}],[10,{"total":9,"unlocked":-1}],[10,{"total":9}],[-10,{"total":9,"unlocked":1}]]}"#,
            #"{"mapCache":[[10,{"total":9"#
        ] {
            try writeAchievements(json)
            let game = try loadGames()[10]

            XCTAssertNil(game?.achievements, json)
            XCTAssertEqual(game?.playtimeMinutes, 5, json)
        }
    }

    func testLoadLibraryFindsPicturesInVersionFolders() throws {
        try writeActivity(#""10" { "Playtime" "5" }"#)
        let cache = "appcache/librarycache/10"
        for path in ["library_600x900.jpg", "old/library_header.jpg", "new/library_header.jpg", "new/library_hero.jpg"] {
            try write("", to: "\(cache)/\(path)")
        }
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000)], ofItemAtPath: makeURL("\(cache)/old").path)

        let local = try loadGames()[10]?.coverURLs.filter(\.isFileURL).map { $0.pathComponents.suffix(2).joined(separator: "/") }

        XCTAssertEqual(local, ["new/library_header.jpg", "old/library_header.jpg", "new/library_hero.jpg", "10/library_600x900.jpg"])
    }

    private func loadGames() throws -> [UInt32: GameEntry] {
        let games = try SteamLibraryService(steamDirectory: steam, appNameResolver: NoNames(), now: { testNow }).loadLibrary()
        return Dictionary(uniqueKeysWithValues: games.compactMap { game in game.steamAppId.map { ($0, game) } })
    }

    private func timestamp(daysAgo days: Int) -> Int {
        Int(testNow.timeIntervalSince1970) - days * 86_400
    }

    private func writeActivity(_ apps: String, user: UInt64 = userId) throws {
        try write(#""UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "apps" { \#(apps) } } } } }"#,
                  to: "userdata/\(user)/config/localconfig.vdf")
    }

    private func writeAchievements(_ json: String) throws {
        try write(json, to: "userdata/\(Self.userId)/config/librarycache/achievement_progress.json")
    }

    private func writeManifest(_ appId: Int, _ content: String) throws {
        try write(#""AppState" { "appid" "\#(appId)" "name" "Installed \#(appId)" "StateFlags" "4" \#(content) }"#,
                  to: "steamapps/appmanifest_\(appId).acf")
    }

    private func write(_ content: String, to path: String) throws {
        try content.write(to: makeURL(path), atomically: true, encoding: .utf8)
    }

    private func makeURL(_ path: String) throws -> URL {
        let url = steam.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return url
    }
}

private struct NoNames: SteamAppNameResolving {
    func describeApps(_ appIds: Set<UInt32>) -> [UInt32: SteamAppDescription] { [:] }
}
