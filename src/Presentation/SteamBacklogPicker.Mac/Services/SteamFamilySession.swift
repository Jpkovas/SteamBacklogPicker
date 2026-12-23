import Foundation

/// The Steam account that somebody connected with the QR code. The credentials live only in this object, never on disk.
/// The rules are the ones of the Windows and Linux apps.
actor SteamFamilySession {
    typealias Pause = @Sendable (TimeInterval) async throws -> Void

    private static let loginLasts: TimeInterval = 3 * 60
    private static let rightsLast: TimeInterval = 30 * 60
    /// A phone that changes networks costs a request or two, not the whole login.
    private static let toleratedFailures = 3

    private let client: SteamFamilyClient
    private let answers: AccountFiles<FamilyLibrary>
    private let now: @Sendable () -> Date
    private let pause: Pause
    private var session: SteamFamilyClient.Session?
    /// The latest thing that went wrong with Steam, for the diagnostic log. It never holds an address or a credential.
    private(set) var lastFailure: SteamFamilyClient.Failure?
    private var logins = 0
    /// Accounts whose earlier answers no longer count, even when their file could not be deleted.
    private var denied = Set<String>()

    init(
        client: SteamFamilyClient = SteamFamilyClient(),
        answers: AccountFiles<FamilyLibrary> = AccountFiles(directory: nil),
        now: @escaping @Sendable () -> Date = { Date() },
        pause: @escaping Pause = { try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }
    ) {
        self.client = client
        self.answers = answers
        self.now = now
        self.pause = pause
    }

    var account: String? { session?.account }

    /// Shows a QR code, waits for somebody to approve it in the Steam app and returns the account.
    func connect(showing challenge: @escaping @Sendable (URL) async -> Void) async throws -> String {
        session = nil
        lastFailure = nil
        logins += 1
        let attempt = logins
        do {
            var login = try await client.beginLogin()
            await challenge(login.challenge)
            let end = now().addingTimeInterval(Self.loginLasts)
            var failures = 0
            while now() < end {
                try await pause(login.interval)
                let shown = login.challenge
                let approved: SteamFamilyClient.Session?
                do {
                    approved = try await client.poll(&login)
                    failures = 0
                } catch SteamFamilyClient.Failure.unreachable where failures < Self.toleratedFailures {
                    failures += 1
                    continue
                }
                // Whoever gave up must not end up connected by a late approval.
                try Task.checkCancellation()
                guard attempt == logins else { throw CancellationError() }
                if let approved {
                    session = approved
                    return approved.account
                }
                if login.challenge != shown {
                    await challenge(login.challenge)
                }
            }
            throw SyncProblem.loginExpired
        } catch let failure as SteamFamilyClient.Failure {
            lastFailure = failure
            throw SyncProblem.loginFailed
        }
    }

    /// What is known about the family of an account. Only the connected account can ask Steam.
    func evidence(for account: String, language: String, online: Bool) async -> FamilyEvidence {
        let earlier = denied.contains(account) ? nil : answers.read(account)
        guard online, let session, session.account == account else {
            guard let earlier else { return .denied(nil) }
            let age = now().timeIntervalSince(earlier.savedAt)
            return age >= 0 && age < Self.rightsLast ? .current(earlier.content) : .outdated(earlier.content, .familyOutdated)
        }

        lastFailure = nil
        do {
            let family = try await client.family(of: session, language: language)
            // Somebody may have disconnected while Steam was answering.
            guard self.session == session else { return .denied(nil) }
            answers.write(family, for: account, at: now())
            denied.remove(account)
            return .current(family)
        } catch SteamFamilyClient.Failure.refused(let reason) {
            guard self.session == session else { return .denied(nil) }
            lastFailure = .refused(reason)
            self.session = nil
            denied.insert(account)
            try? answers.delete(account)
            return .denied(.accessEnded)
        } catch {
            guard self.session == session else { return .denied(nil) }
            lastFailure = error as? SteamFamilyClient.Failure
            return earlier.map { .outdated($0.content, .familyUnavailable) } ?? .unavailable(.familyUnavailable)
        }
    }

    /// Forgets the credentials and what Steam answered with them.
    func disconnect() throws {
        logins += 1
        guard let account = session?.account else { return }
        session = nil
        denied.insert(account)
        do {
            try answers.delete(account)
        } catch {
            throw SyncProblem.familyNotForgotten
        }
    }
}
