import Foundation

/// The decisions of the player, kept apart from imported data and grouped by Steam account.
/// The file has the format that the other apps use.
struct BacklogStore {
    struct Account: Equatable {
        var avoidRepeats = true
        var games: [UInt32: BacklogStatus] = [:]
        /// Most recent first.
        var draws: [BacklogDraw] = []
    }

    static let drawLimit = 200
    private static let maximumFileBytes = 4 * 1_024 * 1_024
    private static let maximumTitleLength = 512

    private let url: URL?
    private var accounts: [String: Account]
    /// Draws from versions that did not tell accounts apart. The first account to be saved inherits them.
    private let unclaimed: [BacklogDraw]

    /// Without a file, everything lives only as long as the store.
    init(url: URL? = nil, unclaimedDraws: [BacklogDraw] = []) {
        self.url = url
        accounts = url.map(Self.load) ?? [:]
        unclaimed = Array(unclaimedDraws.prefix(Self.drawLimit))
    }

    static func defaultURL(fileManager: FileManager = .default) -> URL {
        AppFiles.directory(fileManager: fileManager)
            .appendingPathComponent("catalog", isDirectory: true)
            .appendingPathComponent("backlog.json", isDirectory: false)
    }

    func account(_ id: String) -> Account {
        guard let key = SteamAccount.normalized(id) else { return Account() }
        return accounts[key] ?? Account(draws: accounts.isEmpty ? unclaimed : [])
    }

    mutating func setAvoidRepeats(_ value: Bool, in id: String) throws {
        try update(id) { $0.avoidRepeats = value }
    }

    mutating func setStatus(_ status: BacklogStatus, of appId: UInt32, in id: String) throws {
        guard appId != 0 else { return }
        try update(id) { $0.games[appId] = status == .none ? nil : status }
    }

    mutating func recordDraw(of game: GameEntry, at date: Date, in id: String) throws {
        guard game.storefront == .steam, let appId = game.steamAppId, appId != 0 else { return }
        let draw = BacklogDraw(appId: appId, title: Self.normalizedTitle(game.title, appId: appId), selectedAt: date)
        try update(id) { $0.draws = Array(([draw] + $0.draws).prefix(Self.drawLimit)) }
    }

    mutating func clearDraws(in id: String) throws {
        try update(id) { $0.draws = [] }
    }

    /// A decision is reported as taken only after it reached the disk.
    private mutating func update(_ id: String, _ change: (inout Account) -> Void) throws {
        guard let key = SteamAccount.normalized(id) else { return }
        var changed = account(key)
        change(&changed)
        var next = accounts
        next[key] = changed
        if let url {
            try Self.save(next, to: url)
        }
        accounts = next
    }

    private static func load(from url: URL) -> [String: Account] {
        // A damaged file must not keep the app from opening, and a damaged entry must not take the others along.
        guard let data = AppFiles.read(url, limit: maximumFileBytes),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        var accounts: [String: Account] = [:]
        for (id, value) in root {
            guard let key = SteamAccount.normalized(id), let fields = value as? [String: Any] else { continue }
            var account = Account()
            account.avoidRepeats = fields["AvoidRepeats"] as? Bool ?? true
            for (appId, status) in fields["Games"] as? [String: Any] ?? [:] {
                guard let appId = UInt32(appId), appId != 0,
                      let status = (status as? Int).flatMap(BacklogStatus.init(rawValue:)), status != .none else { continue }
                account.games[appId] = status
            }
            account.draws = (fields["History"] as? [Any] ?? []).lazy.compactMap(draw).prefix(drawLimit).map { $0 }
            accounts[key] = account
        }
        return accounts
    }

    private static func draw(from value: Any) -> BacklogDraw? {
        guard let fields = value as? [String: Any],
              let appId = (fields["AppId"] as? Int).flatMap(UInt32.init(exactly:)), appId != 0,
              let title = fields["Title"] as? String,
              let selectedAt = (fields["SelectedAt"] as? String).flatMap(Timestamp.date) else { return nil }
        return BacklogDraw(appId: appId, title: normalizedTitle(title, appId: appId), selectedAt: selectedAt)
    }

    private static func save(_ accounts: [String: Account], to url: URL) throws {
        let root = accounts.mapValues { account -> [String: Any] in
            [
                "AvoidRepeats": account.avoidRepeats,
                "Games": Dictionary(uniqueKeysWithValues: account.games.map { (String($0.key), $0.value.rawValue) }),
                "History": account.draws.map { draw -> [String: Any] in
                    ["AppId": Int(draw.appId), "Title": draw.title, "SelectedAt": Timestamp.text(draw.selectedAt)]
                }
            ]
        }
        let data = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        guard data.count <= maximumFileBytes else { throw CocoaError(.fileWriteOutOfSpace) }
        try AppFiles.write(data, to: url)
    }

    private static func normalizedTitle(_ title: String, appId: UInt32) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "App \(appId)" : String(trimmed.prefix(maximumTitleLength))
    }
}
