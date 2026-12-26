import Foundation

enum LibraryExportFormat: String, CaseIterable {
    case csv
    case json
}

/// Writes the whole known library (owned, family shared, installed or not) in a stable shape for other programs.
/// The other apps write the same file: names, order and rules are a contract, checked by library-export.json in the tests.
/// Genre and tag names are always in English, whatever the interface language.
struct LibraryExporter {
    static let schemaVersion = 2

    private static let columns = [
        "steam_app_id", "store", "store_id", "title", "ownership", "install_state", "category",
        "backlog_status", "size_on_disk_bytes", "last_played_utc", "deck_compatibility",
        "platforms", "collections", "store_category_ids",
        "playtime_minutes", "playtime_two_weeks_minutes", "achievements_unlocked", "achievements_total",
        "genres", "tags", "review_percentage", "metacritic_score", "release_date", "developer",
        "controller_support", "languages"
    ]

    let games: [GameEntry]
    let account: String
    let exportedAt: Date
    var statuses: [UInt32: BacklogStatus] = [:]

    /// In local time, but never in the calendar of the system: 2026 has to read as 2026 in every country.
    static func suggestedFileName(for format: LibraryExportFormat, at date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let stamp = String(
            format: "%04d%02d%02d-%02d%02d%02d",
            parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0
        )
        return "steam-library-\(stamp).\(format.rawValue)"
    }

    func data(as format: LibraryExportFormat) -> Data {
        Data((format == .json ? json() : csv()).utf8)
    }

    private func csv() -> String {
        let lines = [Self.columns] + games.map { game in
            Row(game, status: status(of: game)).fields.map { Self.csvText($0.value) }
        }
        return lines.map { $0.map(Self.escaped).joined(separator: ",") + "\r\n" }.joined()
    }

    private func json() -> String {
        let count = { (matches: (GameEntry) -> Bool) in ExportValue.number(Int64(games.filter(matches).count)) }
        let document = ExportValue.object([
            ("schemaVersion", .number(Int64(Self.schemaVersion))),
            ("exportedAt", .text(Timestamp.text(exportedAt))),
            ("account", .text(account.isEmpty ? SteamAccount.local : account)),
            ("gameCount", .number(Int64(games.count))),
            ("ownedCount", count { $0.ownershipType == .owned }),
            ("familySharedCount", count { $0.ownershipType == .familyShared }),
            ("installedCount", count { $0.installState == .installed }),
            ("games", .list(games.map { .object(Row($0, status: status(of: $0)).fields) }))
        ])
        return document.json() + "\n"
    }

    private func status(of game: GameEntry) -> BacklogStatus {
        game.steamAppId.flatMap { statuses[$0] } ?? .none
    }

    private static func csvText(_ value: ExportValue) -> String {
        switch value {
        case .missing:
            return ""
        case let .number(number):
            return String(number)
        case let .text(text):
            return text
        case let .moment(date):
            return Timestamp.dateAndTime(date) + "Z"
        case let .list(values):
            return values.map(csvText).joined(separator: "|")
        case .object:
            return ""
        }
    }

    private static func escaped(_ field: String) -> String {
        let needsQuotes = field.unicodeScalars.contains { $0 == "," || $0 == "\"" || $0 == "\r" || $0 == "\n" }
        return needsQuotes ? "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : field
    }
}

/// One game, with its values in the order of the columns.
private struct Row {
    let fields: [(name: String, value: ExportValue)]

    init(_ game: GameEntry, status: BacklogStatus) {
        let metadata = game.metadata
        fields = [
            ("steamAppId", .number(ifKnown: game.steamAppId.map(Int64.init))),
            ("store", .text(game.storefront == .steam ? "Steam" : "Unknown")),
            ("storeId", .text(game.steamAppId.map(String.init) ?? "")),
            ("title", .text(game.title)),
            ("ownership", .text(Self.name(game.ownershipType))),
            ("installState", .text(Self.name(game.installState))),
            ("category", .text(Self.name(game.productCategory))),
            ("backlogStatus", .text(status.name)),
            ("sizeOnDiskBytes", .number(ifKnown: game.sizeOnDisk)),
            ("lastPlayedUtc", game.lastPlayed.map(ExportValue.moment) ?? .missing),
            ("deckCompatibility", .text(Self.name(game.deckCompatibility))),
            // Steam lists the platforms in this same order.
            ("platforms", .list(SteamPlatform.allCases.filter(game.supportedPlatforms.contains).map { .text(Self.name($0)) })),
            ("collections", .list(game.tags
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .map(ExportValue.text))),
            ("storeCategoryIds", .list(game.storeCategoryIds.map { .number(Int64($0)) })),
            ("playtimeMinutes", .number(ifKnown: game.playtimeMinutes.map(Int64.init))),
            ("playtimeTwoWeeksMinutes", .number(ifKnown: game.recentPlaytimeMinutes.map(Int64.init))),
            ("achievementsUnlocked", .number(ifKnown: game.achievements.map { Int64($0.unlocked) })),
            ("achievementsTotal", .number(ifKnown: game.achievements.map { Int64($0.total) })),
            // An identifier newer than this version still says more than a missing value.
            ("genres", .list(metadata.genreIds.map { .text(StoreVocabulary.genreName($0, language: .english) ?? String($0)) })),
            ("tags", .list(metadata.storeTagIds.map { .text(StoreVocabulary.tagName($0, language: .english) ?? String($0)) })),
            ("reviewPercentage", .number(ifKnown: metadata.reviewPercentage.map(Int64.init))),
            ("metacriticScore", .number(ifKnown: metadata.metacriticScore.map(Int64.init))),
            ("releaseDate", metadata.releaseDate.map { .text(Timestamp.day($0)) } ?? .missing),
            ("developer", metadata.developer.map(ExportValue.text) ?? .missing),
            ("controllerSupport", .text(Self.name(metadata.controllerSupport))),
            ("languages", .list(metadata.languages.map(ExportValue.text)))
        ]
    }

    private static func name(_ ownership: OwnershipType) -> String {
        switch ownership {
        case .unknown:
            return "Unknown"
        case .owned:
            return "Owned"
        case .familyShared:
            return "FamilyShared"
        }
    }

    /// The legacy "shared" state reads as available, so that nobody else has to know about it.
    private static func name(_ state: InstallState) -> String {
        switch state {
        case .unknown:
            return "Unknown"
        case .installed:
            return "Installed"
        default:
            return "Available"
        }
    }

    private static func name(_ category: ProductCategory) -> String {
        category == .dlc ? "DLC" : category.rawValue.capitalized
    }

    private static func name(_ compatibility: SteamDeckCompatibility) -> String {
        compatibility.rawValue.capitalized
    }

    private static func name(_ support: ControllerSupport) -> String {
        support.rawValue.capitalized
    }

    private static func name(_ platform: SteamPlatform) -> String {
        platform == .macOS ? "MacOS" : platform.rawValue.capitalized
    }
}

/// JSONEncoder and JSONSerialization do not keep the order of the properties, which people read too.
private enum ExportValue {
    case missing
    case number(Int64)
    case text(String)
    case moment(Date)
    case list([ExportValue])
    case object([(name: String, value: ExportValue)])

    static func number(ifKnown value: Int64?) -> ExportValue {
        value.map { .number($0) } ?? .missing
    }

    func json(indentation: String = "") -> String {
        switch self {
        case .missing:
            return "null"
        case let .number(number):
            return String(number)
        case let .text(text):
            return Self.quoted(text)
        case let .moment(date):
            return Self.quoted(Timestamp.text(date))
        case let .list(values):
            return Self.block("[", values.map { $0.json(indentation: indentation + "  ") }, "]", indentation)
        case let .object(fields):
            let lines = fields.map { Self.quoted($0.name) + ": " + $0.value.json(indentation: indentation + "  ") }
            return Self.block("{", lines, "}", indentation)
        }
    }

    private static func block(_ opening: String, _ lines: [String], _ closing: String, _ indentation: String) -> String {
        guard !lines.isEmpty else { return opening + closing }
        return opening + "\n" + lines.map { indentation + "  " + $0 }.joined(separator: ",\n") + "\n" + indentation + closing
    }

    private static func quoted(_ text: String) -> String {
        var result = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"":
                result += "\\\""
            case "\\":
                result += "\\\\"
            case "\n":
                result += "\\n"
            case "\r":
                result += "\\r"
            case "\t":
                result += "\\t"
            case _ where scalar.value < 0x20:
                result += String(format: "\\u%04x", scalar.value)
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        return result + "\""
    }
}
