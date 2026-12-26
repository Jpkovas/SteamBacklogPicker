import Foundation

enum ControllerSupport: String, Codable {
    case unknown
    case partial
    case full
}

struct AchievementProgress: Codable, Equatable {
    var unlocked: Int
    var total: Int
}

/// Store facts that Steam already keeps on disk. A missing value means "not informed", never zero.
struct GameMetadata: Codable, Equatable {
    /// Steam genre identifiers, in store order.
    var genreIds: [Int] = []
    /// Steam community tag identifiers, most relevant first.
    var storeTagIds: [Int] = []
    /// Share of positive user reviews, from 0 to 100.
    var reviewPercentage: Int?
    /// Steam's own scale from 1 (overwhelmingly negative) to 9 (overwhelmingly positive).
    /// Unlike the percentage, it already accounts for how many reviews exist.
    var reviewScore: Int?
    var metacriticScore: Int?
    var releaseDate: Date?
    /// Steam language codes, such as "english" and "brazilian", in store order.
    var languages: [String] = []
    var controllerSupport = ControllerSupport.unknown
    var developer: String?
}

enum PlayState {
    /// Steam has no activity record for the current account.
    case unknown
    case neverPlayed
    case played
}

/// Playtime ranges of the backlog report. The raw value completes the name of the matching text.
enum PlaytimeBand: String, Codable, CaseIterable {
    case neverPlayed = "NeverPlayed"
    case underOneHour = "UnderOneHour"
    case oneToFiveHours = "OneToFiveHours"
    case fiveToTwentyHours = "FiveToTwentyHours"
    case twentyToHundredHours = "TwentyToHundredHours"
    case overHundredHours = "OverHundredHours"
}

extension GameEntry {
    var playState: PlayState {
        if lastPlayed != nil || (playtimeMinutes ?? 0) > 0 {
            return .played
        }
        return playtimeMinutes == nil ? .unknown : .neverPlayed
    }

    /// Nil when the playtime is not known. A guess here would inflate the "never opened" pile.
    var playtimeBand: PlaytimeBand? {
        guard playState != .neverPlayed else { return .neverPlayed }
        guard let playtimeMinutes else { return nil }
        switch playtimeMinutes {
        case ..<60:
            return .underOneHour
        case ..<300:
            return .oneToFiveHours
        case ..<1_200:
            return .fiveToTwentyHours
        case ..<6_000:
            return .twentyToHundredHours
        default:
            return .overHundredHours
        }
    }
}
