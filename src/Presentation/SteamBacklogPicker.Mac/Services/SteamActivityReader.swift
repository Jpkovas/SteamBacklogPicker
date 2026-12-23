import CoreFoundation
import Foundation

/// What the local profile knows about one app. Nil values mean "not recorded".
struct AppActivity: Equatable {
    var playtimeMinutes: Int?
    var recentPlaytimeMinutes: Int?
    var lastPlayed: Date?
    var playedAtUnknownDate = false

    var wasPlayed: Bool {
        (playtimeMinutes ?? 0) > 0 || lastPlayed != nil || playedAtUnknownDate
    }

    func merged(with other: AppActivity) -> AppActivity {
        AppActivity(
            playtimeMinutes: [playtimeMinutes, other.playtimeMinutes].compactMap { $0 }.max(),
            recentPlaytimeMinutes: [recentPlaytimeMinutes, other.recentPlaytimeMinutes].compactMap { $0 }.max(),
            lastPlayed: [lastPlayed, other.lastPlayed].compactMap { $0 }.max(),
            playedAtUnknownDate: playedAtUnknownDate || other.playedAtUnknownDate
        )
    }
}

/// Reads playtime, sessions and achievements that Steam mirrors on disk for the current account.
enum SteamActivityReader {
    // Steam writes "86400" when it knows that a game was played but not when.
    private static let unknownDate: Int64 = 86_400
    // More than any human lifetime. Anything above it is a damaged file, not dedication.
    private static let maximumMinutes: Int64 = 60 * 24 * 366 * 120
    private static let recentWindow: TimeInterval = 14 * 86_400

    /// Merges every record of the profile. Playtime and per-app settings live in different "apps" nodes,
    /// and the settings one is often larger.
    static func collect(from appsNodes: [VDFNode], now: Date, into activity: inout [UInt32: AppActivity]) {
        for node in appsNodes.flatMap(\.allChildren) {
            guard let appId = UInt32(node.name), appId != 0, let record = read(node, now: now) else { continue }
            activity[appId] = activity[appId]?.merged(with: record) ?? record
        }
    }

    /// The moment of a session. Steam's marker for "played, but nobody knows when" is not one:
    /// as a date it would claim a session in January 1970.
    static func sessionDate(_ node: VDFNode?) -> Date? {
        guard let seconds = integer(node), seconds != unknownDate else { return nil }
        return Date(steamTimestamp: seconds)
    }

    static func achievements(from json: Data) -> [UInt32: AchievementProgress] {
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let pairs = root["mapCache"] as? [Any] else { return [:] }
        var progress: [UInt32: AchievementProgress] = [:]
        for case let pair as [Any] in pairs where pair.count == 2 {
            guard let appId = number(pair[0]).flatMap(UInt32.init(exactly:)), appId != 0,
                  let record = pair[1] as? [String: Any],
                  let total = number(record["total"]).flatMap(Int32.init(exactly:)), total > 0,
                  let unlocked = number(record["unlocked"]).flatMap(Int32.init(exactly:)), unlocked >= 0 else { continue }
            progress[appId] = AchievementProgress(unlocked: Int(min(unlocked, total)), total: Int(total))
        }
        return progress
    }

    private static func read(_ node: VDFNode, now: Date) -> AppActivity? {
        let lastPlayed = integer(node.child("LastPlayed"))
        let playtime = minutes(node.child("Playtime"))
        var recent = minutes(node.child("Playtime2wks"))
        guard lastPlayed != nil || playtime != nil || recent != nil else { return nil }

        let session = sessionDate(node.child("LastPlayed"))
        // The two-week counter is only refreshed while Steam runs, so an old session outranks it.
        if let session, now.timeIntervalSince(session) > recentWindow {
            recent = nil
        }
        return AppActivity(
            playtimeMinutes: playtime,
            recentPlaytimeMinutes: recent,
            lastPlayed: session,
            playedAtUnknownDate: lastPlayed == unknownDate
        )
    }

    private static func minutes(_ node: VDFNode?) -> Int? {
        guard let value = integer(node), (0...maximumMinutes).contains(value) else { return nil }
        return Int(value)
    }

    private static func integer(_ node: VDFNode?) -> Int64? {
        node?.value.flatMap(Int64.init)
    }

    /// JSON booleans also arrive as numbers, and they do not count anything.
    private static func number(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return number.doubleValue
    }
}

extension Date {
    private static let representableSeconds: ClosedRange<Int64> = 1...253_402_300_799

    /// Unix seconds. Zero, negative and unrepresentable values mean "no date".
    init?(steamTimestamp seconds: Int64) {
        guard Self.representableSeconds.contains(seconds) else { return nil }
        self.init(timeIntervalSince1970: TimeInterval(seconds))
    }
}
