import Foundation

/// A genre or a community tag of the store.
enum StoreTerm: Hashable, Codable, RawRepresentable {
    case any
    case genre(Int)
    case tag(Int)

    /// How many games carry each genre and tag.
    static func count(in games: [GameEntry]) -> [StoreTerm: Int] {
        var counts: [StoreTerm: Int] = [:]
        for game in games {
            for genreId in Set(game.metadata.genreIds) {
                counts[.genre(genreId), default: 0] += 1
            }
            for tagId in Set(game.metadata.storeTagIds) {
                counts[.tag(tagId), default: 0] += 1
            }
        }
        return counts
    }

    func accepts(_ metadata: GameMetadata) -> Bool {
        switch self {
        case .any:
            return true
        case let .genre(id):
            return metadata.genreIds.contains(id)
        case let .tag(id):
            return metadata.storeTagIds.contains(id)
        }
    }

    /// The form in which preferences keep it.
    var rawValue: String {
        switch self {
        case .any:
            return "any"
        case let .genre(id):
            return "genre:\(id)"
        case let .tag(id):
            return "tag:\(id)"
        }
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: ":", maxSplits: 1).map(String.init)
        if parts == ["any"] {
            self = .any
            return
        }
        guard parts.count == 2, let id = Int(parts[1]), id > 0 else { return nil }
        switch parts[0] {
        case "genre":
            self = .genre(id)
        case "tag":
            self = .tag(id)
        default:
            return nil
        }
    }
}
