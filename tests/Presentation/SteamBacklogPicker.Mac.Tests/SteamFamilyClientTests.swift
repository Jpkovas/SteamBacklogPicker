import XCTest
@testable import SteamBacklogPickerMac

/// What goes to Steam, and what is made of its answers.
final class SteamFamilyClientTests: XCTestCase {
    private let steam = FakeSteam()

    func testLoginAsksForACodeAsTheSteamClient() async throws {
        let login = try await steam.client.beginLogin()

        XCTAssertEqual(login.challenge.absoluteString, "https://s.team/q/1/1")
        XCTAssertEqual(login.interval, 5)
        let question = try XCTUnwrap(steam.questions(.beginLogin).first)
        XCTAssertEqual(question.request.httpMethod, "POST")
        XCTAssertEqual(
            question.request.url?.absoluteString,
            "https://api.steampowered.com/IAuthenticationService/BeginAuthSessionViaQR/v1/"
        )
        XCTAssertEqual(question.input["platform_type"] as? Int, 1)
        XCTAssertEqual(question.input["device_friendly_name"] as? String, "Steam Backlog Picker")
        XCTAssertNil(question.token)
    }

    func testOnlyCodesThatLeadToSteamAreShown() async {
        let addresses = [
            "http://s.team/q/1/1", "https://s.team.example/q/1/1", "https://example.com/q/1/1", "steam://run/10", "",
            "https://s.team/" + String(repeating: "a", count: 1024)
        ]
        for address in addresses {
            steam.on(.beginLogin, .code(address))
            await expect(.unreadable, address) { _ = try await $0.beginLogin() }
        }
    }

    func testSteamCannotAskForAnUnreasonablePace() async throws {
        for (asked, used) in [(0.0, 1.0), (7, 7), (900, 30)] {
            steam.on(.beginLogin, .code("https://s.team/q/1/1", interval: asked))
            let interval = try await steam.client.beginLogin().interval
            XCTAssertEqual(interval, used)
        }
    }

    func testPollFollowsTheCodesUntilTheApproval() async throws {
        steam.on(.pollLogin, .waiting, .newCode("https://s.team/q/1/2", client: "77"), .approval(of: FakeSteam.me))
        let client = steam.client
        var login = try await client.beginLogin()

        var sessions: [String?] = []
        var codes: [String] = []
        for _ in 0..<3 {
            sessions.append(try await client.poll(&login)?.account)
            codes.append(login.challenge.lastPathComponent)
        }

        XCTAssertEqual(sessions, [nil, nil, FakeSteam.me])
        XCTAssertEqual(codes, ["1", "2", "2"])
        let questions = steam.questions(.pollLogin).map(\.input)
        // The number is larger than the ones that JavaScript and most decoders keep exact.
        XCTAssertEqual(questions.map { $0["client_id"] as? String }, ["18446744073709551615", "18446744073709551615", "77"])
        XCTAssertEqual(Set(questions.map { $0["request_id"] as? String }), ["cmVxdWVzdA=="])
    }

    func testApprovalNeedsATokenThatNamesAnAccount() async throws {
        let client = steam.client
        for token in ["abc", "a.b.c", FakeSteam.Answer.token(of: "local"), FakeSteam.Answer.token(of: "1"), FakeSteam.Answer.token(of: "../me")] {
            steam.on(.pollLogin, .says(#"{"access_token":"\#(token)"}"#))
            await expect(.unreadable, token) { _ in
                var login = try await client.beginLogin()
                _ = try await client.poll(&login)
            }
        }
    }

    func testApprovalWithoutAWayInIsNotAWait() async {
        steam.on(.pollLogin, .says(#"{"refresh_token":"never used","account_name":"somebody","had_remote_interaction":true}"#))
        await expect(.unreadable, "Steam approved and kept the token.") { client in
            var login = try await client.beginLogin()
            _ = try await client.poll(&login)
        }
    }

    func testFamilyAsksForEverythingWithTheTokenOfTheLogin() async throws {
        _ = try await steam.client.family(of: steam.session(), language: "brazilian")

        let group = try XCTUnwrap(steam.questions(.familyGroup).first)
        XCTAssertEqual(group.input["steamid"] as? String, FakeSteam.me)
        let apps = try XCTUnwrap(steam.questions(.familyApps).first)
        XCTAssertEqual(apps.request.httpMethod, "GET")
        XCTAssertEqual(apps.token, FakeSteam.Answer.token(of: FakeSteam.me))
        XCTAssertEqual(apps.input["family_groupid"] as? String, "4242")
        XCTAssertEqual(apps.input["steamid"] as? String, FakeSteam.me)
        XCTAssertEqual(apps.input["language"] as? String, "brazilian")
        for option in ["include_own", "include_excluded", "include_non_games"] {
            XCTAssertEqual(apps.input[option] as? Bool, true, option)
        }
    }

    func testSomeoneWithoutAFamilyIsNotAFailure() async throws {
        steam.on(.familyGroup, .noFamily)

        let family = try await steam.client.family(of: steam.session(), language: "english")

        XCTAssertEqual(family, FamilyLibrary(hasFamily: false))
        XCTAssertTrue(steam.questions(.familyApps).isEmpty)
    }

    func testFailuresTellWhatHappenedAndNeverTheToken() async throws {
        let session = try await steam.session()
        let cases: [(FakeSteam.Answer, SteamFamilyClient.Failure)] = [
            (.status(401), .refused(401)), (.status(403), .refused(403)), (.status(500), .answered(500)),
            (.result(5), .refused(5)), (.result(15), .refused(15)), (.result(21), .refused(21)), (.result(26), .refused(26)),
            (.result(27), .refused(27)),
            (.result(2), .answered(2)), (.page("<html></html>"), .unreadable), (.says("[]"), .unreadable), (.silence, .unreachable)
        ]
        for (answer, failure) in cases {
            steam.on(.familyApps, answer)
            await expect(failure, "\(answer)") { _ = try await $0.family(of: session, language: "english") }
        }
    }

    func testGivingUpIsNotAFailureOfSteam() async {
        steam.during(.beginLogin) {
            withUnsafeCurrentTask { $0?.cancel() }
            throw URLError(.cancelled)
        }
        do {
            _ = try await Task { [steam] in try await steam.client.beginLogin() }.value
            XCTFail("Nobody waits for the answer anymore.")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
    }

    private func expect(_ failure: SteamFamilyClient.Failure, _ message: String, from request: (SteamFamilyClient) async throws -> Void) async {
        do {
            try await request(steam.client)
            XCTFail("No failure: \(message)")
        } catch {
            XCTAssertEqual(error as? SteamFamilyClient.Failure, failure, message)
            XCTAssertFalse("\(error) \(error.localizedDescription)".contains(FakeSteam.Answer.token(of: FakeSteam.me)), message)
        }
    }
}
