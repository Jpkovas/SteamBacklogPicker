import Foundation

/// Names for the genre identifiers found in Steam's local files, which carry numbers only.
/// They come from store-vocabulary.tsv, which the other apps embed. A test keeps both lists equal.
enum StoreGenres {
    private static let names: [Int: (english: String, portuguese: String)] = [
        1: ("Action", "Ação"),
        2: ("Strategy", "Estratégia"),
        3: ("RPG", "RPG"),
        4: ("Casual", "Casual"),
        9: ("Racing", "Corrida"),
        18: ("Sports", "Esportes"),
        23: ("Indie", "Indie"),
        25: ("Adventure", "Aventura"),
        28: ("Simulation", "Simulação"),
        29: ("Massively Multiplayer", "Multijogador Massivo"),
        37: ("Free To Play", "Gratuitos para Jogar"),
        70: ("Early Access", "Acesso Antecipado")
    ]

    /// Nil for identifiers created by Steam after this list was collected.
    static func name(_ id: Int, language: AppLanguage) -> String? {
        guard let name = names[id] else { return nil }
        return language == .portuguese ? name.portuguese : name.english
    }
}
