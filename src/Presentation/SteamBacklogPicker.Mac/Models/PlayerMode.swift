import Foundation

/// Who is playing tonight. The raw value completes the name of the matching text.
enum PlayerMode: String, Codable, CaseIterable, Identifiable {
    case any = "Any"
    case singlePlayer = "SinglePlayer"
    case localMultiplayer = "LocalMultiplayer"
    case onlineMultiplayer = "OnlineMultiplayer"
    case cooperative = "Cooperative"

    // Steam store category identifiers.
    private static let alone = 2
    private static let together = 1
    /// Shared screen, and its versus and cooperative kinds.
    private static let sameSofa: Set<Int> = [24, 37, 39]
    /// Massive, cross-platform, versus and cooperative.
    private static let online: Set<Int> = [20, 27, 36, 38]
    /// Any kind, online, shared screen and local network.
    private static let helping: Set<Int> = [9, 38, 39, 48]

    var id: String { rawValue }

    func isSupported(by game: GameEntry) -> Bool {
        let categories = game.storeCategoryIds
        switch self {
        case .any:
            return true
        case .singlePlayer:
            return categories.contains(Self.alone)
        case .localMultiplayer:
            return categories.contains(where: Self.sameSofa.contains)
        case .onlineMultiplayer:
            // Older store pages only say "Multi-player". Count those as online unless they are couch games.
            return categories.contains(where: Self.online.contains)
                || (categories.contains(Self.together) && !PlayerMode.localMultiplayer.isSupported(by: game))
        case .cooperative:
            return categories.contains(where: Self.helping.contains)
        }
    }
}
