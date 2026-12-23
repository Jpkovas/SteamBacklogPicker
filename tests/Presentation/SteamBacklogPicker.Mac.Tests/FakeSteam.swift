import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import SteamBacklogPickerMac

/// Answers like Steam's services, without a network, and remembers what it was asked.
/// By default it approves every login at once and knows a family without games.
final class FakeSteam: @unchecked Sendable {
    static let me = "76561198000000001"
    static let relative = "76561198000000002"

    enum Method: String {
        case beginLogin = "BeginAuthSessionViaQR"
        case pollLogin = "PollAuthSessionStatus"
        case familyGroup = "GetFamilyGroupForUser"
        case familyApps = "GetSharedLibraryApps"
    }

    struct Question {
        let method: Method
        let request: URLRequest
        let token: String?
        let input: [String: Any]
    }

    enum Answer {
        /// The content of the response.
        case says(String)
        /// Steam's own number for what went wrong.
        case result(Int)
        case status(Int)
        case page(String)
        case silence
    }

    struct App {
        var id: UInt32
        var name = ""
        var type: Int? = 1
        var owners: [String] = []
        var excluded = 0
    }

    private let lock = NSLock()
    private var answers: [Method: [Answer]] = [
        .beginLogin: [.code("https://s.team/q/1/1")],
        .pollLogin: [.approval(of: me)],
        .familyGroup: [.family],
        .familyApps: [.apps([])]
    ]
    private var interruptions: [Method: @Sendable () async throws -> Void] = [:]
    private var asked: [Question] = []

    /// The answers in turn. The last one stays.
    func on(_ method: Method, _ answers: Answer...) {
        lock.withLock { self.answers[method] = answers }
    }

    /// What happens while Steam thinks about its answer.
    func during(_ method: Method, _ action: (@Sendable () async throws -> Void)?) {
        lock.withLock { interruptions[method] = action }
    }

    func questions(_ method: Method) -> [Question] {
        lock.withLock { asked.filter { $0.method == method } }
    }

    var client: SteamFamilyClient {
        SteamFamilyClient { try await self.respond(to: $0) }
    }

    /// The session that a login leaves. The client makes no other.
    func session(of account: String = me) async throws -> SteamFamilyClient.Session {
        on(.pollLogin, .approval(of: account))
        var login = try await client.beginLogin()
        let session = try await client.poll(&login)
        return try XCTUnwrap(session)
    }

    private func respond(to request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = try XCTUnwrap(request.url)
        let question = try read(request, at: url)
        let (answer, interruption) = lock.withLock { () -> (Answer?, (@Sendable () async throws -> Void)?) in
            asked.append(question)
            let rest = answers[question.method] ?? []
            if rest.count > 1 {
                answers[question.method] = Array(rest.dropFirst())
            }
            return (rest.first, interruptions[question.method])
        }
        try await interruption?()

        var status = 200
        var headers = ["x-eresult": "1"]
        var body = #"{"response":{}}"#
        switch try XCTUnwrap(answer) {
        case let .says(content):
            body = #"{"response":\#(content)}"#
        case let .result(number):
            headers["x-eresult"] = String(number)
        case let .status(code):
            status = code
            headers = [:]
            body = "<html><title>Refused</title></html>"
        case let .page(content):
            headers = [:]
            body = content
        case .silence:
            // The real error names the address too, and with it the token.
            throw URLError(.networkConnectionLost, userInfo: [NSURLErrorFailingURLStringErrorKey: url.absoluteString])
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
        return (Data(body.utf8), try XCTUnwrap(response))
    }

    private func read(_ request: URLRequest, at url: URL) throws -> Question {
        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host, "api.steampowered.com")
        let method = try XCTUnwrap(url.pathComponents.lazy.compactMap(Method.init).first, url.path)
        var form = URLComponents()
        form.percentEncodedQuery = try request.httpBody.map { String(decoding: $0, as: UTF8.self) } ?? XCTUnwrap(url.query)
        let fields = Dictionary(uniqueKeysWithValues: (form.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        let input = try JSONSerialization.jsonObject(with: Data(XCTUnwrap(fields["input_json"]).utf8))
        return Question(method: method, request: request, token: fields["access_token"], input: try XCTUnwrap(input as? [String: Any]))
    }
}

extension FakeSteam.Answer {
    static let waiting = Self.says(#"{"had_remote_interaction":false}"#)
    static let family = Self.says(#"{"family_groupid":"4242","is_not_member_of_any_group":false}"#)
    static let noFamily = Self.says(#"{"is_not_member_of_any_group":true}"#)

    static func code(_ address: String, interval: Double = 5) -> Self {
        .says(#"{"client_id":"18446744073709551615","request_id":"cmVxdWVzdA==","interval":\#(interval),"challenge_url":"\#(address)"}"#)
    }

    static func newCode(_ address: String, client: String) -> Self {
        .says(#"{"new_client_id":"\#(client)","new_challenge_url":"\#(address)","had_remote_interaction":false}"#)
    }

    static func approval(of account: String) -> Self {
        .says(#"{"refresh_token":"never used","access_token":"\#(token(of: account))","account_name":"somebody","had_remote_interaction":true}"#)
    }

    static func token(of account: String) -> String {
        let claims = Data(#"{"iss":"steam","sub":"\#(account)","aud":["web"]}"#.utf8).base64EncodedString()
        // Tokens use the alphabet for addresses, without the filling at the end.
        return "e30." + claims.replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") + ".c2ln"
    }

    static func apps(_ apps: [FakeSteam.App]) -> Self {
        let list = apps.map { app -> [String: Any] in
            var fields: [String: Any] = ["appid": app.id, "name": app.name, "owner_steamids": app.owners]
            fields["app_type"] = app.type
            fields["exclude_reason"] = app.excluded == 0 ? nil : app.excluded
            return fields
        }
        let data = try? JSONSerialization.data(withJSONObject: ["apps": list])
        return .says(String(decoding: data ?? Data(), as: UTF8.self))
    }
}
