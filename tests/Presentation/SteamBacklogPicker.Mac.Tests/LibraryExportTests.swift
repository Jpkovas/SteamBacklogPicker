import Foundation
import XCTest
@testable import SteamBacklogPickerMac

final class LibraryExportTests: XCTestCase {
    func testExportMatchesTheContractOfTheOtherApps() throws {
        let shared = try SharedExport.load()
        let exporter = LibraryExporter(
            games: try shared.games.map { try $0.entry() },
            account: shared.account,
            exportedAt: shared.exportedAt,
            statuses: Dictionary(uniqueKeysWithValues: try shared.games.map { game in
                (game.appId, try XCTUnwrap(BacklogStatus.allCases.first { $0.name == game.status }))
            })
        )

        let csv = String(decoding: exporter.data(as: .csv), as: UTF8.self)
        let json = exporter.data(as: .json)

        XCTAssertEqual(csv, shared.csv.map { $0 + "\r\n" }.joined())
        let expected = try SharedExport.document()
        XCTAssertEqual(try JSONSerialization.jsonObject(with: json) as? NSDictionary, expected)
        XCTAssertGreaterThan(expected.count, 0)
    }

    func testExportKeepsThePropertiesInTheOrderOfTheOtherApps() throws {
        let shared = try SharedExport.load()
        let exporter = LibraryExporter(games: [try shared.games[0].entry()], account: "", exportedAt: shared.exportedAt)
        let text = String(decoding: exporter.data(as: .json), as: UTF8.self)

        func properties(of text: String) -> [String] {
            text.split(separator: "\"").enumerated().filter { $0.offset % 2 == 1 }.map { String($0.element) }
        }
        let names = properties(of: text).filter { Self.properties.contains($0) }

        XCTAssertEqual(names, Self.properties)
        XCTAssertTrue(text.contains("\"account\": \"local\""), "A blank account is the profile of this computer.")
    }

    func testLegacySharedStateExportsAsAvailable() {
        var game = testGame(30, "Legacy share")
        game.installState = InstallState(rawValue: "shared")!

        let csv = String(decoding: LibraryExporter(games: [game], account: "local", exportedAt: testNow).data(as: .csv), as: UTF8.self)

        XCTAssertTrue(csv.contains("30,Steam,30,Legacy share,Owned,Available,Game,None,"))
    }

    func testSuggestedFileNameUsesTheLocalTimeAndTheExtension() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: -3 * 3_600)!

        XCTAssertEqual(LibraryExporter.suggestedFileName(for: .csv, at: testNow, calendar: calendar), "steam-library-20261220-120000.csv")
        XCTAssertEqual(LibraryExporter.suggestedFileName(for: .json, at: testNow, calendar: calendar), "steam-library-20261220-120000.json")
    }

    private static let properties = [
        "schemaVersion", "exportedAt", "account", "gameCount", "ownedCount", "familySharedCount", "installedCount", "games",
        "steamAppId", "store", "storeId", "title", "ownership", "installState", "category", "backlogStatus", "sizeOnDiskBytes",
        "lastPlayedUtc", "deckCompatibility", "platforms", "collections", "storeCategoryIds", "playtimeMinutes",
        "playtimeTwoWeeksMinutes", "achievementsUnlocked", "achievementsTotal", "genres", "tags", "reviewPercentage",
        "metacriticScore", "releaseDate", "developer", "controllerSupport", "languages"
    ]
}

/// The contract that the Windows and Linux apps also have to satisfy.
private struct SharedExport: Decodable {
    struct Game: Decodable {
        let appId: UInt32
        let title: String
        let ownership: String
        let installState: String
        let category: String
        let status: String
        let size: Int64?
        let lastPlayed: String?
        let collections: [String]?
        let storeCategories: [Int]?
        let deck: String?
        let platforms: [String]?
        let minutes: Int?
        let recentMinutes: Int?
        let unlocked: Int?
        let total: Int?
        let genres: [Int]?
        let tags: [Int]?
        let reviews: Int?
        let metacritic: Int?
        let released: String?
        let developer: String?
        let controller: String?
        let languages: [String]?

        func entry() throws -> GameEntry {
            GameEntry(
                storefront: .steam,
                steamAppId: appId,
                title: title,
                ownershipType: try XCTUnwrap(OwnershipType(rawValue: Self.caseName(ownership))),
                installState: try XCTUnwrap(InstallState(rawValue: Self.caseName(installState))),
                productCategory: try XCTUnwrap(ProductCategory(rawValue: category == "DLC" ? "dlc" : Self.caseName(category))),
                sizeOnDisk: size,
                lastPlayed: try lastPlayed.map { try XCTUnwrap(Timestamp.date($0)) },
                tags: collections ?? [],
                storeCategoryIds: storeCategories ?? [],
                deckCompatibility: try XCTUnwrap(SteamDeckCompatibility(rawValue: Self.caseName(deck ?? "Unknown"))),
                supportedPlatforms: Set(try (platforms ?? []).map { try XCTUnwrap(SteamPlatform(rawValue: Self.caseName($0))) }),
                playtimeMinutes: minutes,
                recentPlaytimeMinutes: recentMinutes,
                achievements: unlocked.map { AchievementProgress(unlocked: $0, total: total ?? 0) },
                metadata: GameMetadata(
                    genreIds: genres ?? [],
                    storeTagIds: tags ?? [],
                    reviewPercentage: reviews,
                    metacriticScore: metacritic,
                    releaseDate: try released.map { try XCTUnwrap(Timestamp.date($0 + "T00:00:00Z")) },
                    languages: languages ?? [],
                    controllerSupport: try XCTUnwrap(ControllerSupport(rawValue: Self.caseName(controller ?? "Unknown"))),
                    developer: developer
                )
            )
        }

        private static func caseName(_ name: String) -> String {
            name.prefix(1).lowercased() + name.dropFirst()
        }
    }

    let account: String
    let exportedAt: Date
    let games: [Game]
    let csv: [String]

    private static let file = URL(fileURLWithPath: "tests/TestUtilities/SharedCases/library-export.json")

    static func load() throws -> SharedExport {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SharedExport.self, from: Data(contentsOf: file))
    }

    static func document() throws -> NSDictionary {
        let root = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
        return try XCTUnwrap(root?["json"] as? NSDictionary)
    }
}
