import XCTest
@testable import SteamBacklogPickerMac

final class SteamAppNameResolverTests: XCTestCase {
    private var temporaryDirectory: URL!
    private var cache: URL { temporaryDirectory.appendingPathComponent("steam-app-names.json") }

    override func setUpWithError() throws {
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SteamBacklogPickerNameResolverTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        StoreStub.reset()
    }

    override func tearDownWithError() throws {
        StoreStub.reset()
        if let temporaryDirectory {
            try? FileManager.default.removeItem(at: temporaryDirectory)
        }
    }

    func testOneRequestDescribesEveryAppAndTheCacheKeepsTheAnswer() {
        StoreStub.reset { url in
            (200, #"{"response":{"apps":[{"appid":10,"name":"Last Lantern","app_type":1},{"appid":20,"name":" Paint Box ","app_type":2},"#
                + #"{"appid":30},{"appid":40,"name":"Odd One","app_type":65536},{"appid":50,"name":"Not asked","app_type":1}]}}"#)
        }
        let expected = SteamAppAnswers(apps: [
            10: SteamAppDescription(name: "Last Lantern", type: "game"),
            20: SteamAppDescription(name: "Paint Box", type: "application"),
            40: SteamAppDescription(name: "Odd One", type: "other")
        ])

        XCTAssertEqual(makeResolver().describeApps([10, 20, 30, 40]), expected)
        XCTAssertEqual(StoreStub.requests.map(appIds), [[10, 20, 30, 40]])

        StoreStub.reset { _ in (500, "") }
        XCTAssertEqual(makeResolver().describeApps([10, 20, 40]), expected)
        XCTAssertTrue(StoreStub.requests.isEmpty)
    }

    func testLargeLibrariesAreAskedInBatches() {
        StoreStub.reset { [self] url in (200, batch(appIds(in: url).map { ($0, "Game \($0)") })) }

        let apps = makeResolver().describeApps(Set(1...250)).apps

        XCTAssertEqual(apps.count, 250)
        XCTAssertEqual(apps[250]?.name, "Game 250")
        XCTAssertEqual(StoreStub.requests.map { appIds(in: $0).count }.sorted(), [50, 100, 100])
    }

    func testStoreIsAskedForOneAppAtATimeWhenTheBatchIsRefused() {
        StoreStub.reset { url in
            guard url.host == "store.steampowered.com" else { return (403, "") }
            let isKnown = url.query?.contains("appids=10&") == true
            return (200, isKnown ? #"{"10":{"success":true,"data":{"type":"dlc","name":"Neon Orchard Extras"}}}"# : #"{"20":{"success":false}}"#)
        }

        XCTAssertEqual(
            makeResolver().describeApps([10, 20]),
            SteamAppAnswers(apps: [10: SteamAppDescription(name: "Neon Orchard Extras", type: "dlc")])
        )
        XCTAssertEqual(StoreStub.requests.count, 3)
    }

    func testOneAnswerIsEnoughToKnowThatSteamIsThere() {
        StoreStub.reset { url in
            url.query?.contains("appids=10&") == true ? (200, #"{"10":{"success":false}}"#) : (503, "")
        }
        XCTAssertEqual(makeResolver().describeApps([10, 20]), SteamAppAnswers(isComplete: false, isSilent: false))

        StoreStub.reset { _ in (503, "") }
        XCTAssertEqual(makeResolver().describeApps([10, 20]), SteamAppAnswers(isComplete: false, isSilent: true))
    }

    func testCacheIsScopedByLanguageAndExpires() {
        let initial = Date(timeIntervalSince1970: 1_700_000_000)
        StoreStub.reset { [self] url in (200, batch([(10, url.absoluteString.contains("22%7D") ? "Português" : "English")])) }
        let english = makeResolver(cacheTTL: 60, now: { initial })
        XCTAssertEqual(english.describeApps([10]).apps[10]?.name, "English")
        XCTAssertEqual(makeResolver(language: "brazilian", cacheTTL: 60, now: { initial }).describeApps([10]).apps[10]?.name, "Português")

        StoreStub.reset { [self] _ in (200, batch([(10, "Renamed")])) }
        XCTAssertEqual(english.describeApps([10]).apps[10]?.name, "English")
        XCTAssertEqual(makeResolver(cacheTTL: 60, now: { initial.addingTimeInterval(61) }).describeApps([10]).apps[10]?.name, "Renamed")
    }

    func testExpiredNamesAreKeptUntilTheStoreSendsNewerOnes() {
        let initial = Date(timeIntervalSince1970: 1_700_000_000)
        StoreStub.reset { [self] url in (200, batch(appIds(in: url).map { ($0, "Game \($0)") })) }
        _ = makeResolver(cacheTTL: 60, now: { initial }).describeApps([10, 20])

        // A later synchronization asks in groups, and the app may be closed before it reaches the last one.
        let later = makeResolver(cacheTTL: 60, now: { initial.addingTimeInterval(61) })
        _ = later.describeApps([10])

        XCTAssertEqual(later.recallApps([20]), [20: SteamAppDescription(name: "Game 20", type: "game")])
    }

    func testCachedNamesOfEarlierVersionsSurviveUntilTheStoreSendsTheirType() throws {
        try #"{"english:10":{"name":"Old Name","language":"english","fetchedAt":\#(Date().timeIntervalSinceReferenceDate - 60)}}"#
            .write(to: cache, atomically: true, encoding: .utf8)
        StoreStub.reset { _ in (503, "") }
        XCTAssertEqual(
            makeResolver().describeApps([10]),
            SteamAppAnswers(apps: [10: SteamAppDescription(name: "Old Name", type: nil)], isComplete: false, isSilent: true)
        )

        StoreStub.reset { [self] _ in (200, batch([(10, "Store Name")])) }
        XCTAssertEqual(makeResolver().describeApps([10]), SteamAppAnswers(apps: [10: SteamAppDescription(name: "Store Name", type: "game")]))
    }

    func testCancelledResolutionDoesNotFetchOrCreateCache() {
        StoreStub.reset { [self] _ in (200, batch([(10, "Name")])) }
        XCTAssertTrue(makeResolver(isCancelled: { true }).describeApps([10]).apps.isEmpty)
        XCTAssertTrue(StoreStub.requests.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: cache.path))
    }

    func testNetworkRequestsAreBoundedAndCancelledAtDeadline() {
        let started = Date()
        XCTAssertEqual(
            makeResolver(timeout: 0.2, maximumConcurrentRequests: 2).describeApps(Set(1...3_000)),
            SteamAppAnswers(isComplete: false, isSilent: true)
        )
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
        XCTAssertLessThanOrEqual(StoreStub.maximumActive, 2)
        XCTAssertGreaterThan(StoreStub.maximumActive, 0)
    }

    private func makeResolver(
        language: String = "english",
        cacheTTL: TimeInterval = 3_600,
        now: @escaping () -> Date = Date.init,
        isCancelled: @escaping () -> Bool = { false },
        timeout: TimeInterval = 5,
        maximumConcurrentRequests: Int = 4
    ) -> SteamAppNameResolver {
        SteamAppNameResolver(
            cacheURL: cache, language: language, cacheTTL: cacheTTL, now: now, isCancelled: isCancelled,
            timeout: timeout, maximumConcurrentRequests: maximumConcurrentRequests,
            sessionConfiguration: {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [StoreStub.self]
                return configuration
            }
        )
    }

    private func batch(_ apps: [(UInt32, String)]) -> String {
        #"{"response":{"apps":[\#(apps.map { #"{"appid":\#($0.0),"name":"\#($0.1)","app_type":1}"# }.joined(separator: ","))]}}"#
    }

    private func appIds(in url: URL) -> [UInt32] {
        let question = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "input_json" }?.value
        let json = question.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
        return (json?["appids"] as? [NSNumber] ?? []).map(\.uint32Value)
    }
}

/// Stands in for the Steam services. A nil answer keeps the request waiting, until the resolver cancels it at its deadline.
private final class StoreStub: URLProtocol {
    private static let lock = NSLock()
    private static var answer: (URL) -> (status: Int, body: String)? = { _ in nil }
    private static var asked: [URL] = []
    private static var active = 0
    private static var peak = 0
    private var isActive = false

    static var requests: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return asked
    }

    static var maximumActive: Int {
        lock.lock()
        defer { lock.unlock() }
        return peak
    }

    static func reset(answer: @escaping (URL) -> (status: Int, body: String)? = { _ in nil }) {
        lock.lock()
        defer { lock.unlock() }
        self.answer = answer
        asked = []
        active = 0
        peak = 0
    }

    private static func begin(_ url: URL) -> (status: Int, body: String)? {
        lock.lock()
        defer { lock.unlock() }
        asked.append(url)
        active += 1
        peak = max(peak, active)
        return answer(url)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        isActive = true
        guard let answer = Self.begin(url) else { return }
        let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {
        Self.lock.lock()
        defer { Self.lock.unlock() }
        if isActive { Self.active -= 1; isActive = false }
    }
}
