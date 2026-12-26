import Foundation

enum Storefront: String, Codable, CaseIterable {
    case unknown
    case steam
}

enum OwnershipType: String, Codable {
    case unknown
    case owned
    case familyShared
}

enum InstallState: String, Codable {
    case unknown
    case installed
    case available
    @available(*, deprecated, message: "Use ownershipType for family sharing; installation is independent.")
    case shared
}

enum ProductCategory: String, Codable, CaseIterable, Identifiable {
    case unknown
    case game
    case soundtrack
    case software
    case tool
    case video
    case dlc
    case other

    var id: String { rawValue }
}

enum SteamDeckCompatibility: String, Codable {
    case unknown
    case verified
    case playable
    case unsupported
}

enum SteamPlatform: String, Codable, CaseIterable {
    case windows
    case macOS
    case linux
}

struct GameEntry: Codable, Identifiable, Equatable {
    let storefront: Storefront
    let steamAppId: UInt32?
    var title: String
    var ownershipType: OwnershipType
    var installState: InstallState
    var productCategory: ProductCategory
    var sizeOnDisk: Int64?
    var lastPlayed: Date?
    var tags: [String]
    var storeCategoryIds: [Int] = []
    var deckCompatibility: SteamDeckCompatibility
    var supportedPlatforms: Set<SteamPlatform> = []
    var coverURL: URL?
    var coverURLs: [URL] = []
    /// Lifetime minutes. Nil means "no record", while zero means "never opened".
    var playtimeMinutes: Int?
    /// Minutes in Steam's rolling two-week window.
    var recentPlaytimeMinutes: Int?
    var achievements: AchievementProgress?
    var metadata = GameMetadata()

    var id: String {
        switch storefront {
        case .steam:
            return "steam:\(steamAppId.map(String.init) ?? "unknown")"
        case .unknown:
            return "unknown:\(title.lowercased())"
        }
    }

    static var empty: GameEntry {
        GameEntry(
            storefront: .unknown,
            steamAppId: nil,
            title: "",
            ownershipType: .unknown,
            installState: .unknown,
            productCategory: .game,
            sizeOnDisk: nil,
            lastPlayed: nil,
            tags: [],
            storeCategoryIds: [],
            deckCompatibility: .unknown,
            supportedPlatforms: [],
            coverURL: nil,
            coverURLs: []
        )
    }

    /// An app that the account may play and that is not on this computer. The store or the family still has to describe it.
    static func available(_ appId: UInt32, playtimeMinutes: Int?) -> GameEntry {
        GameEntry(
            storefront: .steam,
            steamAppId: appId,
            title: "App \(appId)",
            ownershipType: .unknown,
            installState: .available,
            productCategory: .unknown,
            sizeOnDisk: nil,
            lastPlayed: nil,
            tags: [],
            deckCompatibility: .unknown,
            coverURL: nil,
            playtimeMinutes: playtimeMinutes
        )
    }

    var artworkURLs: [URL] {
        if !coverURLs.isEmpty {
            return coverURLs
        }

        return coverURL.map { [$0] } ?? []
    }
}

/// Where the picture of a game can come from, in order.
struct GamePictures: Equatable, Sendable {
    var urls: [URL] = []
    /// Without the network, only what is already on this computer shows up.
    var isNetworkAllowed = true
}

extension ProductCategory {
    /// The kinds of app that Steam's files, store and services name, each in its own spelling. Nil when Steam did not tell.
    static func fromSteamType(_ value: String?) -> ProductCategory? {
        switch value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case nil, "", "unknown", "invalid":
            return nil
        case "game":
            return .game
        case "music", "musicalbum", "audio", "soundtrack":
            return .soundtrack
        case "application", "software":
            return .software
        case "tool":
            return .tool
        case "video", "movie", "series", "tv", "episode":
            return .video
        case "dlc":
            return .dlc
        default:
            return .other
        }
    }
}
