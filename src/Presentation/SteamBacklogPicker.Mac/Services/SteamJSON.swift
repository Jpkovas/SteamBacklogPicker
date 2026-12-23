import Foundation

/// Reads the JSON files that the Steam client writes.
enum SteamJSON {
    /// Steam rewrites these files in place without shortening them, so the end of an older, longer text can follow the current one.
    static func read(_ data: Data) -> Any? {
        if let value = try? JSONSerialization.jsonObject(with: data) {
            return value
        }
        return endOfFirstValue(in: data).flatMap { try? JSONSerialization.jsonObject(with: data[...$0]) }
    }

    /// The objects that describe the app itself. Everything else in its document is about achievements, cards, news or other games.
    static func appRecords(in json: Any) -> [[String: Any]] {
        if let record = json as? [String: Any] {
            let sections = record.filter { isAppSection($0.key) }.sorted { $0.key < $1.key }
            return [record] + sections.flatMap { appRecords(in: $0.value) }
        }
        // Steam also writes its sections as [name, content] pairs.
        let pairs = (json as? [Any] ?? []).compactMap { $0 as? [Any] }.filter { $0.count == 2 }
        return pairs.filter { ($0[0] as? String).map(isAppSection) == true }.flatMap { appRecords(in: $0[1]) }
    }

    private static func isAppSection(_ name: String) -> Bool {
        ["data", "appinfo", "common", "overview", "app_overview"].contains(name.lowercased())
    }

    private static func endOfFirstValue(in data: Data) -> Data.Index? {
        var depth = 0
        var isInText = false
        var isEscaped = false
        for (index, byte) in zip(data.indices, data) {
            guard !isEscaped else {
                isEscaped = false
                continue
            }
            switch byte {
            case UInt8(ascii: "\\"):
                isEscaped = isInText
            case UInt8(ascii: "\""):
                isInText.toggle()
            case UInt8(ascii: "{") where !isInText, UInt8(ascii: "[") where !isInText:
                depth += 1
            case UInt8(ascii: "}") where !isInText, UInt8(ascii: "]") where !isInText:
                depth -= 1
                if depth <= 0 {
                    return index
                }
            default:
                break
            }
        }
        return nil
    }
}
