import XCTest
@testable import SteamBacklogPickerMac

/// How long a login and what Steam said about the family can be relied on.
final class SteamFamilySessionTests: XCTestCase {
    private let steam = FakeSteam()
    private let clock = FakeClock()
    private var directory: URL!
    private var answers: AccountFiles<FamilyLibrary>!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("SteamFamilySessionTests-\(UUID().uuidString)")
        answers = AccountFiles(directory: directory)
        steam.on(.familyApps, .apps([.init(id: 10, name: "Shared", owners: [FakeSteam.relative])]))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private let family = FamilyLibrary(apps: [.init(appId: 10, name: "Shared", type: "game", access: .shared)])

    // MARK: Login

    func testConnectShowsEveryNewCodeAndReturnsTheAccount() async throws {
        steam.on(.pollLogin, .waiting, .newCode("https://s.team/q/1/2", client: "77"), .waiting, .approval(of: FakeSteam.me))
        let session = makeSession()
        let codes = Collected<String>()

        let account = try await session.connect { codes.append($0.lastPathComponent) }

        XCTAssertEqual(account, FakeSteam.me)
        XCTAssertEqual(codes.all, ["1", "2"])
        let connected = await session.account
        XCTAssertEqual(connected, FakeSteam.me)
        XCTAssertEqual(clock.now, testNow.addingTimeInterval(20))
    }

    func testCodeThatNobodyReadsExpires() async {
        steam.on(.pollLogin, .waiting)
        let session = makeSession()

        await expect(.loginExpired, from: session)

        XCTAssertEqual(steam.questions(.pollLogin).count, 36, "Three minutes, one question every five seconds.")
    }

    func testShortOutageDoesNotCostTheLogin() async throws {
        steam.on(.pollLogin, .silence, .silence, .silence, .waiting, .silence, .silence, .silence, .approval(of: FakeSteam.me))
        let account = try await makeSession().connect { _ in }
        XCTAssertEqual(account, FakeSteam.me)

        steam.on(.pollLogin, .silence)
        await expect(.loginFailed, from: makeSession())
    }

    func testRefusedLoginFails() async {
        steam.on(.beginLogin, .status(429))
        await expect(.loginFailed, from: makeSession())

        steam.on(.beginLogin, .code("https://s.team/q/1/1"))
        steam.on(.pollLogin, .result(9))
        await expect(.loginFailed, from: makeSession())
    }

    func testApprovalThatComesTooLateConnectsNobody() async {
        let session = makeSession()
        steam.during(.pollLogin) { withUnsafeCurrentTask { $0?.cancel() } }
        await expectCancellation { _ = try await session.connect { _ in } }
        var account = await session.account
        XCTAssertNil(account)

        steam.during(.pollLogin) { try await session.disconnect() }
        await expectCancellation { _ = try await session.connect { _ in } }
        account = await session.account
        XCTAssertNil(account)
    }

    // MARK: Rights

    func testAnswerCountsForHalfAnHourWithoutTheConnection() async throws {
        let session = makeSession()
        _ = try await session.connect { _ in }
        let first = await session.evidence(for: FakeSteam.me, language: "english", online: true)
        XCTAssertEqual(first, .current(family))

        // The app was closed in between, and with it went the connection.
        let answered = clock.now
        for (minutes, expected) in [(0.0, FamilyEvidence.current(family)), (29, .current(family)), (30, .outdated(family, .familyOutdated)), (-1, .outdated(family, .familyOutdated))] {
            clock.set(answered.addingTimeInterval(minutes * 60))
            let evidence = await makeSession().evidence(for: FakeSteam.me, language: "english", online: true)
            XCTAssertEqual(evidence, expected, "\(minutes) minutes later")
        }
        XCTAssertEqual(steam.questions(.familyApps).count, 1)
    }

    func testFileOfTheFamilyNeverHoldsTheLogin() async throws {
        let session = makeSession()
        _ = try await session.connect { _ in }
        _ = await session.evidence(for: FakeSteam.me, language: "english", online: true)

        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let written = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined()

        XCTAssertTrue(written.contains("Shared"))
        let login = [FakeSteam.Answer.token(of: FakeSteam.me), "never used", "s.team", "cmVxdWVzdA", "18446744073709551615"]
        XCTAssertEqual(login.filter(written.contains), [], "The token, the refresh token, the code and the two numbers behind it.")
    }

    func testOnlyTheConnectedAccountAsksAndOnlyWithTheNetwork() async throws {
        let session = makeSession()
        steam.on(.pollLogin, .approval(of: FakeSteam.relative))
        _ = try await session.connect { _ in }

        let stranger = await session.evidence(for: FakeSteam.me, language: "english", online: true)
        let offline = await session.evidence(for: FakeSteam.relative, language: "english", online: false)

        XCTAssertEqual(stranger, .denied(nil))
        XCTAssertEqual(offline, .denied(nil))
        XCTAssertTrue(steam.questions(.familyGroup).isEmpty)
    }

    func testRefusalEndsTheConnectionAndForgetsTheAnswer() async throws {
        let session = makeSession()
        _ = try await session.connect { _ in }
        _ = await session.evidence(for: FakeSteam.me, language: "english", online: true)
        steam.on(.familyGroup, .status(401))

        let evidence = await session.evidence(for: FakeSteam.me, language: "english", online: true)

        XCTAssertEqual(evidence, .denied(.accessEnded))
        let account = await session.account
        XCTAssertNil(account)
        XCTAssertNil(answers.read(FakeSteam.me))
        let next = await session.evidence(for: FakeSteam.me, language: "english", online: true)
        XCTAssertEqual(next, .denied(nil))
    }

    func testOutageFallsBackOnTheEarlierAnswer() async throws {
        let session = makeSession()
        _ = try await session.connect { _ in }
        steam.on(.familyApps, .silence)
        let without = await session.evidence(for: FakeSteam.me, language: "english", online: true)
        XCTAssertEqual(without, .unavailable(.familyUnavailable))

        answers.write(family, for: FakeSteam.me, at: clock.now)
        let with = await session.evidence(for: FakeSteam.me, language: "english", online: true)

        XCTAssertEqual(with, .outdated(family, .familyUnavailable))
        let account = await session.account
        XCTAssertEqual(account, FakeSteam.me, "The connection outlives a request.")
    }

    func testAnswerThatArrivesAfterDisconnectingIsDropped() async throws {
        let session = makeSession()
        for answer in [FakeSteam.Answer.apps([]), .status(401), .silence] {
            _ = try await session.connect { _ in }
            steam.on(.familyApps, answer)
            steam.during(.familyApps) { try? await session.disconnect() }

            let evidence = await session.evidence(for: FakeSteam.me, language: "english", online: true)

            XCTAssertEqual(evidence, .denied(nil), "\(answer)")
            XCTAssertNil(answers.read(FakeSteam.me))
        }
    }

    func testDisconnectingForgetsTheAccountAndItsAnswer() async throws {
        let session = makeSession()
        _ = try await session.connect { _ in }
        _ = await session.evidence(for: FakeSteam.me, language: "english", online: true)
        XCTAssertNotNil(answers.read(FakeSteam.me))

        try await session.disconnect()

        let account = await session.account
        XCTAssertNil(account)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), [])
        try await session.disconnect()
    }

    func testAnswerThatCouldNotBeDeletedNoLongerCounts() async throws {
        let session = makeSession()
        _ = try await session.connect { _ in }
        _ = await session.evidence(for: FakeSteam.me, language: "english", online: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path) }
        try XCTSkipIf(FileManager.default.isDeletableFile(atPath: directory.appendingPathComponent("\(FakeSteam.me).json").path), "This user may delete anything.")

        do {
            try await session.disconnect()
            XCTFail("The file is still there.")
        } catch {
            XCTAssertEqual(error as? SyncProblem, .familyNotForgotten)
        }

        let evidence = await session.evidence(for: FakeSteam.me, language: "english", online: true)
        XCTAssertEqual(evidence, .denied(nil))
    }

    // MARK: Helpers

    private func makeSession() -> SteamFamilySession {
        let clock = clock
        return SteamFamilySession(client: steam.client, answers: answers, now: { clock.now }, pause: { clock.advance(by: $0) })
    }

    private func expect(_ problem: SyncProblem, from session: SteamFamilySession) async {
        do {
            _ = try await session.connect { _ in }
            XCTFail("Nobody approved this login.")
        } catch {
            XCTAssertEqual(error as? SyncProblem, problem)
        }
        let account = await session.account
        XCTAssertNil(account)
    }

    private func expectCancellation(_ login: @escaping @Sendable () async throws -> Void) async {
        do {
            try await Task(operation: login).value
            XCTFail("Whoever gave up is connected.")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
    }
}
