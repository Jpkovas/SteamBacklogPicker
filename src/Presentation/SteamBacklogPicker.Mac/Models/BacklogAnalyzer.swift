import Foundation

struct PlaytimeBandCount: Equatable {
    var band: PlaytimeBand
    var games: Int
}

struct GenreInsight: Equatable {
    var genreId: Int
    var games: Int
    var neverPlayed: Int
    var playtimeMinutes: Int
}

/// How long the untouched pile would last. There is no duration when nothing was played lately,
/// because dividing by zero is technically "forever".
struct BacklogProjection: Equatable {
    var games: Int
    var assumedMinutesPerGame: Int
    var duration: TimeInterval?
}

/// A report about the whole library. It ignores filters on purpose: a mirror should not flatter.
struct BacklogInsights: Equatable {
    var totalGames = 0
    /// Games with an activity record. The remaining ones stay out of every percentage.
    var trackedGames = 0
    var neverPlayed = 0
    var playtimeMinutes = 0
    var recentPlaytimeMinutes = 0
    var playtimeBands: [PlaytimeBandCount] = []
    var genres: [GenreInsight] = []
    var mostPlayed: [GameEntry] = []
    /// Acclaimed games that were never opened or barely touched.
    var forgottenGems: [GameEntry] = []
    /// Installed games that were never opened, largest first.
    var largestIdleGames: [GameEntry] = []
    var idleGames = 0
    var idleBytes: Int64 = 0
    var projection: BacklogProjection?

    /// Share of tracked games that were never opened, from 0 to 1.
    var neverPlayedRatio: Double {
        trackedGames == 0 ? 0 : Double(neverPlayed) / Double(trackedGames)
    }

    /// Share of the lifetime playtime taken by the most played games, from 0 to 1.
    var mostPlayedShare: Double {
        playtimeMinutes == 0 ? 0 : Double(mostPlayed.reduce(0) { $0 + ($1.playtimeMinutes ?? 0) }) / Double(playtimeMinutes)
    }
}

/// The games behind one number of the report.
enum GameGroup: Hashable {
    case playtime(PlaytimeBand)
    case genre(Int)
}

/// How many of the latest drawn games were played afterwards.
struct FollowThrough: Equatable {
    var draws = 0
    var played = 0
}

/// These are the rules of the Windows and Linux apps. Tests on both sides read the same cases, so change them together.
enum BacklogAnalyzer {
    private static let highlightLimit = 5
    private static let followThroughDraws = 20
    private static let genreLimit = 8
    /// Steam does not publish how long a game takes, so the projection states its own assumption.
    private static let assumedMinutesPerGame = 10 * 60
    private static let recentWindowDays = 14.0
    /// A single minute in two weeks turns a large library into geological time. This keeps the number readable.
    private static let longestProjectionDays = 365_000.0

    /// Soundtracks, tools and other entries that are not games stay out of the report.
    static func isGame(_ entry: GameEntry) -> Bool {
        entry.productCategory == .game || entry.productCategory == .unknown
    }

    static func analyze(_ library: [GameEntry]) -> BacklogInsights {
        let games = library.filter(isGame)
        guard !games.isEmpty else { return BacklogInsights() }

        let neverPlayed = games.filter { $0.playState == .neverPlayed }
        let idle = neverPlayed.filter { $0.installState == .installed }
        let recentMinutes = games.reduce(0) { $0 + ($1.recentPlaytimeMinutes ?? 0) }

        return BacklogInsights(
            totalGames: games.count,
            trackedGames: games.filter { $0.playState != .unknown }.count,
            neverPlayed: neverPlayed.count,
            playtimeMinutes: games.reduce(0) { $0 + ($1.playtimeMinutes ?? 0) },
            recentPlaytimeMinutes: recentMinutes,
            playtimeBands: countBands(games),
            genres: summarizeGenres(games),
            mostPlayed: highlights(games.filter { ($0.playtimeMinutes ?? 0) > 0 }) { [$0.playtimeMinutes ?? 0] },
            forgottenGems: highlights(games.filter(isForgottenGem)) {
                [$0.metadata.reviewScore ?? 0, $0.metadata.reviewPercentage ?? $0.metadata.metacriticScore ?? 0]
            },
            largestIdleGames: highlights(idle.filter { ($0.sizeOnDisk ?? 0) > 0 }) { [Int($0.sizeOnDisk ?? 0)] },
            idleGames: idle.count,
            idleBytes: idle.reduce(0) { $0 + max(0, $1.sizeOnDisk ?? 0) },
            projection: neverPlayed.isEmpty ? nil : project(games: neverPlayed.count, recentMinutes: recentMinutes)
        )
    }

    /// The games of one group, by title.
    static func games(of group: GameGroup, in library: [GameEntry]) -> [GameEntry] {
        library
            .filter { game in
                guard isGame(game) else { return false }
                switch group {
                case let .playtime(band):
                    return game.playtimeBand == band
                case let .genre(genreId):
                    return game.metadata.genreIds.contains(genreId)
                }
            }
            .sorted { precedes($0.title, $1.title) }
    }

    /// Games without activity on record say nothing about obedience, so they do not count.
    static func followThrough(of history: [SelectionHistoryEntry], in library: [GameEntry]) -> FollowThrough {
        let games = Dictionary(library.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        var result = FollowThrough()
        for draw in history.sorted(by: { $0.selectedAt > $1.selectedAt }) where result.draws < followThroughDraws {
            guard let game = games[draw.gameId], game.playState != .unknown, seen.insert(draw.gameId).inserted else { continue }
            result.draws += 1
            if let lastPlayed = game.lastPlayed, lastPlayed >= draw.selectedAt {
                result.played += 1
            }
        }
        return result
    }

    /// The first games by `rank`, highest first. Ties follow the title.
    private static func highlights(_ games: [GameEntry], by rank: (GameEntry) -> [Int]) -> [GameEntry] {
        let ranked = games.map { (game: $0, rank: rank($0)) }.sorted { left, right in
            if left.rank != right.rank {
                return right.rank.lexicographicallyPrecedes(left.rank)
            }
            return precedes(left.game.title, right.game.title)
        }
        return ranked.prefix(highlightLimit).map(\.game)
    }

    private static func precedes(_ left: String, _ right: String) -> Bool {
        left.localizedCaseInsensitiveCompare(right) == .orderedAscending
    }

    private static func isForgottenGem(_ game: GameEntry) -> Bool {
        DrawPlanner.isAcclaimed(game) && (game.playtimeBand == .neverPlayed || game.playtimeBand == .underOneHour)
    }

    private static func project(games: Int, recentMinutes: Int) -> BacklogProjection {
        var duration: TimeInterval?
        if recentMinutes > 0 {
            let windows = Double(games * assumedMinutesPerGame) / Double(recentMinutes)
            duration = min(windows * recentWindowDays, longestProjectionDays) * 86_400
        }
        return BacklogProjection(games: games, assumedMinutesPerGame: assumedMinutesPerGame, duration: duration)
    }

    private static func countBands(_ games: [GameEntry]) -> [PlaytimeBandCount] {
        let counts = Dictionary(grouping: games.compactMap(\.playtimeBand), by: { $0 }).mapValues(\.count)
        return PlaytimeBand.allCases.map { PlaytimeBandCount(band: $0, games: counts[$0] ?? 0) }
    }

    private static func summarizeGenres(_ games: [GameEntry]) -> [GenreInsight] {
        var genres: [Int: GenreInsight] = [:]
        for game in games {
            for genreId in Set(game.metadata.genreIds) {
                var genre = genres[genreId] ?? GenreInsight(genreId: genreId, games: 0, neverPlayed: 0, playtimeMinutes: 0)
                genre.games += 1
                genre.neverPlayed += game.playState == .neverPlayed ? 1 : 0
                genre.playtimeMinutes += game.playtimeMinutes ?? 0
                genres[genreId] = genre
            }
        }
        let ranked = genres.values.sorted { $0.games != $1.games ? $0.games > $1.games : $0.genreId < $1.genreId }
        return Array(ranked.prefix(genreLimit))
    }
}
