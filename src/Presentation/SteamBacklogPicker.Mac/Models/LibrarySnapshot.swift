import Foundation

/// The library as far as it is known, and what is still missing from it.
/// The rules about the family are the ones of the Windows and Linux apps.
struct LibrarySnapshot: Equatable, Sendable {
    /// The Steam account that uses this computer, or `SteamAccount.local`.
    var profile = SteamAccount.local
    /// The account whose library this is. It differs from the profile when someone else connected.
    var account = SteamAccount.local
    var games: [GameEntry] = []
    /// Apps that no file on this computer names.
    var unnamed = Set<UInt32>()
    /// Apps that no file on this computer tells apart from a game.
    var untyped = Set<UInt32>()

    /// The apps that only the store can describe, installed ones first.
    var undescribed: [UInt32] {
        let pending = games.filter { game in
            game.steamAppId.map { unnamed.contains($0) || untyped.contains($0) } ?? false
        }
        return (pending.filter { $0.installState == .installed } + pending.filter { $0.installState != .installed })
            .compactMap(\.steamAppId)
    }

    /// The library that another account sees here. Collections and activity belong to the profile, so only the installed games stay.
    func seen(by account: String) -> LibrarySnapshot {
        guard account != profile else { return self }
        var result = self
        result.account = account
        result.games = games.filter { $0.installState == .installed }.map { game in
            var game = game
            game.ownershipType = .unknown
            game.tags = []
            game.playtimeMinutes = nil
            game.recentPlaytimeMinutes = nil
            game.lastPlayed = nil
            game.achievements = nil
            return game
        }
        return result
    }

    /// Takes the games of an earlier reading. That reading was kept before the store answered,
    /// so what stands in for a name or for a type counts as missing again.
    mutating func restore(_ earlier: [GameEntry]) {
        games = earlier.map { game in
            var game = game
            game.installState = .unknown
            game.ownershipType = .unknown
            return game
        }
        for game in games {
            guard let appId = game.steamAppId else { continue }
            if game.title == "App \(appId)" {
                unnamed.insert(appId)
            }
            if game.productCategory == SteamLibraryService.categoryWithoutType {
                untyped.insert(appId)
            }
        }
    }

    /// Adds the games of the family and tells whose they are. Returns the apps that only the family has.
    mutating func merge(_ evidence: FamilyEvidence) -> Set<UInt32> {
        switch evidence {
        case let .current(family):
            return merge(family, provesRights: true)
        case let .outdated(family, _):
            return merge(family, provesRights: false)
        case .denied:
            forgetSharedGames()
            return []
        case .unavailable:
            return []
        }
    }

    private mutating func merge(_ family: FamilyLibrary, provesRights: Bool) -> Set<UInt32> {
        // The answer covers the whole family, so it replaces what the files of this computer say about sharing.
        forgetSharedGames()
        guard family.hasFamily else { return [] }

        let hasActivity = account == profile && games.contains { $0.playtimeMinutes != nil }
        var positions: [UInt32: Int] = [:]
        for (index, game) in games.enumerated() {
            if let appId = game.steamAppId {
                positions[appId] = index
            }
        }
        var borrowed = Set<UInt32>()
        for app in family.apps where app.appId != 0 && app.access != .excluded {
            if positions[app.appId] == nil {
                positions[app.appId] = games.count
                // The profile records every app that the account opened, borrowed ones included, so absence means "never opened".
                games.append(.available(app.appId, playtimeMinutes: hasActivity ? 0 : nil))
                unnamed.insert(app.appId)
                untyped.insert(app.appId)
                borrowed.insert(app.appId)
            }
            guard let index = positions[app.appId] else { continue }
            if provesRights {
                games[index].ownershipType = app.access == .owned ? .owned : app.access == .shared ? .familyShared : .unknown
            } else if games[index].ownershipType != .owned {
                games[index].ownershipType = .unknown
            }
            if !app.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                games[index].title = app.name
                unnamed.remove(app.appId)
            }
            if let category = ProductCategory.fromSteamType(app.type) {
                games[index].productCategory = category
                untyped.remove(app.appId)
            }
        }
        sort()
        return borrowed
    }

    private mutating func forgetSharedGames() {
        for index in games.indices where games[index].ownershipType == .familyShared {
            games[index].ownershipType = .unknown
        }
    }

    /// Fills in what the store knows, only where this computer had no answer of its own.
    mutating func describe(_ apps: [UInt32: SteamAppDescription]) {
        guard !apps.isEmpty else { return }
        for index in games.indices {
            guard let appId = games[index].steamAppId, let app = apps[appId] else { continue }
            if unnamed.contains(appId) {
                games[index].title = app.name
            }
            if untyped.contains(appId), let category = ProductCategory.fromSteamType(app.type) {
                games[index].productCategory = category
            }
        }
        sort()
    }

    mutating func sort() {
        games.sort(by: Self.precedes)
    }

    private static func precedes(_ left: GameEntry, _ right: GameEntry) -> Bool {
        let titles = left.title.localizedCaseInsensitiveCompare(right.title)
        guard titles == .orderedSame else { return titles == .orderedAscending }
        // The other apps compare the numbers of equal titles as text.
        return left.steamAppId.map(String.init) ?? "" < right.steamAppId.map(String.init) ?? ""
    }
}
