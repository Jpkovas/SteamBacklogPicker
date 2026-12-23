import Foundation
import SwiftUI

/// Which games are in play: the filters, the search and the lists of the player.
extension AppStore {
    // MARK: Games

    /// The games that the next draw, the duel, the suggestions and the library page work with.
    func eligibleGames() -> [GameEntry] {
        if let eligible = derived.eligible {
            return eligible
        }
        let excluded = excludedGameIds()
        let words = LibrarySearchIndex.words(of: query.search)
        let eligible = library.filter { !excluded.contains($0.id) && isWanted($0, words: words) }
        derived.eligible = eligible
        return eligible
    }

    /// Whether a game passes everything the player asked for. Recent draws are another matter.
    func isWanted(_ game: GameEntry) -> Bool {
        isWanted(game, words: LibrarySearchIndex.words(of: query.search))
    }

    private func isWanted(_ game: GameEntry, words: [String]) -> Bool {
        preferences.filters.accepts(game)
            && query.owner.accepts(game)
            && query.status.accepts(status(of: game))
            && searchIndex.match(game, words: words, language: language) != .none
    }

    /// The eligible games in the order of the library page.
    var visibleGames: [GameEntry] {
        if let visible = derived.visible {
            return visible
        }
        var visible = settings.librarySort.sorted(eligibleGames())
        let words = LibrarySearchIndex.words(of: query.search)
        if settings.librarySort == .title, !words.isEmpty {
            // A search puts matching names before matching studios and tags.
            let isNamed = Dictionary(grouping: visible) { searchIndex.match($0, words: words, language: language) == .identity }
            visible = (isNamed[true] ?? []) + (isNamed[false] ?? [])
        }
        derived.visible = visible
        return visible
    }

    /// Three games for today. The selected one is already on screen.
    var suggestions: [GameEntry] {
        let picks = derived.dailyPicks ?? DailyPicks.choose(
            from: eligibleGames(), count: Self.suggestionCount + 1, now: now(), timeZone: formatter.calendar.timeZone, status: status
        )
        derived.dailyPicks = picks
        return Array(picks.filter { $0.id != selectedGame?.id }.prefix(Self.suggestionCount))
    }

    private static let suggestionCount = 3

    private func excludedGameIds() -> Set<String> {
        let count = max(0, min(preferences.recentGameExclusionCount, history.count))
        guard count > 0 else { return [] }
        return Set(history.suffix(count).map(\.gameId))
    }

    // MARK: Selection

    /// Shows a game that the player picked by hand.
    func openGame(_ game: GameEntry) {
        selectedGame = game
        showEligibleCount()
        page = .discover
    }

    /// An empty page helps nobody, so it starts with a suggestion.
    func previewSuggestion() {
        guard selectedGame == nil, !isDrawing else { return }
        selectedGame = suggestions.first ?? visibleGames.first
    }

    func keepSelectionEligible() {
        if let selectedGame, !eligibleGames().contains(where: { $0.id == selectedGame.id }) {
            self.selectedGame = nil
        }
    }

    func updateEligibilitySummary() {
        keepSelectionEligible()
        showEligibleCount()
    }

    /// Tells how many games the next draw chooses from.
    func showEligibleCount() {
        let eligible = drawCandidates().count
        let total = library.count
        if total == 0 {
            setStatus(.noGamesFound)
        } else if eligible == 0 {
            setStatus(.noMatches(total: total))
        } else if eligible == total {
            setStatus(.allEligible(total: total))
        } else {
            setStatus(.filtered(eligible: eligible, total: total))
        }
    }

    /// Whether the status is about the size of the library, and not about something the player just did.
    var showsEligibleCount: Bool {
        switch statusState {
        case .loadingLibrary, .noGamesFound, .noMatches, .allEligible, .filtered:
            return true
        default:
            return false
        }
    }

    /// Where the selected game comes from.
    var selectionOrigin: String {
        guard let selectedGame else { return "" }
        let origin = origin(of: selectedGame)
        return selectedGame.installState == .installed ? text("Workspace_ReasonInstalled") + GameTextFormatter.separator + origin : origin
    }

    private func origin(of game: GameEntry) -> String {
        switch game.ownershipType {
        case .owned:
            return text("Workspace_ReasonOwned")
        case .familyShared:
            return text("Workspace_ReasonFamily")
        case .unknown:
            return text("Workspace_ReasonLocal")
        }
    }

    /// The best reason to play a game, or where it comes from when there is none.
    func highlight(of game: GameEntry) -> String {
        let now = now()
        if let reason = DrawPlanner.explain(game, status: status(of: game), now: now).first {
            return formatter.reason(reason, now: now)
        }
        return presence(of: game)
    }

    /// Why a game is in the library at all.
    func presence(of game: GameEntry) -> String {
        game.installState == .installed ? text("Workspace_ReasonInstalled") : origin(of: game)
    }

    /// Pictures from the network are requests too, and say which games are here.
    func pictures(of game: GameEntry) -> GamePictures {
        GamePictures(urls: game.artworkURLs, isNetworkAllowed: settings.isNetworkEnabled)
    }

    // MARK: Filters

    /// The filters stay away from pages that ignore them, and a duel that started already has its games.
    var showsFilters: Bool {
        switch page {
        case .discover, .library:
            return true
        case .duel:
            return duel == nil
        case .insights, .history, .settings:
            return false
        }
    }

    /// Opens the library ready to type.
    func search() {
        page = .library
        isSearchWanted = true
    }

    /// Whether Escape has something to give up.
    var canDismiss: Bool {
        sync.isBusy || (showsFilters && (showsAdvancedFilters || !query.search.isEmpty))
    }

    /// Gives up the search first, like any search field. Then the open filters go, and with them the wait for Steam.
    func dismiss() {
        if showsFilters, !query.search.isEmpty {
            query.search = ""
            return
        }
        showsAdvancedFilters = false
        cancelSynchronization()
    }

    var isFiltering: Bool {
        query != LibraryQuery() || preferences.filters.requireInstalled || preferences.filters.advancedCount > 0
    }

    func clearFilters() {
        show(SelectionFilters(), status: .active)
    }

    /// Lists the games behind a number of the report.
    func openGroup(_ group: GameGroup) {
        var filters = SelectionFilters()
        switch group {
        case let .playtime(band):
            filters.playtime = band
        case let .genre(id):
            filters.term = .genre(id)
        }
        // The report covers every game, finished and hidden ones included, so the list has to as well.
        show(filters, status: .all)
        page = .library
    }

    private func show(_ filters: SelectionFilters, status: LibraryQuery.Status) {
        query = LibraryQuery(status: status)
        preferences.filters = filters
    }

    func bindingForCategory(_ category: ProductCategory) -> Binding<Bool> {
        Binding(
            get: { self.preferences.filters.includedCategories.contains(category) },
            set: { isIncluded in
                if isIncluded {
                    self.preferences.filters.includedCategories.insert(category)
                } else {
                    self.preferences.filters.includedCategories.remove(category)
                }
            }
        )
    }

    /// The option reads "in my language", and keeps the code that Steam uses for it.
    var requiresInterfaceLanguage: Binding<Bool> {
        Binding(
            get: { self.preferences.filters.requiredLanguage != nil },
            set: { self.preferences.filters.requiredLanguage = $0 ? self.language.steamCode : nil }
        )
    }

    /// Nil is "any review". A value from an older version stays among the choices.
    var reviewOptions: [Int?] {
        let steps = Set([70, 80, 90, 95] + [preferences.filters.minimumReviewPercentage].compactMap { $0 })
        return [nil] + steps.sorted().map(Optional.some)
    }

    func reviewLabel(_ minimum: Int?) -> String {
        minimum.map { formatter.format("Filters_ReviewAtLeast", formatter.percentage($0)) } ?? text("Filters_ReviewAny")
    }

    struct TermOption: Identifiable, Equatable {
        let term: StoreTerm
        let label: String

        var id: StoreTerm { term }
    }

    private static let tagLimit = 80

    /// The genres of the library, then its most common tags, each with how many games carry it.
    var termOptions: [TermOption] {
        let counts = storeTerms ?? StoreTerm.count(in: library)
        storeTerms = counts
        let named = counts.compactMap { term, games in name(of: term).map { (term: term, name: $0, games: games) } }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let genres = named.filter { if case .genre = $0.term { return true } else { return false } }
        // Steam also has a tag for almost every genre. Listing both would only look like a bug.
        let genreNames = Set(genres.map { $0.name.lowercased() })
        let tags = named.filter { if case .tag = $0.term { return !genreNames.contains($0.name.lowercased()) } else { return false } }
        // The most common ones stay, in the order of their names.
        let fewest = tags.map(\.games).sorted(by: >).dropFirst(Self.tagLimit - 1).first ?? 0
        let common = tags.filter { $0.games >= fewest }.prefix(Self.tagLimit)

        var options = [TermOption(term: .any, label: text("Filters_TermAny"))]
            + (genres + common).map { TermOption(term: $0.term, label: "\($0.name) (\(formatter.number($0.games)))") }
        // A partial library must not discard the filter that the player picked earlier.
        let selected = preferences.filters.term
        if !options.contains(where: { $0.term == selected }) {
            options.append(TermOption(term: selected, label: "\(name(of: selected) ?? selected.rawValue) (\(formatter.number(counts[selected] ?? 0)))"))
        }
        return options
    }

    private func name(of term: StoreTerm) -> String? {
        switch term {
        case .any:
            return nil
        case let .genre(id):
            return StoreVocabulary.genreName(id, language: language)
        case let .tag(id):
            return StoreVocabulary.tagName(id, language: language)
        }
    }

    // MARK: Collections

    var collectionOptions: [String] {
        var values: [String] = []
        var seen = Set<String>()
        for tag in library.lazy.flatMap(\.tags) where seen.insert(tag).inserted {
            appendCollectionOption(tag, to: &values)
        }
        if let requiredCollection = preferences.filters.requiredCollection,
           !requiredCollection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            appendCollectionOption(requiredCollection, to: &values)
        }
        return [text("Filters_NoCollection")] + values.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func selectedCollectionBinding() -> Binding<String> {
        Binding(
            get: {
                self.preferences.filters.requiredCollection ?? self.text("Filters_NoCollection")
            },
            set: { value in
                let none = self.text("Filters_NoCollection")
                self.preferences.filters.requiredCollection = value == none || value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : value
            }
        )
    }

    func clearMissingCollectionFilterIfNeeded() {
        guard let required = preferences.filters.requiredCollection, !required.isEmpty else {
            return
        }

        var matchingCollection: String?
        for game in library {
            if let tag = game.tags.first(where: { $0.caseInsensitiveCompare(required) == .orderedSame }) {
                matchingCollection = tag
                break
            }
        }

        if let matchingCollection {
            if matchingCollection != required {
                preferences.filters.requiredCollection = matchingCollection
            }
        } else {
            preferences.filters.requiredCollection = nil
        }
    }
}
