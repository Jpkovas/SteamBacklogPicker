import Foundation

/// What the player wants from a draw. The filters still apply before the mode.
/// The raw value completes the name of the matching texts.
enum DrawMode: String, Codable, CaseIterable, Identifiable {
    /// Every eligible game has the same chance.
    case surprise = "Surprise"
    /// Every eligible game can win, but reviews and playtime change the odds.
    case curated = "Curated"
    case neverPlayed = "NeverPlayed"
    /// Barely played and untouched for months.
    case secondChance = "SecondChance"
    /// Games already in progress.
    case keepGoing = "Continue"
    case acclaimed = "Acclaimed"
    /// Genres that usually fit a short session.
    case quickSession = "QuickSession"

    var id: String { rawValue }
}

/// A fact that explains a pick. The formatter turns it into words.
enum DrawReason: Equatable {
    /// The player said so.
    case wantToPlay
    /// The player said so.
    case playing
    case neverPlayed
    case longUntouched(TimeInterval)
    case recentlyPlayed(Date)
    case barelyPlayed(minutes: Int)
    case acclaimed(reviewPercentage: Int?)
    /// Acclaimed by the press rather than by the players.
    case criticsChoice(metacriticScore: Int)
    case wellReviewed(reviewPercentage: Int)
    case quickSession
}

/// Decides who enters a draw, how much each game weighs and why it makes sense.
/// These are the rules of the Windows and Linux apps. Tests on both sides read the same cases, so change them together.
enum DrawPlanner {
    private static let acclaimedReviewPercentage = 90
    private static let acclaimedMetacriticScore = 85
    private static let wellReviewedPercentage = 80
    // Steam only grants 8 ("very positive") or more when there are enough reviews to back the percentage.
    private static let veryPositiveReviewScore = 8
    private static let overwhelminglyPositiveReviewScore = 9
    private static let relevantTagCount = 6

    private static let barelyPlayedMinutes = 2 * 60
    private static let secondChanceMinutes = 5 * 60
    private static let day: TimeInterval = 86_400
    private static let untouchedAfter = 90 * day
    private static let inProgressWindow = 30 * day
    private static let justPlayedWindow = 14 * day

    /// Casual, racing and sports.
    private static let quickSessionGenres: Set<Int> = [4, 9, 18]

    // Steam community tags. Only the most relevant tags of each game are considered.
    private static let quickSessionTags: Set<Int> = [
        1773,    // Arcade
        1716,    // Roguelike
        3959,    // Roguelite
        42804,   // Action Roguelike
        1091588, // Roguelike Deckbuilder
        723991,  // Bullet Heaven
        4885,    // Bullet Hell
        4255,    // Shoot 'Em Up
        1664,    // Puzzle
        1665,    // Match 3
        1752,    // Rhythm
        1743,    // Fighting
        4158,    // Beat 'em up
        1666,    // Card Game
        791774,  // Card Battler
        5154,    // Score Attack
        8093,    // Minigames
        7178,    // Party Game
        6621,    // Pinball
        13070,   // Solitaire
        22955,   // Mini Golf
        10437,   // Trivia
        24003,   // Word Game
        1770     // Board Game
    ]

    private static let longCommitmentTags: Set<Int> = [
        122,     // RPG
        4231,    // Action RPG
        4434,    // JRPG
        4474,    // CRPG
        17305,   // Strategy RPG
        21725,   // Tactical RPG
        10695,   // Party-Based RPG
        1754,    // MMORPG
        1670,    // 4X
        4364,    // Grand Strategy
        1695,    // Open World
        1100689, // Open World Survival Craft
        220585,  // Colony Sim
        4328,    // City Builder
        3799     // Visual Novel
    ]

    static func matches(_ mode: DrawMode, _ game: GameEntry, status: BacklogStatus = .none, now: Date) -> Bool {
        switch mode {
        case .surprise, .curated:
            return true
        case .neverPlayed:
            return game.playState == .neverPlayed
        case .secondChance:
            return status != .playing && isSecondChance(game, now: now)
        case .keepGoing:
            return status == .playing || isInProgress(game, now: now)
        case .acclaimed:
            return isAcclaimed(game)
        case .quickSession:
            return fitsQuickSession(game)
        }
    }

    /// Only the curated mode changes the odds. Every other mode is a fair draw among its own candidates.
    static func weight(_ mode: DrawMode, _ game: GameEntry, status: BacklogStatus = .none, now: Date) -> Double {
        mode == .curated ? affinity(game, status: status, now: now) : 1
    }

    /// How well a game fits the player right now. 1 is neutral.
    static func affinity(_ game: GameEntry, status: BacklogStatus = .none, now: Date) -> Double {
        var weight = status == .wantToPlay ? 2.5 : status == .playing ? 1.5 : 1
        switch game.playtimeBand {
        case .neverPlayed:
            weight *= 1.5
        case .underOneHour:
            weight *= 1.35
        case .oneToFiveHours:
            weight *= 1.1
        case .twentyToHundredHours:
            weight *= 0.7
        case .overHundredHours:
            weight *= 0.45
        case .fiveToTwentyHours, nil:
            break
        }

        if let reviews = game.metadata.reviewPercentage {
            switch reviews {
            case 95...:
                weight *= 1.5
            case acclaimedReviewPercentage...:
                weight *= 1.35
            case wellReviewedPercentage...:
                weight *= 1.15
            case 70...:
                break
            case 50...:
                weight *= 0.75
            default:
                weight *= 0.45
            }
        }

        // Suggesting what was on screen yesterday is not much of a suggestion.
        if status != .playing, let lastPlayed = game.lastPlayed, now.timeIntervalSince(lastPlayed) < justPlayedWindow {
            weight *= 0.6
        }
        if game.installState == .installed {
            weight *= 1.15
        }
        return weight
    }

    /// Facts that support a pick, strongest first. An empty list is an honest answer.
    static func explain(_ game: GameEntry, status: BacklogStatus = .none, now: Date) -> [DrawReason] {
        var reasons: [DrawReason] = status == .wantToPlay ? [.wantToPlay] : status == .playing ? [.playing] : []
        if game.playState == .neverPlayed {
            reasons.append(.neverPlayed)
        } else {
            if let lastPlayed = game.lastPlayed {
                // A session dated in the future is only clock skew.
                let idle = max(0, now.timeIntervalSince(lastPlayed))
                if idle >= untouchedAfter {
                    reasons.append(.longUntouched(idle))
                } else if idle <= inProgressWindow {
                    reasons.append(.recentlyPlayed(lastPlayed))
                }
            }
            if let minutes = game.playtimeMinutes, minutes > 0, minutes <= barelyPlayedMinutes {
                reasons.append(.barelyPlayed(minutes: minutes))
            }
        }

        let reviews = game.metadata.reviewPercentage
        if isAcclaimedByPlayers(game.metadata) {
            reasons.append(.acclaimed(reviewPercentage: reviews))
        } else if let score = game.metadata.metacriticScore, score >= acclaimedMetacriticScore {
            reasons.append(.criticsChoice(metacriticScore: score))
        } else if let reviews, reviews >= wellReviewedPercentage {
            reasons.append(.wellReviewed(reviewPercentage: reviews))
        }
        if fitsQuickSession(game) {
            reasons.append(.quickSession)
        }
        return reasons
    }

    static func isAcclaimed(_ game: GameEntry) -> Bool {
        isAcclaimedByPlayers(game.metadata) || (game.metadata.metacriticScore ?? 0) >= acclaimedMetacriticScore
    }

    /// A guess from store genres and tags, since Steam does not publish session length.
    static func fitsQuickSession(_ game: GameEntry) -> Bool {
        let tags = game.metadata.storeTagIds.prefix(relevantTagCount)
        if tags.contains(where: longCommitmentTags.contains) {
            return false
        }
        return tags.contains(where: quickSessionTags.contains)
            || game.metadata.genreIds.contains(where: quickSessionGenres.contains)
    }

    private static func isAcclaimedByPlayers(_ metadata: GameMetadata) -> Bool {
        let hasAcclaimedShare = (metadata.reviewPercentage ?? 0) >= acclaimedReviewPercentage
        guard let score = metadata.reviewScore else { return hasAcclaimedShare }
        return score >= overwhelminglyPositiveReviewScore || (score >= veryPositiveReviewScore && hasAcclaimedShare)
    }

    private static func isSecondChance(_ game: GameEntry, now: Date) -> Bool {
        guard let minutes = game.playtimeMinutes, minutes > 0, minutes <= secondChanceMinutes else { return false }
        // Without a date the session is older than Steam's own records, which is old enough.
        guard let lastPlayed = game.lastPlayed else { return true }
        return now.timeIntervalSince(lastPlayed) >= untouchedAfter
    }

    private static func isInProgress(_ game: GameEntry, now: Date) -> Bool {
        if (game.recentPlaytimeMinutes ?? 0) > 0 {
            return true
        }
        guard let lastPlayed = game.lastPlayed else { return false }
        return now.timeIntervalSince(lastPlayed) <= inProgressWindow
    }
}

enum WeightedChoice {
    /// Position picked by `value`, a random number from 0 to 1. A weight of zero means "never".
    /// Nil when no weight is positive.
    static func index(in weights: [Double], at value: Double) -> Int? {
        let threshold = value * weights.reduce(0, +)
        var cumulative = 0.0
        var lastPossible: Int?
        for (index, weight) in weights.enumerated() where weight > 0 {
            lastPossible = index
            cumulative += weight
            if threshold <= cumulative {
                return index
            }
        }
        return lastPossible
    }

    /// Picks up to `count` distinct items, favoring heavier ones.
    static func sample<Item>(_ items: [Item], count: Int, weight: (Item) -> Double, random: () -> Double) -> [Item] {
        // Efraimidis-Spirakis: the largest u^(1/w) keys are a weighted sample without replacement.
        // Comparing logarithms keeps tiny weights from collapsing to the same key.
        items
            .map { (item: $0, weight: weight($0)) }
            .filter { $0.weight > 0 && $0.weight.isFinite }
            .map { (item: $0.item, key: log(1 - random()) / $0.weight) }
            .sorted { $0.key > $1.key }
            .prefix(max(0, count))
            .map(\.item)
    }
}
