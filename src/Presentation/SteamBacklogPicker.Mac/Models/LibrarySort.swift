import Foundation

/// The orders of the library page. The raw value completes the name of the matching text.
enum LibrarySort: String, Codable, CaseIterable, Identifiable {
    case title = "Title"
    case mostPlayed = "MostPlayed"
    case leastPlayed = "LeastPlayed"
    case recentlyPlayed = "RecentlyPlayed"
    case longestUntouched = "LongestUntouched"
    case bestReviewed = "BestReviewed"
    case newestRelease = "NewestRelease"
    case largestInstall = "LargestInstall"

    var id: String { rawValue }

    /// Expects games in the order of the library, by title, which also breaks every tie.
    /// Games without the sorted value always go last, whatever the direction.
    func sorted(_ games: [GameEntry]) -> [GameEntry] {
        guard self != .title else { return games }
        let ranks = games.map { rank($0) ?? -Double.infinity }
        let order = games.indices.sorted { left, right in
            ranks[left] == ranks[right] ? left < right : ranks[left] > ranks[right]
        }
        return order.map { games[$0] }
    }

    /// The highest comes first.
    private func rank(_ game: GameEntry) -> Double? {
        switch self {
        case .title:
            return nil
        case .mostPlayed:
            return game.playtimeMinutes.map(Double.init)
        case .leastPlayed:
            return game.playtimeMinutes.map { -Double($0) }
        case .recentlyPlayed:
            return game.lastPlayed?.timeIntervalSince1970
        case .longestUntouched:
            return game.lastPlayed.map { -$0.timeIntervalSince1970 }
        case .bestReviewed:
            // Steam's own scale accounts for how many reviews exist, so the percentage only breaks its ties.
            let metadata = game.metadata
            guard metadata.reviewScore != nil || metadata.reviewPercentage != nil else { return nil }
            return Double(metadata.reviewScore ?? -1) * 1_000 + Double(metadata.reviewPercentage ?? -1)
        case .newestRelease:
            return game.metadata.releaseDate?.timeIntervalSince1970
        case .largestInstall:
            return game.sizeOnDisk.flatMap { $0 > 0 ? Double($0) : nil }
        }
    }
}
