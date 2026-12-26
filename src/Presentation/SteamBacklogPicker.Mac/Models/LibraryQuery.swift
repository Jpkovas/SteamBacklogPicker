import Foundation

/// What the player is looking for at the moment. Unlike the filters, it lasts only as long as the app is open.
struct LibraryQuery: Equatable {
    /// The raw value completes the name of the matching text.
    enum Owner: String, CaseIterable, Identifiable {
        case all = "All"
        case owned = "Owned"
        case family = "Family"

        var id: String { rawValue }

        func accepts(_ game: GameEntry) -> Bool {
            switch self {
            case .all:
                return true
            case .owned:
                return game.ownershipType == .owned
            case .family:
                return game.ownershipType == .familyShared
            }
        }
    }

    enum Status: Hashable, Identifiable {
        /// Everything that can still be played: finished, postponed and hidden games stay out.
        case active
        case all
        case only(BacklogStatus)

        /// In the order of the menu.
        static let options: [Status] = [.active, .all] + BacklogStatus.menuOrder.filter { $0 != .none }.map(Status.only)

        var id: Self { self }

        func accepts(_ status: BacklogStatus) -> Bool {
            switch self {
            case .active:
                return status == .none || status == .wantToPlay || status == .playing
            case .all:
                return true
            case let .only(wanted):
                return status == wanted
            }
        }

        var textKey: String {
            switch self {
            case .active:
                return "Workspace_Active"
            case .all:
                return "Workspace_AllStates"
            case let .only(status):
                return "Backlog_" + status.name
            }
        }
    }

    var search = ""
    var owner = Owner.all
    var status = Status.active
}
