import Foundation

/// The few questions that this app asks about a Steam account, over the public Web API.
/// Addresses and answers carry credentials, so no error here ever repeats them.
struct SteamFamilyClient: Sendable {
    typealias Send = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    /// A login that somebody still has to approve in the Steam app.
    struct Login: Equatable, Sendable {
        fileprivate(set) var clientId: String
        fileprivate let requestId: String
        /// The address behind the QR code. Whoever reads it can approve the login, so it is shown and never kept.
        fileprivate(set) var challenge: URL
        let interval: TimeInterval
    }

    struct Session: Equatable, Sendable {
        let account: String
        fileprivate let accessToken: String
    }

    enum Failure: Error, Equatable {
        /// Steam no longer accepts the session, for this reason.
        case refused(Int)
        /// Steam answered, but not with what was asked.
        case answered(Int)
        case unreadable
        case unreachable
    }

    /// The Steam client is the kind of device that the Windows and Linux apps log in as.
    private static let platform = 1
    private static let deviceName = "Steam Backlog Picker"
    private static let maximumBytes = 32 * 1024 * 1024
    /// Wrong password, denied, not logged on, revoked and expired.
    private static let refusals: Set<Int> = [5, 15, 21, 26, 27]
    private static let host = "https://api.steampowered.com"

    private let send: Send

    init(send: @escaping Send = Self.overNetwork()) {
        self.send = send
    }

    static func overNetwork() -> Send {
        // Nothing about these requests may reach the disk.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 60
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        let session = URLSession(configuration: configuration)
        return { request in
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else { throw Failure.unreadable }
            return (data, response)
        }
    }

    // MARK: Login

    func beginLogin() async throws -> Login {
        struct Device: Encodable {
            let device_friendly_name: String
            let platform_type: Int
        }
        struct Question: Encodable {
            let device_friendly_name: String
            let platform_type: Int
            let device_details: Device
        }
        struct Answer: Decodable {
            let client_id: SteamNumber
            let request_id: String
            let challenge_url: String
            let interval: Double?
        }
        let answer: Answer = try await post("IAuthenticationService/BeginAuthSessionViaQR/v1", Question(
            device_friendly_name: Self.deviceName,
            platform_type: Self.platform,
            device_details: Device(device_friendly_name: Self.deviceName, platform_type: Self.platform)
        ))
        guard let challenge = Self.challenge(answer.challenge_url), !answer.request_id.isEmpty else { throw Failure.unreadable }
        return Login(
            clientId: answer.client_id.text,
            requestId: answer.request_id,
            challenge: challenge,
            interval: min(max(answer.interval ?? 5, 1), 30)
        )
    }

    /// The session, or nil while nobody approved the login. Steam replaces the code from time to time.
    func poll(_ login: inout Login) async throws -> Session? {
        struct Question: Encodable {
            let client_id: String
            let request_id: String
        }
        struct Answer: Decodable {
            let new_client_id: SteamNumber?
            let new_challenge_url: String?
            let access_token: String?
            let refresh_token: String?
        }
        let answer: Answer = try await post(
            "IAuthenticationService/PollAuthSessionStatus/v1",
            Question(client_id: login.clientId, request_id: login.requestId)
        )
        if let clientId = answer.new_client_id {
            login.clientId = clientId.text
        }
        if let challenge = answer.new_challenge_url.flatMap(Self.challenge) {
            login.challenge = challenge
        }
        guard let token = answer.access_token, !token.isEmpty else {
            // An approval that Steam sends without a way in must not look like a code that nobody approved.
            guard answer.refresh_token?.isEmpty ?? true else { throw Failure.unreadable }
            return nil
        }
        guard let account = SteamAccount.holder(ofToken: token) else { throw Failure.unreadable }
        return Session(account: account, accessToken: token)
    }

    /// Steam's codes always lead to its own short address.
    private static func challenge(_ text: String) -> URL? {
        guard text.utf8.count <= 1024, let url = URL(string: text), url.scheme == "https", url.host == "s.team" else { return nil }
        return url
    }

    // MARK: Family

    func family(of session: Session, language: String) async throws -> FamilyLibrary {
        struct GroupQuestion: Encodable {
            let steamid: String
            let include_family_group_response = false
        }
        struct GroupAnswer: Decodable {
            let family_groupid: SteamNumber?
            let is_not_member_of_any_group: Bool?
        }
        struct LibraryQuestion: Encodable {
            let family_groupid: String
            let steamid: String
            let language: String
            let include_own = true
            let include_excluded = true
            let include_non_games = true
        }
        struct LibraryAnswer: Decodable {
            struct App: Decodable {
                let appid: UInt32?
                let name: String?
                let app_type: Int?
                let exclude_reason: Int?
                let owner_steamids: [SteamNumber]?
            }
            let apps: [App]?
        }

        let group: GroupAnswer = try await get(
            "IFamilyGroupsService/GetFamilyGroupForUser/v1", GroupQuestion(steamid: session.account), as: session
        )
        if group.is_not_member_of_any_group == true {
            return FamilyLibrary(hasFamily: false)
        }
        guard let id = group.family_groupid?.text, id != "0" else { throw Failure.unreadable }

        let library: LibraryAnswer = try await get(
            "IFamilyGroupsService/GetSharedLibraryApps/v1",
            LibraryQuestion(family_groupid: id, steamid: session.account, language: language),
            as: session
        )
        return FamilyLibrary(apps: (library.apps ?? []).compactMap { app in
            guard let appId = app.appid, appId != 0 else { return nil }
            let owners = (app.owner_steamids ?? []).map(\.text).filter { $0 != "0" }
            let access: FamilyLibrary.Access = owners.contains(session.account) ? .owned
                : (app.exclude_reason ?? 0) != 0 ? .excluded
                : owners.isEmpty ? .unknown : .shared
            return FamilyLibrary.App(
                appId: appId,
                name: app.name ?? "",
                type: app.app_type.flatMap { $0 > 0 ? SteamAppType.name($0) : nil },
                access: access
            )
        })
    }

    // MARK: Requests

    private struct Envelope<Body: Decodable>: Decodable {
        let response: Body
    }

    /// Steam writes 64-bit numbers as text, since a JavaScript number cannot hold them.
    private struct SteamNumber: Decodable {
        let text: String

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let number = try? container.decode(UInt64.self) {
                text = String(number)
            } else if let number = UInt64(try container.decode(String.self)) {
                text = String(number)
            } else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a number.")
            }
        }
    }

    private func post<Question: Encodable, Body: Decodable>(_ method: String, _ question: Question) async throws -> Body {
        guard let url = URL(string: "\(Self.host)/\(method)/") else { throw Failure.unreadable }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(try form(["input_json": json(question)]).utf8)
        return try await answer(to: request)
    }

    private func get<Question: Encodable, Body: Decodable>(_ method: String, _ question: Question, as session: Session) async throws -> Body {
        let query = try form(["access_token": session.accessToken, "input_json": json(question)])
        guard let url = URL(string: "\(Self.host)/\(method)/?\(query)") else { throw Failure.unreadable }
        return try await answer(to: URLRequest(url: url))
    }

    private func json<Question: Encodable>(_ question: Question) throws -> String {
        String(decoding: try JSONEncoder().encode(question), as: UTF8.self)
    }

    private func form(_ fields: KeyValuePairs<String, String>) -> String {
        // Unlike URLComponents, this also escapes the plus sign, which servers read as a space.
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return fields
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "")" }
            .joined(separator: "&")
    }

    private func answer<Body: Decodable>(to request: URLRequest) async throws -> Body {
        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await send(request)
        } catch let failure as Failure {
            throw failure
        } catch {
            // The system's error would name the address, and with it the token.
            try Task.checkCancellation()
            throw Failure.unreachable
        }

        guard response.statusCode != 401, response.statusCode != 403 else { throw Failure.refused(response.statusCode) }
        guard (200..<300).contains(response.statusCode) else { throw Failure.answered(response.statusCode) }
        if let result = response.value(forHTTPHeaderField: "x-eresult").flatMap(Int.init), result != 1 {
            throw Self.refusals.contains(result) ? Failure.refused(result) : Failure.answered(result)
        }
        guard data.count <= Self.maximumBytes, let envelope = try? JSONDecoder().decode(Envelope<Body>.self, from: data) else {
            throw Failure.unreadable
        }
        return envelope.response
    }
}
