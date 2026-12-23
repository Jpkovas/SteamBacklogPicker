import Foundation

/// Reads the library of this computer, then completes it with what only Steam can tell.
struct LibrarySynchronizer: Sendable {
    enum Update: Sendable {
        /// The library, and the part of it that needs no family. Both carry the names found so far.
        case library(LibrarySnapshot, files: LibrarySnapshot)
        case names(done: Int, of: Int)
        /// Nothing else follows.
        case finished(SyncProblem?)
    }

    typealias MakeResolver = @Sendable (_ language: String, _ isCancelled: @escaping () -> Bool) -> SteamAppNameResolving

    /// Names come in groups, so that a large library shows progress and each group costs two requests.
    private static let group = 200

    let session: SteamFamilySession
    private let steamDirectory: URL?
    private let lastLibraries: AccountFiles<[GameEntry]>
    private let makeResolver: MakeResolver
    private let now: @Sendable () -> Date

    init(
        session: SteamFamilySession = SteamFamilySession(),
        steamDirectory: URL? = nil,
        lastLibraries: AccountFiles<[GameEntry]> = AccountFiles(directory: nil),
        makeResolver: @escaping MakeResolver = { SteamAppNameResolver(language: $0, isCancelled: $1) },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.session = session
        self.steamDirectory = steamDirectory
        self.lastLibraries = lastLibraries
        self.makeResolver = makeResolver
        self.now = now
    }

    /// The one that keeps its files with the rest of the data of this app.
    static func saving(in directory: URL = AppFiles.directory()) -> LibrarySynchronizer {
        let catalog = directory.appendingPathComponent("catalog", isDirectory: true)
        return LibrarySynchronizer(
            session: SteamFamilySession(answers: AccountFiles(directory: catalog.appendingPathComponent("family", isDirectory: true))),
            lastLibraries: AccountFiles(directory: catalog.appendingPathComponent("last-library", isDirectory: true))
        )
    }

    /// Reads only files, so it works without a network.
    func readLocal(language: String) async throws -> LibrarySnapshot {
        let connected = await session.account
        let worker = Task.detached(priority: .userInitiated) { () throws -> LibrarySnapshot in
            try Task.checkCancellation()
            var library = SteamLibraryService(steamDirectory: steamDirectory, appNameResolver: makeResolver(language) { false }).readLocal()
            try Task.checkCancellation()
            if library.games.isEmpty {
                // Steam may be reinstalling or its disk may be away. What was here still names the games, and nothing more.
                library.games = (lastLibraries.read(library.profile)?.content ?? []).map { game in
                    var game = game
                    game.installState = .unknown
                    game.ownershipType = .unknown
                    return game
                }
            } else {
                lastLibraries.write(library.games, for: library.profile, at: now())
            }
            return library.seen(by: connected ?? library.profile)
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    /// Starts with the last answer about the family, so that its games stay in place while Steam is asked again.
    func addLastKnownFamily(to files: LibrarySnapshot, language: String) async -> LibrarySnapshot {
        let work = Task.detached(priority: .userInitiated) {
            await addFamily(to: files, language: language, online: false, resolver: makeResolver(language) { false }).library
        }
        return await work.value
    }

    private func addFamily(
        to files: LibrarySnapshot, language: String, online: Bool, resolver: SteamAppNameResolving
    ) async -> (library: LibrarySnapshot, problem: SyncProblem?) {
        guard files.account != SteamAccount.local else { return (files, nil) }
        var library = files
        let evidence = await session.evidence(for: library.account, language: language, online: online)
        let borrowed = library.merge(evidence)
        SteamLibraryService(steamDirectory: steamDirectory, appNameResolver: resolver).describeBorrowed(borrowed, in: &library)
        return (library, evidence.problem)
    }

    /// Asks about the family, then about the apps that nobody named. Ends early when the reader stops listening.
    func complete(_ files: LibrarySnapshot, language: String, online: Bool) -> AsyncStream<Update> {
        AsyncStream { continuation in
            let cancellation = Cancellation()
            let work = Task.detached(priority: .utility) {
                var files = files
                let resolver = makeResolver(language) { cancellation.isCancelled }
                var (library, problem) = await addFamily(to: files, language: language, online: online, resolver: resolver)
                // The last answer may be on screen, so the new one counts even when it adds nothing.
                continuation.yield(.library(library, files: files))

                func describe(_ apps: [UInt32: SteamAppDescription]) {
                    let known = library
                    library.describe(apps)
                    files.describe(apps)
                    if library != known {
                        continuation.yield(.library(library, files: files))
                    }
                }
                let pending = library.undescribed
                if online {
                    for start in stride(from: 0, to: pending.count, by: Self.group) where !cancellation.isCancelled {
                        continuation.yield(.names(done: start, of: pending.count))
                        let answers = resolver.describeApps(Set(pending[start..<min(start + Self.group, pending.count)]))
                        describe(answers.apps)
                        if !answers.isComplete {
                            problem = problem ?? .namesUnavailable
                        }
                        // Steam seems to be away, and each of the other groups would wait for the same silence.
                        if answers.isSilent { break }
                    }
                } else {
                    // The language may have changed since the files were read.
                    describe(resolver.recallApps(Set(pending)))
                }
                continuation.yield(.finished(problem))
                continuation.finish()
            }
            continuation.onTermination = { _ in
                cancellation.cancel()
                work.cancel()
            }
        }
    }
}

/// Lets blocking work on other threads notice that nobody waits for it anymore.
private final class Cancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        defer { lock.unlock() }
        cancelled = true
    }
}
