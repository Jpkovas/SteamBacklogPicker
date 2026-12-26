import Foundation

/// The games that a Steam family gives to one of its members.
/// Steam tells who may play what. It does not tell whether a copy is free at this moment.
struct FamilyLibrary: Codable, Equatable, Sendable {
    enum Access: String, Codable, Sendable {
        case unknown
        case owned
        case shared
        /// The family has it, but its owner or its publisher does not share it.
        case excluded
    }

    struct App: Codable, Equatable, Sendable {
        var appId: UInt32
        var name = ""
        /// Spelled as in the store data that Steam keeps on this computer. Nil when Steam did not tell.
        var type: String?
        var access = Access.unknown
    }

    var hasFamily = true
    var apps: [App] = []
}

/// What is known about the family, and how far it can be trusted.
enum FamilyEvidence: Equatable, Sendable {
    /// Steam said so just now, or a short while ago.
    case current(FamilyLibrary)
    /// An earlier answer. It still names the games, but it no longer proves who may play them.
    case outdated(FamilyLibrary, SyncProblem)
    /// There is no right to rely on: nobody connected this account, or Steam ended the connection.
    case denied(SyncProblem?)
    /// Steam could not be asked, and there is no earlier answer.
    case unavailable(SyncProblem)

    var problem: SyncProblem? {
        switch self {
        case .current:
            return nil
        case let .outdated(_, problem), let .unavailable(problem):
            return problem
        case let .denied(problem):
            return problem
        }
    }
}

/// Why a synchronization ended with less than it asked for. The raw value completes the key of its text.
enum SyncProblem: String, Error, Equatable, Sendable {
    case loginFailed = "LoginFailed"
    case loginExpired = "LoginExpired"
    case accessEnded = "AccessEnded"
    case familyUnavailable = "FamilyUnavailable"
    case familyOutdated = "FamilyOutdated"
    case familyNotForgotten = "FamilyNotForgotten"
    case namesUnavailable = "NamesUnavailable"

    var textKey: String { "Sync_Problem_\(rawValue)" }
}
