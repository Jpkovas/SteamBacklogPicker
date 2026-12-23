import Foundation

/// What is happening to the library, and how far it can be trusted.
struct SyncStatus: Equatable {
    enum Message: Equatable {
        case localOnly
        case reading
        case localLoaded
        case names(done: Int, total: Int)
        case ready
        case partial
        case connecting
        case waitingForApproval
        case connected
        case signedOut
        case canceled

        var textKey: String {
            switch self {
            case .localOnly:
                return "Sync_LocalOnly"
            case .reading:
                return "Sync_Reading"
            case .localLoaded:
                return "Sync_LocalLoaded"
            case .names:
                return "Sync_Names"
            case .ready:
                return "Sync_Ready"
            case .partial:
                return "Sync_Partial"
            case .connecting:
                return "Sync_Connecting"
            case .waitingForApproval:
                return "Sync_Waiting"
            case .connected:
                return "Sync_Connected"
            case .signedOut:
                return "Sync_SignedOut"
            case .canceled:
                return "Sync_Canceled"
            }
        }
    }

    var message = Message.localOnly
    var problem: SyncProblem?
    /// The address behind the QR code on screen. Whoever reads it can approve the login, so it is never kept elsewhere.
    var challenge: URL?
    var isConnecting = false
    /// Steam is being asked about the family and about missing names.
    var isCompleting = false
    var connectedAccount: String?
    var lastUpdated: Date?

    var isBusy: Bool { isConnecting || isCompleting }
}
