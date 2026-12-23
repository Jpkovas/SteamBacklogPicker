import Foundation

/// One JSON file per Steam account. Without a folder the contents live only as long as the app does.
/// A file that cannot be used counts as no file at all.
final class AccountFiles<Content: Codable & Sendable>: @unchecked Sendable {
    struct Record: Codable, Sendable {
        var version = 1
        var account: String
        var savedAt: Date
        var content: Content
    }

    private let directory: URL?
    private let limit: Int
    private let lock = NSLock()
    /// What could not be written, or has no folder to go to. It wins over an older file.
    private var unwritten: [String: Record] = [:]

    init(directory: URL?, limit: Int = 20 * 1024 * 1024) {
        self.directory = directory
        self.limit = limit
    }

    func read(_ account: String) -> Record? {
        lock.lock()
        defer { lock.unlock() }
        if let record = unwritten[account] {
            return record
        }
        guard let data = file(of: account).flatMap({ AppFiles.read($0, limit: limit) }),
              let record = try? JSONDecoder().decode(Record.self, from: data),
              record.version == 1, record.account == account
        else { return nil }
        return record
    }

    func write(_ content: Content, for account: String, at date: Date) {
        lock.lock()
        defer { lock.unlock() }
        let record = Record(account: account, savedAt: date, content: content)
        unwritten[account] = record
        guard let url = file(of: account), let data = try? JSONEncoder().encode(record), data.count <= limit else { return }
        if (try? AppFiles.write(data, to: url)) != nil {
            unwritten[account] = nil
        }
    }

    func delete(_ account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        unwritten[account] = nil
        guard let url = file(of: account), FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }

    private func file(of account: String) -> URL? {
        guard let directory, let name = SteamAccount.normalized(account) else { return nil }
        return directory.appendingPathComponent("\(name).json")
    }
}
