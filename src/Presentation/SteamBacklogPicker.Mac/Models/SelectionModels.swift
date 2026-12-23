import Foundation

struct SelectionFilters: Codable, Equatable {
    var requireInstalled = false
    var excludeDeckUnsupported = false
    var requireMacCompatible = false
    var requiredCollection: String?
    var includedCategories: Set<ProductCategory> = [.game]
    var filterByStorefront = false
    var includedStorefronts: Set<Storefront> = [.steam]
    /// Keeps only games in this playtime range. Nil accepts everything, including unknown playtime.
    var playtime: PlaytimeBand?
    var players = PlayerMode.any
    var term = StoreTerm.any
    /// Minimum share of positive reviews, from 1 to 100.
    var minimumReviewPercentage: Int?
    /// Steam language code that the game must support, such as "brazilian".
    var requiredLanguage: String?
    var requireControllerSupport = false

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        requireInstalled = try container.decodeIfPresent(Bool.self, forKey: .requireInstalled) ?? false
        excludeDeckUnsupported = try container.decodeIfPresent(Bool.self, forKey: .excludeDeckUnsupported) ?? false
        requireMacCompatible = try container.decodeIfPresent(Bool.self, forKey: .requireMacCompatible) ?? false
        requiredCollection = try container.decodeIfPresent(String.self, forKey: .requiredCollection)
        includedCategories = try container.decodeIfPresent(Set<ProductCategory>.self, forKey: .includedCategories) ?? [.game]
        includedStorefronts = try container.decodeIfPresent(Set<Storefront>.self, forKey: .includedStorefronts) ?? []
        // Earlier versions let the player leave out the only store there is, which hides every game. No page offers that anymore.
        filterByStorefront = try includedStorefronts.contains(.steam)
            && (container.decodeIfPresent(Bool.self, forKey: .filterByStorefront) ?? false)
        // A choice saved by a newer version must not cost the player every other filter.
        playtime = (try? container.decodeIfPresent(PlaytimeBand.self, forKey: .playtime)) ?? nil
        players = (try? container.decodeIfPresent(PlayerMode.self, forKey: .players)) ?? .any
        term = (try? container.decodeIfPresent(StoreTerm.self, forKey: .term)) ?? .any
        minimumReviewPercentage = try container.decodeIfPresent(Int.self, forKey: .minimumReviewPercentage)
        requiredLanguage = try container.decodeIfPresent(String.self, forKey: .requiredLanguage)
        requireControllerSupport = try container.decodeIfPresent(Bool.self, forKey: .requireControllerSupport) ?? false
    }

    /// How many of the filters that start hidden are narrowing the library.
    var advancedCount: Int {
        [
            !(requiredCollection ?? "").isEmpty,
            excludeDeckUnsupported,
            requireMacCompatible,
            includedCategories != [.game],
            playtime != nil,
            players != .any,
            term != .any,
            minimumReviewPercentage != nil,
            requiredLanguage != nil,
            requireControllerSupport
        ].filter { $0 }.count
    }

    /// Missing data never satisfies an active filter.
    func accepts(_ game: GameEntry) -> Bool {
        if requireInstalled && game.installState != .installed {
            return false
        }
        if excludeDeckUnsupported && game.deckCompatibility == .unsupported {
            return false
        }
        if requireMacCompatible && !game.supportedPlatforms.contains(.macOS) {
            return false
        }
        if filterByStorefront && !includedStorefronts.contains(game.storefront) {
            return false
        }
        if !includedCategories.contains(Self.normalizedCategory(game.productCategory)) {
            return false
        }
        if let requiredCollection, !requiredCollection.isEmpty,
           !game.tags.contains(where: { $0.caseInsensitiveCompare(requiredCollection) == .orderedSame }) {
            return false
        }
        if let playtime, game.playtimeBand != playtime {
            return false
        }
        if !players.isSupported(by: game) || !term.accepts(game.metadata) {
            return false
        }
        if let minimumReviewPercentage, (game.metadata.reviewPercentage ?? 0) < minimumReviewPercentage {
            return false
        }
        if let requiredLanguage, !game.metadata.languages.contains(where: { $0.caseInsensitiveCompare(requiredLanguage) == .orderedSame }) {
            return false
        }
        return !requireControllerSupport || game.metadata.controllerSupport != .unknown
    }
}

struct SelectionPreferences: Codable, Equatable {
    var filters = SelectionFilters()
    var seed: Int?
    var randomPosition = 0
    var recentGameExclusionCount = 0
    var historyLimit = 50
    var drawMode = DrawMode.surprise

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        filters = try container.decodeIfPresent(SelectionFilters.self, forKey: .filters) ?? SelectionFilters()
        seed = try container.decodeIfPresent(Int.self, forKey: .seed)
        randomPosition = try container.decodeIfPresent(Int.self, forKey: .randomPosition) ?? 0
        recentGameExclusionCount = try container.decodeIfPresent(Int.self, forKey: .recentGameExclusionCount) ?? 0
        historyLimit = try container.decodeIfPresent(Int.self, forKey: .historyLimit) ?? 50
        // A mode saved by a newer version must not cost the player every other preference.
        drawMode = (try? container.decodeIfPresent(DrawMode.self, forKey: .drawMode)) ?? .surprise
    }
}

struct SelectionHistoryEntry: Codable, Equatable {
    var gameId: String
    var title: String
    var selectedAt: Date
}

extension SelectionFilters {
    func normalized() -> SelectionFilters {
        var copy = self
        copy.requiredCollection = copy.requiredCollection?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if copy.requiredCollection?.isEmpty == true {
            copy.requiredCollection = nil
        }

        copy.includedCategories = Set(copy.includedCategories.map(Self.normalizedCategory))
        copy.includedStorefronts = Set(copy.includedStorefronts.filter { $0 != .unknown })
        if let minimum = copy.minimumReviewPercentage, !(1...100).contains(minimum) {
            copy.minimumReviewPercentage = nil
        }
        copy.requiredLanguage = copy.requiredLanguage?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if copy.requiredLanguage?.isEmpty == true {
            copy.requiredLanguage = nil
        }
        return copy
    }

    private static func normalizedCategory(_ category: ProductCategory) -> ProductCategory {
        switch category {
        case .unknown:
            return .game
        case .dlc:
            return .other
        default:
            return category
        }
    }
}

extension SelectionPreferences {
    func normalized() -> SelectionPreferences {
        var copy = self
        copy.filters = copy.filters.normalized()
        if copy.randomPosition < 0 {
            copy.randomPosition = 0
        }
        copy.recentGameExclusionCount = max(0, copy.recentGameExclusionCount)
        copy.historyLimit = max(0, copy.historyLimit)
        return copy
    }
}

struct DotNetCompatibleRandom {
    private static let maxInt = 2_147_483_647
    private static let seedBase = 161_803_398
    private var seedArray = Array(repeating: 0, count: 56)
    private var inext = 0
    private var inextp = 21

    init(seed: Int) {
        let subtraction = seed == Int.min ? Int.max : abs(seed)
        var mj = Self.seedBase - subtraction
        if mj < 0 {
            mj += Self.maxInt
        }

        seedArray[55] = mj
        var mk = 1

        for i in 1..<55 {
            let ii = (21 * i) % 55
            seedArray[ii] = mk
            mk = mj - mk
            if mk < 0 {
                mk += Self.maxInt
            }
            mj = seedArray[ii]
        }

        for _ in 0..<4 {
            for i in 1..<56 {
                seedArray[i] -= seedArray[1 + ((i + 30) % 55)]
                if seedArray[i] < 0 {
                    seedArray[i] += Self.maxInt
                }
            }
        }
    }

    mutating func nextDouble() -> Double {
        Double(internalSample()) * (1.0 / Double(Self.maxInt))
    }

    private mutating func internalSample() -> Int {
        var next = inext + 1
        if next >= 56 {
            next = 1
        }

        var nextp = inextp + 1
        if nextp >= 56 {
            nextp = 1
        }

        var result = seedArray[next] - seedArray[nextp]
        if result == Self.maxInt {
            result -= 1
        }
        if result < 0 {
            result += Self.maxInt
        }

        seedArray[next] = result
        inext = next
        inextp = nextp
        return result
    }
}
