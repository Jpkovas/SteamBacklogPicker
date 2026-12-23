import XCTest
@testable import SteamBacklogPickerMac

/// Lets other tasks run until something happens. A test that waits forever says less than one that fails.
@MainActor
func waitUntil(_ happened: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
    let end = Date().addingTimeInterval(10)
    while !happened() {
        guard Date() < end else { return XCTFail("It never happened.", file: file, line: line) }
        await Task.yield()
    }
}

/// A clock that only moves when somebody moves it.
final class FakeClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date = testNow

    var now: Date { lock.withLock { date } }

    func set(_ date: Date) {
        lock.withLock { self.date = date }
    }

    func advance(by seconds: TimeInterval) {
        lock.withLock { date += seconds }
    }
}

/// Values that arrive from other threads.
final class Collected<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Value] = []

    var all: [Value] { lock.withLock { values } }

    func append(_ value: Value) {
        lock.withLock { values.append(value) }
    }
}

/// A store that knows a few names, and what an earlier answer said.
final class FakeStoreNames: SteamAppNameResolving, @unchecked Sendable {
    private let known: @Sendable (UInt32) -> SteamAppDescription?
    private let remembered: @Sendable (UInt32) -> SteamAppDescription?
    private let isReachable: Bool
    let asked = Collected<Set<UInt32>>()

    init(
        remembering remembered: @escaping @Sendable (UInt32) -> SteamAppDescription? = { _ in nil },
        knowing known: @escaping @Sendable (UInt32) -> SteamAppDescription? = { _ in nil },
        isReachable: Bool = true
    ) {
        self.known = known
        self.remembered = remembered
        self.isReachable = isReachable
    }

    func describeApps(_ appIds: Set<UInt32>) -> SteamAppAnswers {
        asked.append(appIds)
        return isReachable ? SteamAppAnswers(apps: describe(appIds, with: known)) : SteamAppAnswers(isComplete: false, isSilent: true)
    }

    func recallApps(_ appIds: Set<UInt32>) -> [UInt32: SteamAppDescription] {
        describe(appIds, with: remembered)
    }

    private func describe(_ appIds: Set<UInt32>, with source: (UInt32) -> SteamAppDescription?) -> [UInt32: SteamAppDescription] {
        Dictionary(uniqueKeysWithValues: appIds.compactMap { id in source(id).map { (id, $0) } })
    }
}

final class FakeDiagnosticLogger: DiagnosticLogging {
    private(set) var infoMessages: [String] = []
    private(set) var errorMessages: [String] = []

    func info(_ message: String) {
        infoMessages.append(message)
    }

    func error(_ message: String) {
        errorMessages.append(message)
    }
}
