import Foundation
@testable import SteamBacklogPickerMac

/// The day used by every test that depends on the clock.
let testNow = Date(timeIntervalSince1970: 1_797_778_800) // 2026-12-20 15:00 UTC

func testGame(
    _ appId: UInt32,
    _ title: String,
    minutes: Int? = nil,
    recentMinutes: Int? = nil,
    idleDays: Double? = nil,
    installed: Bool = false,
    size: Int64? = nil,
    category: ProductCategory = .game,
    metadata: GameMetadata = GameMetadata()
) -> GameEntry {
    GameEntry(
        storefront: .steam,
        steamAppId: appId,
        title: title,
        ownershipType: .owned,
        installState: installed ? .installed : .available,
        productCategory: category,
        sizeOnDisk: size,
        lastPlayed: idleDays.map { testNow.addingTimeInterval(-$0 * 86_400) },
        tags: [],
        deckCompatibility: .unknown,
        playtimeMinutes: minutes,
        recentPlaytimeMinutes: recentMinutes,
        metadata: metadata
    )
}

/// The formatter with its calendar in the time zone of `testNow`, wherever the tests run.
func testFormatter(_ language: AppLanguage) -> GameTextFormatter {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return GameTextFormatter(language: language, calendar: calendar)
}

extension SteamLibraryService {
    /// Reads the library and names it, like a synchronization does without the family.
    func loadLibrary() -> [GameEntry] {
        var library = readLocal()
        library.describe(appNameResolver.describeApps(Set(library.undescribed)).apps)
        return library.games
    }
}

/// Preferences that live in memory. A suite of its own would leave a file in the Library folder of whoever runs the tests.
final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    override func object(forKey defaultName: String) -> Any? { values[defaultName] }
    override func string(forKey defaultName: String) -> String? { values[defaultName] as? String }
    override func data(forKey defaultName: String) -> Data? { values[defaultName] as? Data }
    override func set(_ value: Any?, forKey defaultName: String) { values[defaultName] = value }
}
