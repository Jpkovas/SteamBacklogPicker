import Foundation

struct SteamAppDescription: Equatable {
    let name: String
    /// Spelled as in the store data that Steam keeps on this computer.
    let type: String?
}

/// What Steam said about a group of apps. One that it does not know is simply missing.
struct SteamAppAnswers: Equatable {
    var apps: [UInt32: SteamAppDescription] = [:]
    /// Whether every app got an answer, even if only "unknown".
    var isComplete = true
    /// Whether nobody answered about any of them, as without a network.
    var isSilent = false
}

protocol SteamAppNameResolving {
    func describeApps(_ appIds: Set<UInt32>) -> SteamAppAnswers
    /// What earlier answers told, no matter how old. Asks nobody.
    func recallApps(_ appIds: Set<UInt32>) -> [UInt32: SteamAppDescription]
}

extension SteamAppNameResolving {
    func recallApps(_ appIds: Set<UInt32>) -> [UInt32: SteamAppDescription] { [:] }
}

/// Steam's services number the types that the store data on this computer spells out.
enum SteamAppType {
    private static let names = [1: "game", 2: "application", 4: "tool", 8: "demo", 32: "dlc", 2048: "video", 8192: "music", 16384: "series"]

    static func name(_ number: Int) -> String {
        names[number] ?? "other"
    }
}

struct SteamAppNameResolver: SteamAppNameResolving {
    private static let batchSize = 100

    private let fileManager: FileManager
    private let cacheURL: URL
    private let language: String
    private let cacheTTL: TimeInterval
    private let now: () -> Date
    private let isCancelled: () -> Bool
    private let sessionConfiguration: () -> URLSessionConfiguration
    private let timeout: TimeInterval
    private let maximumConcurrentRequests: Int

    init(fileManager: FileManager = .default, cacheURL: URL? = nil,
         language: String = "english", cacheTTL: TimeInterval = 7 * 24 * 60 * 60,
         now: @escaping () -> Date = Date.init, isCancelled: @escaping () -> Bool = { false },
         timeout: TimeInterval = 25, maximumConcurrentRequests: Int = 4,
         sessionConfiguration: @escaping () -> URLSessionConfiguration = { .ephemeral }) {
        self.fileManager = fileManager
        self.language = language.lowercased()
        self.cacheTTL = max(0, cacheTTL)
        self.now = now
        self.isCancelled = isCancelled
        self.timeout = max(0, timeout)
        self.maximumConcurrentRequests = max(1, min(8, maximumConcurrentRequests))
        self.sessionConfiguration = sessionConfiguration
        self.cacheURL = cacheURL ?? AppFiles.directory(fileManager: fileManager)
            .appendingPathComponent("steam-app-names.json", isDirectory: false)
    }

    private struct CacheEntry: Codable {
        let name: String
        /// Missing in the entries of earlier versions.
        let type: String?
        let language: String
        let fetchedAt: Date
    }

    func describeApps(_ appIds: Set<UInt32>) -> SteamAppAnswers {
        guard !appIds.isEmpty, !isCancelled() else { return SteamAppAnswers(isComplete: appIds.isEmpty) }
        let timestamp = now()
        // Old entries stay in the file until newer ones replace them: this group may be the only one that gets an answer.
        var cache = loadCache()
        var result = find(appIds, in: cache) { entry in
            let age = timestamp.timeIntervalSince(entry.fetchedAt)
            return age >= 0 && age < cacheTTL
        }
        let incomplete = appIds.filter { result[$0]?.type == nil }
        guard !incomplete.isEmpty else { return SteamAppAnswers(apps: result) }
        let fetched = fetchDescriptions(of: incomplete)
        for (appId, app) in fetched.apps {
            result[appId] = app
            cache[cacheKey(appId)] = CacheEntry(name: app.name, type: app.type, language: language, fetchedAt: timestamp)
        }
        if !fetched.apps.isEmpty { saveCache(cache) }
        return SteamAppAnswers(
            apps: result,
            isComplete: fetched.answered.isSuperset(of: incomplete),
            isSilent: fetched.answered.isEmpty
        )
    }

    func recallApps(_ appIds: Set<UInt32>) -> [UInt32: SteamAppDescription] {
        appIds.isEmpty ? [:] : find(appIds, in: loadCache()) { _ in true }
    }

    private func find(
        _ appIds: Set<UInt32>, in cache: [String: CacheEntry], where isUsable: (CacheEntry) -> Bool
    ) -> [UInt32: SteamAppDescription] {
        var result: [UInt32: SteamAppDescription] = [:]
        for appId in appIds {
            if let entry = cache[cacheKey(appId)], entry.language == language, isUsable(entry) {
                result[appId] = SteamAppDescription(name: entry.name, type: entry.type)
            }
        }
        return result
    }

    private func cacheKey(_ appId: UInt32) -> String { "\(language):\(appId)" }

    private func loadCache() -> [String: CacheEntry] {
        guard let data = try? Data(contentsOf: cacheURL),
              data.count <= 16 * 1024 * 1024,
              let cache = try? JSONDecoder().decode([String: CacheEntry].self, from: data) else { return [:] }
        return cache
    }

    private func saveCache(_ cache: [String: CacheEntry]) {
        guard let data = try? JSONEncoder().encode(cache) else { return }
        do {
            try fileManager.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: cacheURL, options: .atomic)
        } catch {
            // A cache write failure must not prevent library loading.
        }
    }

    private func fetchDescriptions(of appIds: Set<UInt32>) -> StoreAnswers {
        let configuration = sessionConfiguration()
        configuration.timeoutIntervalForRequest = min(8, timeout)
        configuration.timeoutIntervalForResource = timeout
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let deadline = DispatchTime.now() + timeout

        let ids = appIds.sorted()
        let batches = stride(from: 0, to: ids.count, by: Self.batchSize).map { ids[$0..<min($0 + Self.batchSize, ids.count)] }
        let together = ask(batches.compactMap(batchQuery), in: session, until: deadline)
        // The batch service is undocumented and may refuse one day. The store takes one app per request and limits how many it answers.
        let refused = ids.filter { !together.answered.contains($0) }
        let alone = ask(refused.compactMap(singleQuery), in: session, until: deadline)
        return StoreAnswers(
            apps: together.apps.merging(alone.apps) { batch, _ in batch },
            answered: together.answered.union(alone.answered)
        )
    }

    private func ask(_ queries: [StoreQuery], in session: URLSession, until deadline: DispatchTime) -> StoreAnswers {
        let work = NameResolutionWork(queries: queries)
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = maximumConcurrentRequests
        for _ in 0..<min(maximumConcurrentRequests, queries.count) {
            queue.addOperation {
                while !isCancelled(), DispatchTime.now() < deadline, let query = work.next() {
                    let completed = DispatchSemaphore(value: 0)
                    let task = session.dataTask(with: query.url) { data, response, error in
                        defer { completed.signal() }
                        guard error == nil, let response = response as? HTTPURLResponse,
                              (200..<300).contains(response.statusCode), let data,
                              data.count <= 2 * 1024 * 1024,
                              let apps = query.read(data) else { return }
                        work.record(apps, to: query)
                    }
                    task.resume()
                    while !isCancelled(), DispatchTime.now() < deadline {
                        if completed.wait(timeout: min(deadline, .now() + 0.1)) == .success { break }
                    }
                    task.cancel()
                }
            }
        }
        queue.waitUntilAllOperationsAreFinished()
        // Close under the same lock used by callbacks before returning an immutable snapshot.
        return work.finish()
    }

    private func batchQuery(_ appIds: ArraySlice<UInt32>) -> StoreQuery? {
        // This service numbers the languages that the store spells out.
        let languageNumber = language == "brazilian" ? 22 : 0
        var components = URLComponents(string: "https://api.steampowered.com/ICommunityService/GetApps/v1/")
        components?.queryItems = [URLQueryItem(
            name: "input_json",
            value: #"{"appids":[\#(appIds.map(String.init).joined(separator: ","))],"language":\#(languageNumber)}"#
        )]
        return components?.url.map { url in
            StoreQuery(appIds: Array(appIds), url: url) { data in
                guard let answer = try? JSONDecoder().decode(BatchAnswer.self, from: data) else { return nil }
                return answer.response.apps.map { app in
                    (app.appid, app.name, app.app_type.map(SteamAppType.name))
                }
            }
        }
    }

    private func singleQuery(_ appId: UInt32) -> StoreQuery? {
        var components = URLComponents(string: "https://store.steampowered.com/api/appdetails")
        components?.queryItems = [URLQueryItem(name: "appids", value: String(appId)),
                                  URLQueryItem(name: "filters", value: "basic"),
                                  URLQueryItem(name: "l", value: language)]
        return components?.url.map { url in
            StoreQuery(appIds: [appId], url: url) { data in
                guard let answer = try? JSONDecoder().decode([String: SingleAnswer].self, from: data)[String(appId)] else { return nil }
                return [(appId, answer.data?.name, answer.data?.type)]
            }
        }
    }
}

private struct BatchAnswer: Decodable {
    struct Response: Decodable { let apps: [App] }
    struct App: Decodable {
        let appid: UInt32
        let name: String?
        let app_type: Int?
    }

    let response: Response
}

private struct SingleAnswer: Decodable {
    struct App: Decodable {
        let name: String?
        let type: String?
    }

    let data: App?
}

private struct StoreQuery {
    let appIds: [UInt32]
    let url: URL
    /// Nil when the data is not an answer at all, which is not the same as an unknown app.
    let read: (Data) -> [(appId: UInt32, name: String?, type: String?)]?
}

private struct StoreAnswers {
    var apps: [UInt32: SteamAppDescription] = [:]
    var answered = Set<UInt32>()
}

private final class NameResolutionWork: @unchecked Sendable {
    private let lock = NSLock()
    private let queries: [StoreQuery]
    private var position = 0
    private var answers = StoreAnswers()
    private var closed = false

    init(queries: [StoreQuery]) { self.queries = queries }

    func next() -> StoreQuery? {
        lock.lock()
        defer { lock.unlock() }
        guard !closed, position < queries.count else { return nil }
        defer { position += 1 }
        return queries[position]
    }

    func record(_ apps: [(appId: UInt32, name: String?, type: String?)], to query: StoreQuery) {
        lock.lock()
        defer { lock.unlock() }
        guard !closed else { return }
        answers.answered.formUnion(query.appIds)
        for app in apps where query.appIds.contains(app.appId) {
            guard let name = app.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { continue }
            answers.apps[app.appId] = SteamAppDescription(name: name, type: app.type)
        }
    }

    func finish() -> StoreAnswers {
        lock.lock()
        defer { lock.unlock() }
        closed = true
        return answers
    }
}
