import AppKit
import Foundation
import SwiftUI

/// Everything on screen follows from here. The extensions of this class group what the player can do.
@MainActor
final class AppStore: ObservableObject {
    @Published var library: [GameEntry] = [] {
        didSet {
            derived = Derived()
            storeTerms = nil
        }
    }
    @Published var selectedGame: GameEntry? {
        didSet {
            // The buttons of a finished duel act on the selected game, so the result ends when they differ.
            if let champion = duel?.champion, champion.id != selectedGame?.id {
                endDuel()
            }
        }
    }
    @Published var statusMessage = ""
    @Published var isRefreshing = false
    @Published var isDrawing = false
    /// The title that the suspense is showing.
    @Published var suspenseTitle: String?
    @Published var isExporting = false
    @Published var sync = SyncStatus()
    /// Whose library this is: a Steam account, or `SteamAccount.local`.
    @Published var account = SteamAccount.local
    /// What the player decided and drew with this account.
    @Published var decisions = BacklogStore.Account() {
        didSet { derived = Derived() }
    }
    /// The latest classification, while it can still be taken back.
    @Published var classificationToUndo: Classification?
    @Published var query = LibraryQuery() {
        didSet {
            guard query != oldValue else { return }
            derived = Derived()
            updateEligibilitySummary()
        }
    }
    @Published var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            derived = Derived()
            save(settings, forKey: Self.settingsKey)
            // A reading in progress ends by looking at the current choice.
            if settings.isNetworkEnabled != oldValue.isNetworkEnabled, !isRefreshing {
                completeLibrary()
            }
        }
    }
    @Published var page = AppPage.discover {
        didSet {
            guard page != oldValue else { return }
            showsAdvancedFilters = false
            // A result is read once. Coming back to the page means wanting another duel.
            if duel?.champion != nil {
                endDuel()
            }
        }
    }
    /// Whether the filters behind "more filters" are open.
    @Published var showsAdvancedFilters = false
    /// The row that the arrows reached in the library. Only the menu bar asks for it, so a step redraws nothing.
    var highlightedGameId: GameEntry.ID?
    /// The search field takes the focus, and this back, as soon as it can.
    @Published var isSearchWanted = false
    @Published var duel: DuelBracket?
    /// The bracket before each choice, latest last.
    @Published var previousDuels: [DuelBracket] = []
    @Published var preferences: SelectionPreferences {
        didSet {
            derived = Derived()
            var normalized = preferences.normalized()
            if oldValue.seed != normalized.seed {
                normalized.randomPosition = 0
            }
            if normalized != preferences {
                preferences = normalized
                return
            }
            if oldValue.seed != preferences.seed || oldValue.randomPosition != preferences.randomPosition {
                refreshSeededRandomFromPreferences()
            }
            trimHistory()
            save(preferences, forKey: Self.preferencesKey)
            updateEligibilitySummary()
        }
    }
    @Published var language: AppLanguage {
        didSet {
            derived = Derived()
            if persistState {
                userDefaults.set(language.rawValue, forKey: Self.languageKey)
            }
            // The filter reads "in my language", so it has to follow the language when it changes.
            if preferences.filters.requiredLanguage != nil, preferences.filters.requiredLanguage != language.steamCode {
                preferences.filters.requiredLanguage = language.steamCode
            }
            applyStatus()
            languageDidChange?()
            if language != oldValue, !isRefreshing {
                completeLibrary()
            }
        }
    }

    private static let preferencesKey = "SteamBacklogPicker.SelectionPreferences"
    private static let historyKey = "SteamBacklogPicker.SelectionHistory"
    private static let languageKey = "SteamBacklogPicker.Language"
    private static let settingsKey = "SteamBacklogPicker.Settings"

    enum StatusState {
        case loadingLibrary
        case drawing
        case drawn(String)
        case duelWon(String)
        case noGamesFound
        case noMatches(total: Int)
        case allEligible(total: Int)
        case filtered(eligible: Int, total: Int)
        case refreshFailed
        case canceled
        case classified
        case exported(games: Int, path: String)
        case exportCanceled
        case exportFailed(String)
        case raw(String)
    }

    /// How a game was drawn. Odds are nil when every candidate had the same chance.
    struct DrawOutcome {
        let gameId: String
        let candidates: Int
        let odds: Double?
    }

    struct Classification: Equatable {
        let appId: UInt32
        let previous: BacklogStatus
    }

    /// What follows from the state above. Views ask for it over and over, so it stays until something changes.
    struct Derived {
        var eligible: [GameEntry]?
        var visible: [GameEntry]?
        var dailyPicks: [GameEntry]?
    }

    let loadLibraryAction: (@Sendable () throws -> [GameEntry])?
    let synchronizer: LibrarySynchronizer
    let openURL: (URL) -> Bool
    let notificationSender: GameNotificationSending
    private let updateChecker: AppUpdateChecking
    let diagnosticLogger: DiagnosticLogging
    let randomDouble: () -> Double
    let drawDelayNanoseconds: UInt64
    private let persistState: Bool
    private let userDefaults: UserDefaults
    let now: () -> Date
    var lastDraw: DrawOutcome?
    /// Every draw of this computer, latest last. It serves the exclusion of recent games.
    private(set) var history: [SelectionHistoryEntry] {
        didSet { derived = Derived() }
    }
    var backlog: BacklogStore
    /// Games that came up since the app opened. They wait until the others had their turn.
    var drawnCycle = Set<String>()
    var derived = Derived()
    /// How many games of the library carry each genre and tag.
    var storeTerms: [StoreTerm: Int]?
    var searchIndex = LibrarySearchIndex()
    /// The library without what only the family adds. Every answer about the family starts from it.
    var localLibrary: LibrarySnapshot?
    /// The part of a synchronization that needs the network.
    var completion: Task<Void, Never>?
    var login: Task<Void, Never>?
    var readsAgain = false
    private(set) var statusState: StatusState = .loadingLibrary
    private var seededRandom: DotNetCompatibleRandom?
    private var seededRandomSeed: Int?
    private var seededRandomPosition = 0
    var languageDidChange: (() -> Void)?
    /// The window follows the motion settings of the system.
    var isMotionAllowed: () -> Bool = { false }
    /// Asks where to save a file with this name. Nil when the player gave up.
    var chooseExportFile: (String, LibraryExportFormat) async -> URL? = { _, _ in nil }

    /// Without a synchronizer and a backlog file of its own, a store keeps nothing outside the user defaults.
    init(
        loadLibrary: (@Sendable () throws -> [GameEntry])? = nil,
        synchronizer: LibrarySynchronizer = LibrarySynchronizer(),
        backlogURL: URL? = nil,
        openURL: @escaping (URL) -> Bool = { NSWorkspace.shared.open($0) },
        notificationSender: GameNotificationSending = MacGameNotificationService(),
        updateChecker: AppUpdateChecking = NoOpMacAppUpdateService(),
        diagnosticLogger: DiagnosticLogging = MacDiagnosticLogger(),
        randomDouble: @escaping () -> Double = { Double.random(in: 0..<1) },
        drawDelayNanoseconds: UInt64 = 0,
        initialPreferences: SelectionPreferences? = nil,
        initialHistory: [SelectionHistoryEntry]? = nil,
        initialSettings: AppSettings? = nil,
        initialLanguage: AppLanguage? = nil,
        persistState: Bool = true,
        userDefaults: UserDefaults = .standard,
        now: @escaping () -> Date = { Date() }
    ) {
        loadLibraryAction = loadLibrary
        self.synchronizer = synchronizer
        self.openURL = openURL
        self.notificationSender = notificationSender
        self.updateChecker = updateChecker
        self.diagnosticLogger = diagnosticLogger
        self.randomDouble = randomDouble
        self.drawDelayNanoseconds = drawDelayNanoseconds
        self.persistState = persistState
        self.userDefaults = userDefaults
        self.now = now
        func saved<Value: Decodable>(_ key: String) -> Value? {
            guard persistState, let data = userDefaults.data(forKey: key) else { return nil }
            return try? JSONDecoder().decode(Value.self, from: data)
        }
        preferences = (initialPreferences ?? saved(Self.preferencesKey) ?? SelectionPreferences()).normalized()
        settings = initialSettings ?? saved(Self.settingsKey) ?? AppSettings()
        let history = initialHistory ?? saved(Self.historyKey) ?? []
        self.history = history
        language = initialLanguage
            ?? (persistState ? userDefaults.string(forKey: Self.languageKey).flatMap(AppLanguage.init(rawValue:)) : nil)
            ?? AppLanguage.preferred()
        backlog = BacklogStore(url: backlogURL, unclaimedDraws: history.reversed().compactMap(BacklogDraw.init))
        decisions = backlog.account(SteamAccount.local)
        trimHistory()
        refreshSeededRandomFromPreferences()
        applyStatus()
    }

    var canLaunchSelectedGame: Bool {
        selectedGame.map(canLaunch) ?? false
    }

    var canInstallSelectedGame: Bool {
        selectedGame.map(canInstall) ?? false
    }

    var selectedGameTags: [String] {
        guard let selectedGame else { return [] }
        return displayTags(for: selectedGame)
    }

    func text(_ key: String) -> String {
        Localization.text(key, language: language)
    }

    func gameCount(_ count: Int) -> String {
        Localization.gameCount(count, language: language)
    }

    var formatter: GameTextFormatter {
        GameTextFormatter(language: language)
    }

    func checkForUpdates() async {
        await updateChecker.checkForUpdates()
    }

    // MARK: Actions on the selected game

    func openSelectedGame() {
        guard let game = selectedGame else {
            diagnosticLogger.error("Launch requested without a selected game.")
            setStatus(.raw(text("Status_NoGamesFound")))
            return
        }

        guard game.storefront == .steam else {
            diagnosticLogger.error("Launch unsupported for storefront \(game.storefront.rawValue).")
            setStatus(.raw(text("GameLaunch_UnsupportedStorefront")))
            return
        }

        guard let appId = game.steamAppId else {
            diagnosticLogger.error("Launch failed because the selected Steam app id is missing.")
            setStatus(.raw(text("GameLaunch_SteamMissingAppId")))
            return
        }

        guard canLaunch(game) else {
            diagnosticLogger.error("Launch blocked for non-installed Steam app \(appId).")
            setStatus(.raw(text("GameLaunch_LaunchNotInstalled")))
            return
        }

        openSteamURL("steam://run/\(appId)", action: "launch")
    }

    func installSelectedGame() {
        guard let game = selectedGame else {
            diagnosticLogger.error("Install requested without a selected game.")
            setStatus(.raw(text("Status_NoGamesFound")))
            return
        }

        guard game.storefront == .steam else {
            diagnosticLogger.error("Install unsupported for storefront \(game.storefront.rawValue).")
            setStatus(.raw(text("GameLaunch_UnsupportedStorefront")))
            return
        }

        guard let appId = game.steamAppId else {
            diagnosticLogger.error("Install failed because the selected Steam app id is missing.")
            setStatus(.raw(text("GameLaunch_SteamMissingAppId")))
            return
        }

        guard canInstall(game) else {
            diagnosticLogger.error("Install blocked because Steam app \(appId) is already installed.")
            setStatus(.raw(text("GameLaunch_SteamAlreadyInstalled")))
            return
        }

        openSteamURL("steam://install/\(appId)", action: "install")
    }

    var canShowSelectedGameInSteam: Bool {
        selectedGame?.storefront == .steam && selectedGame?.steamAppId != nil
    }

    func openStorePage() {
        guard canShowSelectedGameInSteam, let appId = selectedGame?.steamAppId else { return }
        openSteamURL("steam://store/\(appId)", action: "store")
    }

    func showInSteamLibrary() {
        guard canShowSelectedGameInSteam, let appId = selectedGame?.steamAppId else { return }
        openSteamURL("steam://nav/games/details/\(appId)", action: "library")
    }

    func installStateText(_ game: GameEntry) -> String {
        switch game.installState {
        case .installed:
            return text("GameDetails_InstallState_Installed")
        case .available:
            if game.ownershipType == .familyShared {
                return text("GameDetails_InstallState_FamilySharing")
            }
            return text("GameDetails_InstallState_Available")
        case .shared:
            return text("GameDetails_InstallState_FamilySharing")
        case .unknown:
            return text("GameDetails_InstallState_Unknown")
        }
    }

    func displayTags(for game: GameEntry) -> [String] {
        var values: [String] = []
        for tag in game.tags {
            appendCollectionOption(tag, to: &values)
        }
        return values
    }

    func canLaunch(_ game: GameEntry) -> Bool {
        game.storefront == .steam && game.steamAppId != nil && game.installState == .installed
    }

    func canInstall(_ game: GameEntry) -> Bool {
        guard game.storefront == .steam, game.steamAppId != nil else {
            return false
        }

        return game.installState == .available || game.installState == .shared || game.installState == .unknown
    }

    private func openSteamURL(_ value: String, action: String) {
        guard let url = URL(string: value) else { return }
        diagnosticLogger.info("Opening Steam \(action) URL: \(value)")
        if !openURL(url) {
            diagnosticLogger.error("Opening Steam \(action) URL failed: \(value)")
            // The result of a duel has the same buttons, and no place for the message.
            page = .discover
            setStatus(.raw(text("GameLaunch_OpenFailed")))
        }
    }

    // MARK: Random numbers

    func nextRandomDouble() -> Double {
        guard let seed = preferences.seed else {
            seededRandom = nil
            seededRandomSeed = nil
            seededRandomPosition = 0
            return randomDouble()
        }

        ensureSeededRandomInitialized(seed)
        let value = seededRandom?.nextDouble() ?? randomDouble()
        seededRandomPosition += 1
        preferences.randomPosition = seededRandomPosition
        return value
    }

    private func ensureSeededRandomInitialized(_ seed: Int) {
        if seededRandom == nil || seededRandomSeed != seed {
            refreshSeededRandomFromPreferences()
        } else if seededRandomPosition < preferences.randomPosition {
            advanceSeededRandom(to: preferences.randomPosition)
        } else if seededRandomPosition > preferences.randomPosition {
            seededRandom = DotNetCompatibleRandom(seed: seed)
            seededRandomSeed = seed
            seededRandomPosition = 0
            advanceSeededRandom(to: preferences.randomPosition)
        }
    }

    private func refreshSeededRandomFromPreferences() {
        guard let seed = preferences.seed else {
            seededRandom = nil
            seededRandomSeed = nil
            seededRandomPosition = 0
            return
        }

        seededRandom = DotNetCompatibleRandom(seed: seed)
        seededRandomSeed = seed
        seededRandomPosition = 0
        advanceSeededRandom(to: preferences.randomPosition)
    }

    private func advanceSeededRandom(to targetPosition: Int) {
        let target = max(0, targetPosition)
        while seededRandomPosition < target {
            _ = seededRandom?.nextDouble()
            seededRandomPosition += 1
        }
    }

    // MARK: Status

    func setStatus(_ state: StatusState) {
        statusState = state
        applyStatus()
    }

    private func applyStatus() {
        switch statusState {
        case .loadingLibrary:
            statusMessage = text("Status_LoadingLibrary")
        case .drawing:
            statusMessage = text("Status_Drawing")
        case let .drawn(title):
            statusMessage = Localization.format("Status_Drawn", language: language, title)
        case let .duelWon(title):
            statusMessage = Localization.format("Status_DuelWon", language: language, title)
        case .noGamesFound:
            statusMessage = text("Status_NoGamesFound")
        case let .noMatches(total):
            statusMessage = Localization.format("Status_NoMatches", language: language, gameCount(total))
        case let .allEligible(total):
            statusMessage = Localization.format(
                countSensitiveStatusKey("Status_AllEligible", count: total),
                language: language,
                gameCount(total)
            )
        case let .filtered(eligible, total):
            statusMessage = Localization.format(
                countSensitiveStatusKey("Status_FilteredCount", count: eligible),
                language: language,
                gameCount(eligible),
                gameCount(total)
            )
        case .refreshFailed:
            statusMessage = text("Workspace_RefreshFailed")
        case .canceled:
            statusMessage = text("Workspace_Canceled")
        case .classified:
            statusMessage = text("Workspace_BacklogSaved")
        case let .exported(games, path):
            statusMessage = Localization.format("Workspace_ExportDone", language: language, gameCount(games), path)
        case .exportCanceled:
            statusMessage = text("Workspace_ExportCanceled")
        case let .exportFailed(reason):
            statusMessage = Localization.format("Workspace_ExportFailed", language: language, reason)
        case let .raw(message):
            statusMessage = message
        }
    }

    private func countSensitiveStatusKey(_ prefix: String, count: Int) -> String {
        count == 1 ? "\(prefix)_Singular" : "\(prefix)_Plural"
    }

    func appendCollectionOption(_ value: String, to values: inout [String]) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if values.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return
        }
        values.append(trimmed)
    }

    // MARK: What stays on this computer

    /// Adds a game to the latest ones, which the player can keep out of the next draws.
    func remember(_ game: GameEntry, at date: Date) {
        let limit = max(0, preferences.historyLimit)
        if limit == 0 {
            history = []
        } else {
            while history.count >= limit {
                history.removeFirst()
            }
            history.append(SelectionHistoryEntry(gameId: game.id, title: game.title, selectedAt: date))
        }
        save(history, forKey: Self.historyKey)
    }

    func forgetHistory() {
        history = []
        save(history, forKey: Self.historyKey)
    }

    private func trimHistory() {
        let limit = max(0, preferences.historyLimit)
        if limit == 0 {
            if !history.isEmpty {
                forgetHistory()
            }
            return
        }

        guard history.count > limit else { return }
        history.removeFirst(history.count - limit)
        save(history, forKey: Self.historyKey)
    }

    private func save<Value: Encodable>(_ value: Value, forKey key: String) {
        guard persistState, let data = try? JSONEncoder().encode(value) else { return }
        userDefaults.set(data, forKey: key)
    }
}
