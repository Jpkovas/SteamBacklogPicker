import Foundation

/// Suggestions that rotate every day and stay put during it. The luck of each game depends only on the game
/// and the date, so settling one suggestion replaces it without shuffling the others.
/// Tests on both sides read the same cases, so change this together with the Windows and Linux apps.
enum DailyPicks {
    /// A large library is mostly neutral games. Without sharpening, their sheer number would bury the good fits.
    private static let sharpness = 4.0
    private static let steam: UInt64 = 1
    /// Days from the first day of year 1 to the first day of 1970.
    private static let daysBeforeUnixTime = 719_162

    static func choose(
        from games: [GameEntry], count: Int, now: Date, timeZone: TimeZone = .current, status: (GameEntry) -> BacklogStatus
    ) -> [GameEntry] {
        let localTime = now.timeIntervalSince1970 + TimeInterval(timeZone.secondsFromGMT(for: now))
        let day = Int((localTime / 86_400).rounded(.down)) + daysBeforeUnixTime
        return games
            .map { game -> (game: GameEntry, id: String, key: Double) in
                let id = game.steamAppId.map(String.init) ?? ""
                let affinity = DrawPlanner.affinity(game, status: status(game), now: now)
                return (game, id, log(luck(of: id, on: day)) / pow(affinity, sharpness))
            }
            .sorted { $0.key != $1.key ? $0.key > $1.key : $0.id < $1.id }
            .prefix(max(0, count))
            .map(\.game)
    }

    /// A repeatable number between 0 and 1. The hash values of Swift change on every run and cannot be used here.
    private static func luck(of id: String, on day: Int) -> Double {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for part in id.utf16.map(UInt64.init) + [steam, UInt64(UInt32(truncatingIfNeeded: day))] {
            hash = (hash ^ part) &* 1_099_511_628_211
        }

        // Neighboring identifiers and dates differ by a few bits; this finalizer spreads them over the whole range.
        hash = (hash ^ (hash >> 30)) &* 0xBF58_476D_1CE4_E5B9
        hash = (hash ^ (hash >> 27)) &* 0x94D0_49BB_1331_11EB
        hash ^= hash >> 31
        return Double((hash >> 11) + 1) / Double((UInt64(1) << 53) + 1)
    }
}
