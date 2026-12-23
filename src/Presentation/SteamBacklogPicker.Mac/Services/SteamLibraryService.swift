import Foundation

struct SteamLibraryService {
    // Ordered by how well each picture fills a wide card.
    private static let pictures = [
        "header.jpg", "library_header.jpg", "capsule_616x353.jpg", "library_hero.jpg", "library_capsule.jpg", "library_600x900.jpg"
    ]

    private let fileManager: FileManager
    private let steamDirectoryOverride: URL?
    private let appNameResolver: SteamAppNameResolving
    private let now: () -> Date
    private let parser = VDFParser()

    init(
        fileManager: FileManager = .default,
        steamDirectory: URL? = nil,
        appNameResolver: SteamAppNameResolving = SteamAppNameResolver(),
        now: @escaping () -> Date = { Date() }
    ) {
        self.fileManager = fileManager
        steamDirectoryOverride = steamDirectory
        self.appNameResolver = appNameResolver
        self.now = now
    }

    func loadLibrary() throws -> [GameEntry] {
        guard let steamDirectory = findSteamDirectory() else {
            return []
        }

        let libraries = findLibraryFolders(steamDirectory: steamDirectory)
        let manifests = libraries.flatMap(loadManifests)
        let metadata = loadMetadata(steamDirectory: steamDirectory, manifestAppIds: Set(manifests.map(\.appId)))
        var entries: [UInt32: GameEntry] = [:]

        for manifest in manifests {
            entries[manifest.appId] = makeManifestEntry(manifest, steamDirectory: steamDirectory, metadata: metadata)
        }

        for app in metadata.apps.values where entries[app.appId] == nil {
            entries[app.appId] = makeAvailableEntry(
                app: app,
                steamDirectory: steamDirectory,
                libraries: libraries,
                collections: metadata.collections[app.appId] ?? []
            )
        }

        applyDynamicCollections(metadata.collectionDefinitions, entries: &entries)
        describeFromStore(&entries, metadata: metadata)

        return entries.values.sorted(by: compareLibraryEntries)
    }

    private func compareLibraryEntries(_ left: GameEntry, _ right: GameEntry) -> Bool {
        let titleComparison = left.title.localizedCaseInsensitiveCompare(right.title)
        if titleComparison != .orderedSame {
            return titleComparison == .orderedAscending
        }

        let storefrontComparison = storefrontRank(left.storefront) - storefrontRank(right.storefront)
        if storefrontComparison != 0 {
            return storefrontComparison < 0
        }

        let leftStoreId = left.steamAppId.map(String.init) ?? left.title.lowercased()
        let rightStoreId = right.steamAppId.map(String.init) ?? right.title.lowercased()
        let storeIdComparison = leftStoreId.localizedCaseInsensitiveCompare(rightStoreId)
        if storeIdComparison != .orderedSame {
            return storeIdComparison == .orderedAscending
        }

        return (left.steamAppId ?? 0) < (right.steamAppId ?? 0)
    }

    private func storefrontRank(_ storefront: Storefront) -> Int {
        switch storefront {
        case .unknown:
            return 0
        case .steam:
            return 1
        }
    }

    private func findSteamDirectory() -> URL? {
        if let steamDirectoryOverride {
            return steamDirectoryOverride
        }

        let candidates = [
            ProcessInfo.processInfo.environment["STEAM_PATH"].map(URL.init(fileURLWithPath:)),
            fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library")
                .appendingPathComponent("Application Support")
                .appendingPathComponent("Steam"),
            fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent(".steam")
                .appendingPathComponent("steam")
        ].compactMap { $0 }

        return candidates.first { candidate in
            fileManager.fileExists(atPath: candidate.appendingPathComponent("steamapps/libraryfolders.vdf").path)
        }
    }

    private func findLibraryFolders(steamDirectory: URL) -> [URL] {
        var libraries: [URL] = [steamDirectory]
        let libraryFoldersURL = steamDirectory.appendingPathComponent("steamapps/libraryfolders.vdf")

        guard
            let root = try? parser.parseFile(libraryFoldersURL),
            let libraryFolders = root.child("LibraryFolders")
        else {
            return libraries
        }

        collectLibraryPaths(from: libraryFolders).forEach { path in
            let url = URL(fileURLWithPath: path)
            if !libraries.contains(url) {
                libraries.append(url)
            }
        }

        return libraries
    }

    private func collectLibraryPaths(from node: VDFNode) -> [String] {
        var result: [String] = []

        for child in node.allChildren {
            if child.name.caseInsensitiveCompare("path") == .orderedSame || child.name.caseInsensitiveCompare("contentpath") == .orderedSame {
                if let value = child.value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    result.append(value)
                }
                continue
            }

            if UInt(child.name) != nil, let nested = child.child("path")?.value ?? child.child("contentpath")?.value {
                result.append(nested)
                continue
            }

            result.append(contentsOf: collectLibraryPaths(from: child))
        }

        return Array(NSOrderedSet(array: result)) as? [String] ?? result
    }

    private func loadManifests(in library: URL) -> [SteamManifest] {
        let steamApps = library.appendingPathComponent("steamapps")
        guard let enumerator = try? fileManager.contentsOfDirectory(at: steamApps, includingPropertiesForKeys: nil) else {
            return []
        }

        return enumerator.compactMap { manifestURL in
            guard manifestURL.lastPathComponent.hasPrefix("appmanifest_"), manifestURL.pathExtension == "acf" else {
                return nil
            }

            guard
                let root = try? parser.parseFile(manifestURL),
                let appState = root.child("AppState"),
                let appIdText = appState.child("appid")?.value,
                let appId = UInt32(appIdText)
            else {
                return nil
            }

            return SteamManifest(appId: appId, appState: appState, library: library)
        }
    }

    private func makeManifestEntry(_ manifest: SteamManifest, steamDirectory: URL, metadata: SteamMetadata) -> GameEntry {
        let appId = manifest.appId
        let appState = manifest.appState
        let appMetadata = metadata.app(appId)
        let title = appMetadata?.name
            ?? appState.child("name")?.value
            ?? appState.path("UserConfig", "name")?.value
            ?? "App \(appId)"
        let sizeOnDisk = appState.child("SizeOnDisk")?.value.flatMap(Int64.init)
        // Each file learns about a session at its own pace, so the newest answer wins.
        let lastPlayed = [
            SteamActivityReader.sessionDate(appState.child("LastPlayed")),
            SteamActivityReader.sessionDate(appState.path("UserConfig", "LastPlayed")),
            appMetadata?.lastPlayed
        ].compactMap { $0 }.max()
        let ownership = appMetadata?.ownershipType ?? .unknown
        let stateFlags = appState.child("StateFlags")?.value.flatMap(UInt32.init)
        let installState: InstallState = stateFlags.map { ($0 & 4) != 0 ? .installed : .available } ?? .unknown
        let tags = Array(metadata.collections[appId] ?? []).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        let artworkURLs = findHeroImages(appId: appId, steamDirectory: steamDirectory, library: manifest.library)

        return GameEntry(
            storefront: .steam,
            steamAppId: appId,
            title: title,
            ownershipType: ownership,
            installState: installState,
            productCategory: appMetadata?.category ?? .game,
            sizeOnDisk: sizeOnDisk,
            lastPlayed: lastPlayed,
            tags: tags,
            storeCategoryIds: appMetadata?.storeCategoryIds ?? [],
            deckCompatibility: appMetadata?.deckCompatibility ?? .unknown,
            supportedPlatforms: appMetadata?.supportedPlatforms ?? [],
            coverURL: artworkURLs.first,
            coverURLs: artworkURLs,
            playtimeMinutes: appMetadata?.playtimeMinutes,
            recentPlaytimeMinutes: appMetadata?.recentPlaytimeMinutes,
            achievements: appMetadata?.achievements,
            metadata: appMetadata?.store ?? GameMetadata()
        )
    }

    private func makeAvailableEntry(
        app: SteamAppMetadata,
        steamDirectory: URL,
        libraries: [URL],
        collections: Set<String>
    ) -> GameEntry {
        let tags = Array(collections).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        let coverLibrary = libraries.first ?? steamDirectory
        let artworkURLs = findHeroImages(appId: app.appId, steamDirectory: steamDirectory, library: coverLibrary)

        return GameEntry(
            storefront: .steam,
            steamAppId: app.appId,
            title: app.name ?? "App \(app.appId)",
            ownershipType: app.ownershipType,
            installState: .available,
            productCategory: app.category,
            sizeOnDisk: nil,
            lastPlayed: app.lastPlayed,
            tags: tags,
            storeCategoryIds: app.storeCategoryIds,
            deckCompatibility: app.deckCompatibility,
            supportedPlatforms: app.supportedPlatforms,
            coverURL: artworkURLs.first,
            coverURLs: artworkURLs,
            playtimeMinutes: app.playtimeMinutes,
            recentPlaytimeMinutes: app.recentPlaytimeMinutes,
            achievements: app.achievements,
            metadata: app.store
        )
    }

    private func findHeroImages(appId: UInt32, steamDirectory: URL, library: URL) -> [URL] {
        var urls: [URL] = []
        var seen = Set<URL>()

        for root in library == steamDirectory ? [steamDirectory] : [steamDirectory, library] {
            let cache = root.appendingPathComponent("appcache/librarycache")
            let folders = findPictureFolders(cache.appendingPathComponent(String(appId)))
            for picture in Self.pictures {
                // Older clients kept every picture in one folder.
                let candidates = [cache.appendingPathComponent("\(appId)_\(picture)")]
                    + folders.map { $0.appendingPathComponent(picture) }
                for url in candidates where fileManager.fileExists(atPath: url.path) && seen.insert(url).inserted {
                    urls.append(url)
                }
            }
        }

        let remoteCandidates = [
            "https://cdn.cloudflare.steamstatic.com/steam/apps/\(appId)/header.jpg",
            "https://cdn.cloudflare.steamstatic.com/steam/apps/\(appId)/capsule_616x353.jpg",
            "https://steamdb.info/static/cdn/steam/apps/\(appId)/header.jpg",
            "https://cdn.cloudflare.steamstatic.com/steam/apps/\(appId)/library_600x900.jpg"
        ]
        for value in remoteCandidates {
            if let url = URL(string: value), seen.insert(url).inserted {
                urls.append(url)
            }
        }

        return urls
    }

    /// The folder of the app and the ones inside it, newest first. Newer pictures have one each, named after their version.
    private func findPictureFolders(_ folder: URL) -> [URL] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .contentModificationDateKey]
        guard let children = try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys) else {
            return []
        }

        let versions = children.compactMap { child -> (url: URL, modified: Date)? in
            guard let values = try? child.resourceValues(forKeys: Set(keys)), values.isDirectory == true else { return nil }
            return (child, values.contentModificationDate ?? .distantPast)
        }
        return [folder] + versions.sorted { $0.modified > $1.modified }.map(\.url)
    }

    private func applyDynamicCollections(
        _ definitions: [SteamCollectionDefinition],
        entries: inout [UInt32: GameEntry]
    ) {
        guard !definitions.isEmpty, !entries.isEmpty else {
            return
        }

        for definition in definitions {
            for appId in definition.explicitAppIds {
                addCollection(definition.name, to: appId, entries: &entries)
            }

            guard let filterSpec = definition.filterSpec else {
                continue
            }

            for (appId, entry) in entries where !definition.explicitAppIds.contains(appId) {
                if matchesCollection(entry: entry, filterSpec: filterSpec) {
                    addCollection(definition.name, to: appId, entries: &entries)
                }
            }
        }
    }

    private func addCollection(_ name: String, to appId: UInt32, entries: inout [UInt32: GameEntry]) {
        guard var entry = entries[appId], !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        if !entry.tags.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            entry.tags.append(name)
            entry.tags.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            entries[appId] = entry
        }
    }

    private func matchesCollection(entry: GameEntry, filterSpec: SteamCollectionFilterSpec) -> Bool {
        for group in filterSpec.groups {
            if group.options.isEmpty {
                continue
            }

            let groupMatch = group.acceptUnion
                ? group.options.contains { matchesFilterOption(entry: entry, option: $0) }
                : group.options.allSatisfy { matchesFilterOption(entry: entry, option: $0) }

            if !groupMatch {
                return false
            }
        }

        return true
    }

    private func matchesFilterOption(entry: GameEntry, option: Int) -> Bool {
        switch option {
        case 1:
            return entry.installState == .installed
        case 3:
            return supportsVr(entry.storeCategoryIds)
        case 7:
            return entry.storeCategoryIds.contains(2)
        case 8:
            return entry.storeCategoryIds.contains { [1, 9, 38, 48, 49].contains($0) }
        case 13:
            return entry.deckCompatibility == .verified || entry.deckCompatibility == .playable
        default:
            return false
        }
    }

    private func supportsVr(_ categoryIds: [Int]) -> Bool {
        categoryIds.contains { categoryId in
            switch categoryId {
            case 31, 52, 53, 54:
                return true
            default:
                return false
            }
        }
    }

    /// Asks the store about the apps that this computer knows only by their number or cannot tell apart from a game.
    private func describeFromStore(_ entries: inout [UInt32: GameEntry], metadata: SteamMetadata) {
        let incomplete = entries.filter { appId, entry in
            entry.title == "App \(appId)" || metadata.app(appId)?.type == nil
        }
        guard !incomplete.isEmpty else {
            return
        }

        for (appId, app) in appNameResolver.describeApps(Set(incomplete.keys)) {
            if entries[appId]?.title == "App \(appId)" {
                entries[appId]?.title = app.name
            }
            if metadata.app(appId)?.type == nil {
                entries[appId]?.productCategory = .fromSteamType(app.type)
            }
        }
    }
}

private struct SteamManifest {
    var appId: UInt32
    var appState: VDFNode
    var library: URL
}

private struct SteamMetadata {
    var currentUserId: String?
    var apps: [UInt32: SteamAppMetadata] = [:]
    var appInfo: [UInt32: SteamAppInfoMetadata] = [:]
    var activity: [UInt32: AppActivity] = [:]
    var collections: [UInt32: Set<String>] = [:]
    var collectionDefinitions: [SteamCollectionDefinition] = []

    /// Apps outside the profile, such as the ones another account installed, are known only by their store data.
    func app(_ appId: UInt32) -> SteamAppMetadata? {
        if let app = apps[appId] {
            return app
        }
        guard let info = appInfo[appId] else {
            return nil
        }
        var app = SteamAppMetadata(appId: appId, name: nil, type: nil, isFamilyShared: false)
        app.apply(info)
        return app
    }
}

private struct SteamAppMetadata {
    var appId: UInt32
    var name: String?
    var type: String?
    var isFamilyShared: Bool
    var ownershipType: OwnershipType = .unknown
    var storeCategoryIds: [Int] = []
    var deckCompatibility: SteamDeckCompatibility = .unknown
    var supportedPlatforms: Set<SteamPlatform> = []
    var store = GameMetadata()
    var playtimeMinutes: Int?
    var recentPlaytimeMinutes: Int?
    var lastPlayed: Date?
    var achievements: AchievementProgress?

    var category: ProductCategory {
        ProductCategory.fromSteamType(type)
    }

    mutating func apply(_ info: SteamAppInfoMetadata) {
        if info.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
            name = info.name
        }
        if info.type?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false {
            type = info.type
        }
        if !info.storeCategoryIds.isEmpty {
            storeCategoryIds = info.storeCategoryIds
        }
        if info.deckCompatibility != .unknown {
            deckCompatibility = info.deckCompatibility
        }
        if !info.supportedPlatforms.isEmpty {
            supportedPlatforms = info.supportedPlatforms
        }
        store = info.store
    }
}

private struct SteamCollectionDefinition {
    var id: String
    var name: String
    var explicitAppIds: Set<UInt32>
    var filterSpec: SteamCollectionFilterSpec?
    var timestamp: Int64
}

private struct SteamCollectionFilterSpec {
    var groups: [SteamCollectionFilterGroup]
}

private struct SteamCollectionFilterGroup {
    var options: [Int]
    var acceptUnion: Bool
}

private extension SteamLibraryService {
    func loadMetadata(steamDirectory: URL, manifestAppIds: Set<UInt32>) -> SteamMetadata {
        let steamId = parseFile(steamDirectory.appendingPathComponent("config/loginusers.vdf"))?
            .child("users")
            .flatMap(findMostRecentUser)
        let candidates = steamId.map(userDirectoryCandidates) ?? []

        var metadata = SteamMetadata(currentUserId: steamId)
        for candidate in candidates {
            mergeLocalConfig(steamDirectory: steamDirectory, candidate: candidate, metadata: &metadata)
            mergeSharedConfig(steamDirectory: steamDirectory, candidate: candidate, metadata: &metadata)
            mergeLibraryCache(steamDirectory: steamDirectory, candidate: candidate, metadata: &metadata)
            mergeCloudCollections(steamDirectory: steamDirectory, candidate: candidate, metadata: &metadata)
        }
        mergeAppInfo(steamDirectory: steamDirectory, manifestAppIds: manifestAppIds, metadata: &metadata)
        applyActivity(to: &metadata)
        for candidate in candidates {
            mergeAchievements(steamDirectory: steamDirectory, candidate: candidate, metadata: &metadata)
        }
        return metadata
    }

    func parseFile(_ url: URL) -> VDFNode? {
        return try? parser.parseFile(url)
    }

    func findMostRecentUser(in users: VDFNode) -> String? {
        let explicit = users.allChildren.first { user in
            UInt64(user.name) != nil && user.child("MostRecent")?.value == "1"
        }
        if let explicit {
            return explicit.name
        }

        return users.allChildren.filter { UInt64($0.name) != nil }.max { left, right in
            let leftTimestamp = Int(left.child("Timestamp")?.value ?? "") ?? 0
            let rightTimestamp = Int(right.child("Timestamp")?.value ?? "") ?? 0
            return leftTimestamp < rightTimestamp
        }?.name
    }

    func userDirectoryCandidates(steamId: String) -> [String] {
        var candidates = [steamId]
        if let value = UInt64(steamId) {
            candidates.append(String(value & 0xFFFFFFFF))
        }
        return Array(NSOrderedSet(array: candidates)) as? [String] ?? candidates
    }

    func mergeLocalConfig(steamDirectory: URL, candidate: String, metadata: inout SteamMetadata) {
        guard
            let root = parseFile(steamDirectory.appendingPathComponent("userdata/\(candidate)/config/localconfig.vdf")),
            let store = root.child("UserLocalConfigStore")
        else {
            return
        }

        let appsNodes = store.descendants(named: "apps")
        SteamActivityReader.collect(from: appsNodes, now: now(), into: &metadata.activity)
        for (appId, record) in metadata.activity where record.wasPlayed {
            upsertApp(appId, metadata: &metadata)
        }

        for appNode in findLargestNumericChildrenNode(in: appsNodes)?.allChildren ?? [] {
            guard let appId = UInt32(appNode.name) else { continue }
            var app = metadata.apps[appId] ?? SteamAppMetadata(appId: appId, name: nil, type: nil, isFamilyShared: false)
            app.name = appNode.child("name")?.value ?? app.name
            app.type = appNode.child("AppType")?.value ?? appNode.child("type")?.value ?? app.type
            app.isFamilyShared = appNode.child("IsSubscribedFromFamilySharing")?.value.flatMap(parseBool) ?? false
            let owned = ["is_owned", "owned", "IsSubscribed"].contains { key in
                appNode.child(key)?.value.flatMap(parseBool) == true
            }
            app.ownershipType = app.isFamilyShared ? .familyShared : (owned ? .owned : .unknown)
            metadata.apps[appId] = app
        }
    }

    func mergeSharedConfig(steamDirectory: URL, candidate: String, metadata: inout SteamMetadata) {
        guard
            let root = parseFile(steamDirectory.appendingPathComponent("userdata/\(candidate)/7/remote/sharedconfig.vdf")),
            let store = root.child("UserRoamingConfigStore")
        else {
            return
        }

        let tagLookup = buildTagLookup(store: store)
        if let apps = store.child("apps") {
            for appNode in apps.allChildren {
                guard let appId = UInt32(appNode.name) else { continue }
                upsertApp(appId, metadata: &metadata)
                guard let tags = appNode.child("tags") else { continue }
                for tagNode in tags.allChildren {
                    let name = tagLookup[tagNode.name] ?? tagNode.value ?? tagNode.child("tag")?.value ?? tagNode.name
                    metadata.collections[appId, default: []].insert(name)
                }
            }
        }

        if let collections = store.child("collections") {
            for collection in collections.allChildren {
                guard let name = collection.child("display_name")?.value
                    ?? collection.child("name")?.value
                    ?? collection.child("custom_name")?.value
                    ?? collection.child("localized_name")?.value
                    ?? collection.value,
                    !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                else {
                    continue
                }

                for appId in collectAppIds(from: collection) {
                    upsertApp(appId, metadata: &metadata)
                    metadata.collections[appId, default: []].insert(name)
                }
            }
        }
    }

    func mergeLibraryCache(steamDirectory: URL, candidate: String, metadata: inout SteamMetadata) {
        let cacheDirectory = steamDirectory.appendingPathComponent("userdata/\(candidate)/config/librarycache")
        guard let files = try? fileManager.contentsOfDirectory(at: cacheDirectory, includingPropertiesForKeys: nil) else {
            return
        }

        for file in files where file.pathExtension == "json" {
            guard let appId = UInt32(file.deletingPathExtension().lastPathComponent) else {
                continue
            }

            var app = metadata.apps[appId] ?? SteamAppMetadata(appId: appId, name: nil, type: nil, isFamilyShared: false)
            if let data = try? Data(contentsOf: file),
               let json = try? JSONSerialization.jsonObject(with: data) {
                app.name = findString(in: json, keys: ["name", "strName", "app_name", "display_name"]) ?? app.name
                app.type = findString(in: json, keys: ["app_type", "AppType", "type"]) ?? app.type
                let family = findBool(in: json, keys: ["IsSubscribedFromFamilySharing"])
                let owned = findBool(in: json, keys: ["is_owned", "owned", "IsSubscribed"])
                if family == true { app.ownershipType = .familyShared }
                else if owned == true, app.ownershipType == .unknown { app.ownershipType = .owned }
            }
            metadata.apps[appId] = app
        }
    }

    func mergeAppInfo(steamDirectory: URL, manifestAppIds: Set<UInt32>, metadata: inout SteamMetadata) {
        metadata.appInfo = SteamAppInfoParser().parseAppMetadata(
            from: steamDirectory.appendingPathComponent("appcache/appinfo.vdf"),
            limitedTo: manifestAppIds.union(metadata.apps.keys)
        )
        for (appId, info) in metadata.appInfo {
            metadata.apps[appId]?.apply(info)
        }
    }

    /// Steam syncs playtime for the whole account. Once it has recorded anything, a missing record means "never opened".
    /// Without any record there is nothing to conclude, so the playtime stays unknown.
    func applyActivity(to metadata: inout SteamMetadata) {
        let accountHasActivity = metadata.activity.values.contains(where: \.wasPlayed)
        for appId in metadata.apps.keys {
            let record = metadata.activity[appId]
            let wasPlayed = record?.wasPlayed ?? false
            metadata.apps[appId]?.playtimeMinutes = record?.playtimeMinutes ?? (accountHasActivity && !wasPlayed ? 0 : nil)
            metadata.apps[appId]?.recentPlaytimeMinutes = record?.recentPlaytimeMinutes
            metadata.apps[appId]?.lastPlayed = record?.lastPlayed
        }
    }

    func mergeAchievements(steamDirectory: URL, candidate: String, metadata: inout SteamMetadata) {
        // This single file covers the whole library and grows well past the per-app documents next to it.
        let maximumBytes = 64 * 1024 * 1024
        let url = steamDirectory
            .appendingPathComponent("userdata/\(candidate)/config/librarycache/achievement_progress.json")
        guard
            let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maximumBytes,
            let data = try? Data(contentsOf: url)
        else {
            return
        }

        for (appId, progress) in SteamActivityReader.achievements(from: data) {
            metadata.apps[appId]?.achievements = progress
        }
    }

    func mergeCloudCollections(steamDirectory: URL, candidate: String, metadata: inout SteamMetadata) {
        let url = steamDirectory
            .appendingPathComponent("userdata/\(candidate)/config/cloudstorage/cloud-storage-namespace-1.json")

        guard
            let data = try? Data(contentsOf: url),
            let root = try? JSONSerialization.jsonObject(with: data) as? [Any]
        else {
            return
        }

        var byId = Dictionary(uniqueKeysWithValues: metadata.collectionDefinitions.map { ($0.id.lowercased(), $0) })

        for item in root {
            guard
                let pair = item as? [Any],
                pair.count == 2,
                let key = pair[0] as? String,
                key.lowercased().hasPrefix("user-collections"),
                let payload = pair[1] as? [String: Any],
                let rawValue = payload["value"] as? String,
                let valueData = rawValue.data(using: .utf8),
                let collection = try? JSONSerialization.jsonObject(with: valueData) as? [String: Any],
                let id = collection["id"] as? String,
                !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else {
                continue
            }

            let timestamp = payload["timestamp"] as? Int64
                ?? (payload["timestamp"] as? NSNumber)?.int64Value
                ?? 0
            let name = (collection["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedName = name?.isEmpty == false ? name! : id
            let explicitAppIds = parseAppIdSet(collection["added"])
            let filterSpec = parseFilterSpec(collection["filterSpec"])
            let definition = SteamCollectionDefinition(
                id: id,
                name: resolvedName,
                explicitAppIds: explicitAppIds,
                filterSpec: filterSpec,
                timestamp: timestamp
            )

            let collectionKey = id.lowercased()
            if let existing = byId[collectionKey], existing.timestamp >= timestamp {
                continue
            }

            byId[collectionKey] = definition
        }

        metadata.collectionDefinitions = byId.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func upsertApp(_ appId: UInt32, metadata: inout SteamMetadata) {
        if metadata.apps[appId] == nil {
            metadata.apps[appId] = SteamAppMetadata(appId: appId, name: nil, type: nil, isFamilyShared: false)
        }
    }

    func buildTagLookup(store: VDFNode) -> [String: String] {
        guard let tags = store.child("tags") else { return [:] }
        var lookup: [String: String] = [:]
        for tagNode in tags.allChildren {
            if let name = tagNode.value ?? tagNode.child("tag")?.value, !name.isEmpty {
                lookup[tagNode.name] = name
            }
        }
        return lookup
    }

    func findLargestNumericChildrenNode(in nodes: [VDFNode]) -> VDFNode? {
        func count(_ node: VDFNode) -> Int { node.children.keys.filter { UInt32($0) != nil }.count }
        return nodes.max { count($0) < count($1) }
    }

    func collectAppIds(from node: VDFNode, inMembershipContext: Bool = false) -> Set<UInt32> {
        let membershipNames: Set<String> = [
            "apps", "appids", "app_ids", "added", "add", "members", "children",
            "included", "includedapps", "app_list", "applist", "appidslist", "appidlist"
        ]
        let currentIsMembership = inMembershipContext || membershipNames.contains(node.name.lowercased())
        var result = Set<UInt32>()

        if currentIsMembership, let value = node.value, let appId = UInt32(value) {
            result.insert(appId)
        }

        for child in node.allChildren {
            if currentIsMembership,
               child.value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false,
               let appId = UInt32(child.name) {
                result.insert(appId)
            }
            result.formUnion(collectAppIds(from: child, inMembershipContext: currentIsMembership))
        }

        return result
    }

    func parseAppIdSet(_ value: Any?) -> Set<UInt32> {
        guard let array = value as? [Any] else {
            return []
        }

        var result = Set<UInt32>()
        for item in array {
            if let number = jsonNumber(item) {
                result.insert(number.uint32Value)
            }
        }
        return result
    }

    func parseFilterSpec(_ value: Any?) -> SteamCollectionFilterSpec? {
        guard
            let dictionary = value as? [String: Any],
            let groups = dictionary["filterGroups"] as? [Any]
        else {
            return nil
        }

        let parsedGroups = groups.compactMap { item -> SteamCollectionFilterGroup? in
            guard let group = item as? [String: Any] else {
                return nil
            }

            let options = (group["rgOptions"] as? [Any] ?? []).compactMap { option -> Int? in
                jsonNumber(option)?.intValue
            }

            guard !options.isEmpty else {
                return nil
            }

            let acceptUnion = (group["bAcceptUnion"] as? Bool)
                ?? false
            return SteamCollectionFilterGroup(options: options, acceptUnion: acceptUnion)
        }

        return parsedGroups.isEmpty ? nil : SteamCollectionFilterSpec(groups: parsedGroups)
    }

    func jsonNumber(_ value: Any) -> NSNumber? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
            return nil
        }
        return number
    }

    func parseBool(_ value: String) -> Bool? {
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes":
            return true
        case "0", "false", "no":
            return false
        default:
            return nil
        }
    }

    func findString(in json: Any, keys: Set<String>) -> String? {
        if let dictionary = json as? [String: Any] {
            for key in keys {
                if let value = dictionary[key] as? String, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return value
                }
            }
            for value in dictionary.values {
                if let found = findString(in: value, keys: keys) {
                    return found
                }
            }
        } else if let array = json as? [Any] {
            for value in array {
                if let found = findString(in: value, keys: keys) {
                    return found
                }
            }
        }
        return nil
    }

    func findBool(in json: Any, keys: Set<String>) -> Bool? {
        if let dictionary = json as? [String: Any] {
            for key in keys {
                if let value = dictionary[key] as? Bool {
                    return value
                }
                if let value = dictionary[key] as? String, let parsed = parseBool(value) {
                    return parsed
                }
                if let value = dictionary[key] as? NSNumber {
                    return value.boolValue
                }
            }
            for value in dictionary.values {
                if let found = findBool(in: value, keys: keys) {
                    return found
                }
            }
        } else if let array = json as? [Any] {
            for value in array {
                if let found = findBool(in: value, keys: keys) {
                    return found
                }
            }
        }
        return nil
    }
}
