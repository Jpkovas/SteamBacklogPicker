import Foundation

/// Where the library comes from: the files of this computer first, then what only Steam can tell.
extension AppStore {
    var canRefresh: Bool {
        !isRefreshing
    }

    /// Whether the games on screen can still change by themselves.
    var isSynchronizing: Bool {
        isRefreshing || sync.isBusy
    }

    var isConnected: Bool {
        sync.connectedAccount != nil
    }

    var canConnect: Bool {
        !isConnected && !sync.isConnecting
    }

    func refreshLibrary() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        repeat {
            readsAgain = false
            await readLibrary()
        } while readsAgain
    }

    /// Unlike a refresh, this also counts while the library is being read: the reading in progress is for another account.
    private func readForNewAccount() async {
        if isRefreshing {
            readsAgain = true
        } else {
            await refreshLibrary()
        }
    }

    /// The games stay on screen until the new ones are here. A draw or a duel may be showing them.
    private func readLibrary() async {
        stopCompleting()
        diagnosticLogger.info("Refreshing Steam library.")
        setStatus(.loadingLibrary)
        sync.message = .reading

        do {
            let files = try await readLocal()
            // Without games on screen there is nothing to keep in place, and the files alone are faster.
            let known = library.isEmpty ? files : await synchronizer.addLastKnownFamily(to: files, language: language.steamCode)
            try Task.checkCancellation()
            localLibrary = files
            accept(known)
            diagnosticLogger.info("Loaded \(library.count) Steam library entries.")
            sync.message = .localLoaded
            clearMissingCollectionFilterIfNeeded()
            updateEligibilitySummary()
            previewSuggestion()
            completeLibrary()
        } catch is CancellationError {
            // Window/task cancellation is not a failed library and must not clear saved filters.
            diagnosticLogger.info("Steam library refresh cancelled.")
            sync.message = .canceled
            updateEligibilitySummary()
        } catch {
            diagnosticLogger.error("Steam library refresh failed: \(error.localizedDescription)")
            sync.message = .localOnly
            if library.isEmpty {
                preferences.filters.requiredCollection = nil
                setStatus(.raw(error.localizedDescription))
            } else {
                setStatus(.refreshFailed)
            }
        }
        endDuelIfOutdated()
    }

    private func readLocal() async throws -> LibrarySnapshot {
        guard let loadLibraryAction else {
            return try await synchronizer.readLocal(language: language.steamCode)
        }
        let worker = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let games = try loadLibraryAction()
            try Task.checkCancellation()
            return LibrarySnapshot(games: games)
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    private func accept(_ snapshot: LibrarySnapshot) {
        if snapshot.account != account {
            openAccount(snapshot.account)
        }
        guard snapshot.games != library else { return }
        library = snapshot.games
        let known = Set(library.map(\.id))
        drawnCycle.formIntersection(known)
        searchIndex.retain(known)
        // The open game shows what is new about it, or closes when it is gone.
        if let selection = selectedGame {
            selectedGame = library.first { $0.id == selection.id }
        }
    }

    /// Nothing that one account decided or drew may show up in another one.
    private func openAccount(_ account: String) {
        self.account = account
        decisions = backlog.account(account)
        classificationToUndo = nil
        drawnCycle = []
        lastDraw = nil
        selectedGame = nil
        endDuel()
    }

    // MARK: What Steam knows

    /// Starts over with the current language and network choice. The games stay on screen meanwhile.
    func completeLibrary() {
        stopCompleting()
        guard loadLibraryAction == nil, let localLibrary else { return }
        let updates = synchronizer.complete(localLibrary, language: language.steamCode, online: settings.isNetworkEnabled)
        sync.isCompleting = true
        completion = Task { [weak self] in
            for await update in updates {
                guard let self, !Task.isCancelled else { return }
                self.apply(update)
                if case let .finished(problem?) = update {
                    await self.log(problem)
                }
            }
        }
    }

    private func stopCompleting() {
        completion?.cancel()
        completion = nil
        sync.isCompleting = false
    }

    private func apply(_ update: LibrarySynchronizer.Update) {
        switch update {
        case let .library(snapshot, files):
            localLibrary = files
            accept(snapshot)
            keepSelectionEligible()
            if showsEligibleCount {
                showEligibleCount()
            }
            previewSuggestion()
            endDuelIfOutdated()
        case let .names(done, total):
            sync.message = .names(done: done, total: total)
        case let .finished(problem):
            sync.isCompleting = false
            sync.lastUpdated = now()
            sync.message = problem != nil ? .partial : settings.isNetworkEnabled ? .ready : .localOnly
            if problem == .accessEnded {
                sync.connectedAccount = nil
            }
            // A file that could not be deleted is still there, whatever happened since.
            if problem != nil || sync.problem != .familyNotForgotten {
                sync.problem = problem
            }
        }
    }

    // MARK: Connection

    func connectSteam() {
        guard canConnect else { return }
        settings.isNetworkEnabled = true
        sync.isConnecting = true
        sync.problem = nil
        sync.message = .connecting
        login = Task { [weak self] in
            await self?.logIn()
        }
    }

    private func logIn() async {
        do {
            sync.connectedAccount = try await synchronizer.session.connect { [weak self] challenge in
                await self?.show(challenge)
            }
            sync.message = .connected
        } catch let problem as SyncProblem {
            sync.problem = problem
            sync.message = .localOnly
        } catch {
            sync.message = .canceled
        }
        sync.challenge = nil
        sync.isConnecting = false
        if isConnected {
            await readForNewAccount()
        } else if let problem = sync.problem {
            await log(problem)
        }
    }

    private func log(_ problem: SyncProblem) async {
        let failure = await synchronizer.session.lastFailure.map { " (\($0))" } ?? ""
        diagnosticLogger.error("Steam synchronization: \(problem.rawValue)\(failure).")
    }

    private func show(_ challenge: URL) {
        guard sync.isConnecting else { return }
        sync.challenge = challenge
        sync.message = .waitingForApproval
    }

    func disconnectSteam() async {
        guard isConnected else { return }
        stopCompleting()
        sync.problem = nil
        do {
            try await synchronizer.session.disconnect()
        } catch {
            sync.problem = .familyNotForgotten
        }
        sync.connectedAccount = nil
        sync.message = .signedOut
        await readForNewAccount()
    }

    /// Gives up on the connection and on Steam's answers. What is on screen stays.
    func cancelSynchronization() {
        guard sync.isBusy else { return }
        login?.cancel()
        login = nil
        sync.challenge = nil
        stopCompleting()
        sync.message = .canceled
        setStatus(.canceled)
    }

    // MARK: Texts

    var accountSummary: String {
        account == SteamAccount.local ? text("Workspace_LocalAccount") : text("Workspace_Account") + " " + account
    }

    var syncSummary: String {
        if case let .names(done, total) = sync.message {
            return formatter.format("Sync_Names", formatter.number(done), formatter.number(total))
        }
        return text(sync.message.textKey)
    }

    var syncProblemSummary: String? {
        sync.problem.map { text($0.textKey) }
    }

    var lastSyncSummary: String {
        sync.lastUpdated.map { text("Workspace_Updated") + " " + formatter.time($0) } ?? text("Workspace_LocalCoverage")
    }

    /// Games that still show only their number.
    var missingNameCount: Int {
        library.filter { $0.title.hasPrefix("App ") }.count
    }
}
