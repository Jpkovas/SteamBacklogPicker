import Foundation

/// Choices about the app itself. Filters and draw modes live in `SelectionPreferences`.
struct AppSettings: Codable, Equatable {
    var librarySort = LibrarySort.title
    /// Runs a few titles past the player before it reveals the drawn game.
    var showsSuspense = true
    /// Without it, the app uses only what is on this computer.
    var isNetworkEnabled = true

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // An order from a newer version must not turn the network back on.
        librarySort = (try? container.decodeIfPresent(LibrarySort.self, forKey: .librarySort)) ?? .title
        showsSuspense = try container.decodeIfPresent(Bool.self, forKey: .showsSuspense) ?? true
        isNetworkEnabled = try container.decodeIfPresent(Bool.self, forKey: .isNetworkEnabled) ?? true
    }
}
