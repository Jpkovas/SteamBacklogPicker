import Foundation
@testable import SteamBacklogPickerMac

/// Cases that this app and the C# ones read, so a rule cannot change on one side only.
enum SharedCases {
    static func load<Cases: Decodable>(_ file: String) throws -> Cases {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Cases.self, from: Data(contentsOf: URL(fileURLWithPath: "tests/TestUtilities/SharedCases/\(file)")))
    }
}

/// A game in the words of the shared cases.
struct SharedFacts: Decodable {
    let id: UInt32?
    let title: String
    let owner: OwnershipType?
    let status: String?
    let minutes: Int?
    let recentMinutes: Int?
    let idleDays: Double?
    let installed: Bool?
    let size: Int64?
    let category: ProductCategory?
    let collections: [String]?
    let players: [Int]?
    let deck: SteamDeckCompatibility?
    let platforms: Set<SteamPlatform>?
    let genres: [Int]?
    let tags: [Int]?
    let reviews: Int?
    let reviewScore: Int?
    let metacritic: Int?
    let released: Date?
    let languages: [String]?
    let controller: ControllerSupport?
    let developer: String?

    func game(id: UInt32? = nil, now: Date) -> GameEntry {
        var game = testGame(
            id ?? self.id ?? 1, title, minutes: minutes, recentMinutes: recentMinutes, installed: installed ?? false, size: size,
            category: category ?? .game,
            metadata: GameMetadata(
                genreIds: genres ?? [], storeTagIds: tags ?? [], reviewPercentage: reviews, reviewScore: reviewScore,
                metacriticScore: metacritic, releaseDate: released, languages: languages ?? [],
                controllerSupport: controller ?? .unknown, developer: developer
            )
        )
        game.lastPlayed = idleDays.map { now.addingTimeInterval(-$0 * 86_400) }
        game.ownershipType = owner ?? .owned
        game.tags = collections ?? []
        game.storeCategoryIds = players ?? []
        game.deckCompatibility = deck ?? .unknown
        game.supportedPlatforms = platforms ?? []
        return game
    }
}
