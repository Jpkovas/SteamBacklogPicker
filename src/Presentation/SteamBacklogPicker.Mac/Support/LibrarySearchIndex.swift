import Foundation

/// How well a game answers a search.
enum SearchMatch: Int {
    case none
    /// Found in the developer, genres or tags.
    case details
    /// Found in the title or in the App ID.
    case identity
}

/// Search over titles, developers, genres and tags that ignores accents, case and punctuation.
/// Texts are folded once per game, because the search runs on every keystroke.
struct LibrarySearchIndex {
    private struct Entry {
        let title: String
        let metadata: GameMetadata
        let identity: String
        let details: String
    }

    /// One letter would match nearly every game through its tags.
    private static let minimumDetailLength = 2
    private static let ignored: Set<Unicode.Scalar> = ["'", "\u{2019}", "\u{2018}", "`", ".", "\u{2122}", "\u{AE}", "\u{A9}"]

    private var entries: [String: Entry] = [:]
    private var language: AppLanguage?

    /// Prepares a query. Every word has to match, in any order.
    static func words(of query: String) -> [String] {
        fold(query).split(separator: " ").map(String.init)
    }

    mutating func match(_ game: GameEntry, words: [String], language: AppLanguage) -> SearchMatch {
        guard !words.isEmpty else { return .identity }
        let entry = entry(for: game, language: language)
        var match = SearchMatch.identity
        for word in words where !Self.contains(entry.identity, word) {
            // Details match from the start of a word: "acao" is a genre, but it is also inside "simulacao".
            guard word.unicodeScalars.count >= Self.minimumDetailLength, Self.contains(entry.details, " " + word) else { return .none }
            match = .details
        }
        return match
    }

    /// Forgets games that left the library.
    mutating func retain(_ known: Set<String>) {
        entries = entries.filter { known.contains($0.key) }
    }

    private mutating func entry(for game: GameEntry, language: AppLanguage) -> Entry {
        if self.language != language {
            entries = [:]
            self.language = language
        }
        if let entry = entries[game.id], entry.title == game.title, entry.metadata == game.metadata {
            return entry
        }
        let details = game.metadata.genreIds.compactMap { StoreVocabulary.genreName($0, language: language) }
            + game.metadata.storeTagIds.compactMap { StoreVocabulary.tagName($0, language: language) }
            + [game.metadata.developer ?? ""]
        let entry = Entry(
            title: game.title,
            metadata: game.metadata,
            identity: Self.fold(game.title + " " + (game.steamAppId.map(String.init) ?? "")),
            details: " " + Self.fold(details.joined(separator: " "))
        )
        entries[game.id] = entry
        return entry
    }

    private static func contains(_ text: String, _ word: String) -> Bool {
        text.range(of: word, options: .literal) != nil
    }

    private static func fold(_ text: String) -> String {
        var folded = ""
        for scalar in text.decomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber:
                folded += scalar.properties.lowercaseMapping
            case .nonspacingMark:
                break
            default:
                // Nobody types "Assassin’s Creed®" or "S.T.A.L.K.E.R." the way the store does.
                if !ignored.contains(scalar) {
                    folded += " "
                }
            }
        }
        return folded.precomposedStringWithCanonicalMapping
    }
}
