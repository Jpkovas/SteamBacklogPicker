import Foundation

/// What the player decided about a game. The raw values are the ones in the file shared with the other apps.
enum BacklogStatus: Int, CaseIterable {
    case none = 0
    case wantToPlay = 1
    case playing = 2
    case completed = 3
    case hidden = 4
    case later = 5

    /// Statuses in the order menus show them. "None" comes last because it undoes the others.
    static let menuOrder: [BacklogStatus] = [.wantToPlay, .playing, .completed, .later, .hidden, .none]

    /// Completes the name of the matching text and identifies the status in exported files.
    var name: String {
        switch self {
        case .none:
            return "None"
        case .wantToPlay:
            return "WantToPlay"
        case .playing:
            return "Playing"
        case .completed:
            return "Completed"
        case .hidden:
            return "Hidden"
        case .later:
            return "Later"
        }
    }

    /// Whether the player is done with the game, so that it no longer counts as pending.
    var isSettled: Bool {
        self == .completed || self == .hidden
    }
}

/// A game that came out of a draw or won a duel.
struct BacklogDraw: Equatable {
    let appId: UInt32
    let title: String
    let selectedAt: Date
}

extension BacklogDraw {
    /// Draws from versions that did not tell accounts apart. Nil for a game that is not on Steam.
    init?(_ entry: SelectionHistoryEntry) {
        let parts = entry.gameId.split(separator: ":")
        guard parts.count == 2, parts[0] == "steam", let appId = UInt32(parts[1]) else { return nil }
        self.init(appId: appId, title: entry.title, selectedAt: entry.selectedAt)
    }
}
