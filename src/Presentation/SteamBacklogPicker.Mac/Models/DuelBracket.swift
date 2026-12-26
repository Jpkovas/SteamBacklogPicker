import Foundation

/// A single-elimination bracket. Every choice returns a new bracket, so undoing is just keeping the previous one.
struct DuelBracket: Equatable {
    enum Side {
        case left
        case right
    }

    private static let supportedSizes = [8, 4, 2]

    /// Contenders in the first round.
    let size: Int
    private(set) var decidedMatches = 0
    private var roundContenders: [GameEntry]
    private var winners: [GameEntry] = []

    /// Largest supported bracket for the available games, or 0 when a duel is not possible.
    static func size(for availableGames: Int) -> Int {
        supportedSizes.first { $0 <= availableGames } ?? 0
    }

    /// Nil unless there are 2, 4 or 8 different games.
    init?(contenders: [GameEntry]) {
        guard Self.supportedSizes.contains(contenders.count), Set(contenders.map(\.id)).count == contenders.count else {
            return nil
        }
        size = contenders.count
        roundContenders = contenders
    }

    /// Contenders in the current round: 8, 4 or 2. It is 1 when there is a champion.
    var contendersInRound: Int { roundContenders.count }

    /// Current match within the round, starting at 1.
    var match: Int { min(winners.count + 1, matchesInRound) }

    var matchesInRound: Int { roundContenders.count / 2 }

    var totalMatches: Int { size - 1 }

    var champion: GameEntry? { roundContenders.count == 1 ? roundContenders[0] : nil }

    var left: GameEntry? { champion == nil ? roundContenders[winners.count * 2] : nil }

    var right: GameEntry? { champion == nil ? roundContenders[winners.count * 2 + 1] : nil }

    /// Everyone who can still win.
    var contenders: [GameEntry] { winners + roundContenders.dropFirst(winners.count * 2) }

    /// The bracket after the current match. A finished bracket has nothing left to choose and stays the same.
    func choosing(_ side: Side) -> DuelBracket {
        guard let left, let right else { return self }
        var next = self
        next.decidedMatches += 1
        next.winners.append(side == .left ? left : right)
        if next.winners.count == matchesInRound {
            next.roundContenders = next.winners
            next.winners = []
        }
        return next
    }
}
