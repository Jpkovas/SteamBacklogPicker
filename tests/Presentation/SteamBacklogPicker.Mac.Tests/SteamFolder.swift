import Foundation

/// A Steam folder with one profile, and otherwise only what a test writes into it.
final class SteamFolder {
    static let user: UInt64 = 76_561_198_000_000_001

    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("SteamFolder-\(UUID().uuidString)", isDirectory: true)
        try write(#""LibraryFolders" { "0" { "path" "\#(url.path)" } }"#, to: "steamapps/libraryfolders.vdf")
        try write(#""users" { "\#(Self.user)" { "MostRecent" "1" } }"#, to: "config/loginusers.vdf")
    }

    func remove() {
        try? FileManager.default.removeItem(at: url)
    }

    func writeActivity(_ apps: String, user: UInt64 = user) throws {
        try write(#""UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "apps" { \#(apps) } } } } }"#,
                  to: "userdata/\(user)/config/localconfig.vdf")
    }

    func writeAchievements(_ json: String) throws {
        try write(json, to: "userdata/\(Self.user)/config/librarycache/achievement_progress.json")
    }

    func writeManifest(_ appId: Int, _ content: String = "") throws {
        try write(#""AppState" { "appid" "\#(appId)" "name" "Installed \#(appId)" "StateFlags" "4" \#(content) }"#,
                  to: "steamapps/appmanifest_\(appId).acf")
    }

    func write(_ content: String, to path: String) throws {
        try content.write(to: makeURL(path), atomically: true, encoding: .utf8)
    }

    func makeURL(_ path: String) throws -> URL {
        let file = url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        return file
    }
}
