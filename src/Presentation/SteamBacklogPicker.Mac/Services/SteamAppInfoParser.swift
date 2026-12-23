import Foundation
import libzstd

struct SteamAppInfoParser {
    private static let maximumFileBytes = 512 * 1024 * 1024
    private static let maximumPayloadBytes = 16 * 1024 * 1024

    /// The file describes every app the Steam client has ever seen. `appIds` skips the ones nobody asked about.
    func parseAppMetadata(from url: URL, limitedTo appIds: Set<UInt32>? = nil) -> [UInt32: SteamAppInfoMetadata] {
        guard url.isFileURL, let file = try? FileHandle(forReadingFrom: url) else { return [:] }
        defer { try? file.close() }
        guard let length = try? file.seekToEnd(), length <= UInt64(Self.maximumFileBytes) else { return [:] }
        do { try file.seek(toOffset: 0) } catch { return [:] }
        guard let data = try? file.read(upToCount: Int(length) + 1),
              data.count <= Self.maximumFileBytes else { return [:] }
        do { return try parse(data, limitedTo: appIds) } catch { return [:] }
    }

    private func parse(_ data: Data, limitedTo appIds: Set<UInt32>?) throws -> [UInt32: SteamAppInfoMetadata] {
        var reader = AppInfoReader(data: data)
        let rawMagic = try reader.uint32()
        let version = UInt8(rawMagic & 0xFF)
        guard rawMagic >> 8 == 0x075644, (39...42).contains(version) else { throw AppInfoError.malformed }
        _ = try reader.uint32()
        // Keys are compared in lowercase, because their casing changes between client versions.
        var stringTable: [String] = []
        var entriesEnd = data.count
        if version >= 41 {
            let tableOffset = try reader.uint64()
            guard tableOffset >= UInt64(reader.position), tableOffset <= UInt64(data.count - 4) else {
                throw AppInfoError.malformed
            }
            entriesEnd = Int(tableOffset)
            var tableReader = AppInfoReader(data: data, position: entriesEnd)
            let count = Int(try tableReader.uint32())
            guard count <= 1_000_000, count <= tableReader.remaining else { throw AppInfoError.limitExceeded }
            for _ in 0..<count { stringTable.append(try tableReader.string().lowercased()) }
        }
        var result: [UInt32: SteamAppInfoMetadata] = [:]
        while reader.position < entriesEnd {
            guard entriesEnd - reader.position >= 4 else { break }
            let appId = try reader.uint32()
            // Steam's footer is just AppID=0, without a following entry size.
            if appId == 0 { break }
            guard entriesEnd - reader.position >= 4 else { break }
            let size = Int(try reader.uint32())
            guard size <= entriesEnd - reader.position else { break }
            let end = reader.position + size
            let metadataLength = version >= 40 ? 60 : 40
            defer { reader.position = end }
            guard appIds?.contains(appId) != false,
                  size >= metadataLength, size - metadataLength <= Self.maximumPayloadBytes else { continue }
            let payload = Data(data[(reader.position + metadataLength)..<end])
            do {
                var payloadReader = AppInfoReader(data: try decodePayload(payload))
                var nodes = 0
                let common = try parseCommon(&payloadReader, stringTable: version >= 41 ? stringTable : nil, depth: 0, nodes: &nodes)
                if let common, let parsed = metadata(from: common, appId: appId) { result[appId] = parsed }
            } catch {
                // Reject only this corrupt entry; retain other valid cached metadata.
            }
        }
        return result
    }

    private func decodePayload(_ payload: Data) throws -> Data {
        var header = AppInfoReader(data: payload)
        guard payload.count >= 4 else { throw AppInfoError.malformed }
        guard try header.uint32() == 0x615A5356 else { return payload }
        guard payload.count >= 23 else { throw AppInfoError.malformed }
        let checksum = try header.uint32()
        var footer = AppInfoReader(data: payload, position: payload.count - 15)
        guard try footer.uint32() == checksum else { throw AppInfoError.malformed }
        let expectedSize = Int(try footer.uint32())
        guard expectedSize > 0, expectedSize <= Self.maximumPayloadBytes,
              payload.suffix(3) == Data([0x7a, 0x73, 0x76]) else { throw AppInfoError.limitExceeded }
        let compressed = Data(payload[8..<(payload.count - 15)])
        var decoded = Data(count: expectedSize)
        let written = decoded.withUnsafeMutableBytes { output in
            compressed.withUnsafeBytes { input in
                ZSTD_decompress(output.baseAddress, output.count, input.baseAddress, input.count)
            }
        }
        guard ZSTD_isError(written) == 0, written == expectedSize,
              Self.crc32(decoded) == checksum else { throw AppInfoError.malformed }
        return decoded
    }

    private static let crcTable: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 { value = (value >> 1) ^ ((value & 1) == 0 ? 0 : 0xEDB88320) }
        return value
    }

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data { crc = (crc >> 8) ^ crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] }
        return ~crc
    }

    private func metadata(from common: AppInfoNode, appId: UInt32) -> SteamAppInfoMetadata? {
        let name = common.children["name"]?.value
        let type = common.children["type"]?.value
        let categories = extractCategoryIds(from: common)
        let deck = extractDeckCompatibility(from: common)
        let platforms = extractSupportedPlatforms(from: common)
        let family = extractFamilySharingFlag(from: common) ?? false
        let store = extractStoreData(from: common)
        guard name != nil || type != nil || !categories.isEmpty || deck != .unknown || !platforms.isEmpty || family
                || store != GameMetadata() else { return nil }
        return SteamAppInfoMetadata(appId: appId, name: name, type: type, storeCategoryIds: categories,
                                    deckCompatibility: deck, supportedPlatforms: platforms, isFamilyShared: family, store: store)
    }

    private func extractStoreData(from common: AppInfoNode) -> GameMetadata {
        let reviewScore = common.integer("review_score", in: 1...9)
        let reviewPercentage = common.integer("review_percentage", in: 0...100)
        let releaseDate = ["original_release_date", "steam_release_date"].lazy
            .compactMap { common.children[$0]?.value.flatMap(Int64.init) }
            .compactMap(Date.init(steamTimestamp:))
            .first
        return GameMetadata(
            genreIds: extractOrderedIds(from: common, "genres", first: common.integer("primary_genre", in: 1...Int(Int32.max))),
            storeTagIds: extractOrderedIds(from: common, "store_tags"),
            // Apps without reviews carry a zero. Showing "0% positive" for them would be slander.
            reviewPercentage: reviewPercentage == 0 && reviewScore == nil ? nil : reviewPercentage,
            reviewScore: reviewScore,
            metacriticScore: common.integer("metacritic_score", in: 1...100),
            releaseDate: releaseDate,
            languages: extractLanguages(from: common),
            controllerSupport: common.children["controller_support"]?.value
                .flatMap { ControllerSupport(rawValue: $0.lowercased()) } ?? .unknown,
            developer: extractDeveloper(from: common)
        )
    }

    private func extractOrderedIds(from common: AppInfoNode, _ name: String, first: Int? = nil) -> [Int] {
        let ids = [first].compactMap { $0 }
            + (common.children[name]?.childrenInOrder ?? []).compactMap { $0.value.flatMap(Int.init) }.filter { $0 > 0 }
        var seen = Set<Int>()
        return ids.filter { seen.insert($0).inserted }
    }

    /// Older entries list only names. Newer ones also tell apart what each language covers.
    private func extractLanguages(from common: AppInfoNode) -> [String] {
        func languages(_ name: String, where isSupported: (AppInfoNode) -> Bool) -> [String] {
            guard let list = common.children[name] else { return [] }
            return list.keys.filter { list.children[$0].map(isSupported) ?? false }
        }
        let codes = languages("supported_languages") { $0.children["supported"]?.boolValue == true }
            + languages("languages") { $0.boolValue == true }
        var seen = Set<String>()
        return codes.filter { seen.insert($0).inserted }
    }

    private func extractDeveloper(from common: AppInfoNode) -> String? {
        (common.children["associations"]?.childrenInOrder ?? []).lazy
            .filter { $0.children["type"]?.value?.lowercased() == "developer" }
            .compactMap { $0.children["name"]?.value?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    private func extractCategoryIds(from common: AppInfoNode) -> [Int] {
        guard let category = common.children["category"] else {
            return []
        }

        return category.children.compactMap { key, node in
            guard key.hasPrefix("category_"),
                  let id = Int(key.dropFirst("category_".count)),
                  node.boolValue != false
            else {
                return nil
            }

            return id
        }
        .sorted()
    }

    private func extractDeckCompatibility(from common: AppInfoNode) -> SteamDeckCompatibility {
        guard let deck = common.children["steam_deck_compatibility"] else {
            return .unknown
        }

        let rawValue = deck.children["category"]?.value ?? deck.children["overall_category"]?.value
        switch rawValue.flatMap(Int.init) {
        case 1:
            return .unsupported
        case 2:
            return .playable
        case 3:
            return .verified
        default:
            return .unknown
        }
    }

    private func extractSupportedPlatforms(from common: AppInfoNode) -> Set<SteamPlatform> {
        guard let value = common.children["oslist"]?.value else {
            return []
        }

        var platforms = Set<SteamPlatform>()
        for rawItem in value.split(separator: ",") {
            switch rawItem.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "windows", "win":
                platforms.insert(.windows)
            case "macos", "mac", "osx":
                platforms.insert(.macOS)
            case "linux", "steamdeck":
                platforms.insert(.linux)
            default:
                continue
            }
        }

        return platforms
    }

    private func extractFamilySharingFlag(from node: AppInfoNode) -> Bool? {
        for (key, child) in node.children {
            if normalizedFlagName(key) == "issubscribedfromfamilysharing", let boolValue = child.boolValue {
                return boolValue
            }

            if let descendant = extractFamilySharingFlag(from: child) {
                return descendant
            }
        }

        return nil
    }

    private func normalizedFlagName(_ value: String) -> String {
        let filtered = value.lowercased().filter { $0.isLetter || $0.isNumber }
        if filtered.first == "b" {
            return String(filtered.dropFirst())
        }

        return filtered
    }

    /// Reads up to the end of the "common" section, at the root or inside "appinfo". The rest is abandoned unread.
    private func parseCommon(_ reader: inout AppInfoReader, stringTable: [String]?, depth: Int, nodes: inout Int) throws -> AppInfoNode? {
        while let (type, key) = try readKey(&reader, stringTable: stringTable, depth: depth, nodes: &nodes) {
            if type == 0x00, key == "common" {
                return try parseObject(&reader, stringTable: stringTable, depth: depth + 1, nodes: &nodes)
            }
            if type == 0x00, key == "appinfo", depth == 0 {
                if let common = try parseCommon(&reader, stringTable: stringTable, depth: depth + 1, nodes: &nodes) { return common }
                continue
            }
            _ = try parseValue(of: type, &reader, stringTable: stringTable, depth: depth, nodes: &nodes)
        }
        return nil
    }

    private func parseObject(_ reader: inout AppInfoReader, stringTable: [String]?, depth: Int, nodes: inout Int) throws -> AppInfoNode {
        var node = AppInfoNode()
        while let (type, key) = try readKey(&reader, stringTable: stringTable, depth: depth, nodes: &nodes) {
            if let value = try parseValue(of: type, &reader, stringTable: stringTable, depth: depth, nodes: &nodes) {
                node.set(value, for: key)
            }
        }
        return node
    }

    /// Nil at the end of the object.
    private func readKey(_ reader: inout AppInfoReader, stringTable: [String]?, depth: Int, nodes: inout Int) throws -> (type: UInt8, key: String)? {
        guard depth < 64 else { throw AppInfoError.limitExceeded }
        guard reader.remaining > 0 else {
            guard depth == 0 else { throw AppInfoError.malformed }
            return nil
        }
        let type = try reader.byte()
        if type == 0x08 || type == 0x0B { return nil }
        nodes += 1
        guard nodes <= 100_000 else { throw AppInfoError.limitExceeded }
        guard let stringTable else { return (type, try reader.string().lowercased()) }
        let index = Int(try reader.uint32())
        guard stringTable.indices.contains(index) else { throw AppInfoError.malformed }
        return (type, stringTable[index])
    }

    /// Nil for values that no reader needs.
    private func parseValue(of type: UInt8, _ reader: inout AppInfoReader, stringTable: [String]?, depth: Int, nodes: inout Int) throws -> AppInfoNode? {
        switch type {
        case 0x00:
            return try parseObject(&reader, stringTable: stringTable, depth: depth + 1, nodes: &nodes)
        case 0x01:
            return AppInfoNode(value: try reader.string())
        case 0x02, 0x0C:
            return AppInfoNode(value: String(try reader.uint32()))
        case 0x03, 0x04, 0x06:
            try reader.skip(4)
        case 0x05:
            return AppInfoNode(value: try reader.wideString())
        case 0x07, 0x0A:
            try reader.skip(8)
        case 0x0D:
            let length = Int(try reader.uint32())
            try reader.skip(length)
        case 0x14:
            return AppInfoNode(value: try reader.byte() == 0 ? "0" : "1")
        default:
            throw AppInfoError.malformed
        }
        return nil
    }
}

struct SteamAppInfoMetadata {
    var appId: UInt32
    var name: String?
    var type: String?
    var storeCategoryIds: [Int] = []
    var deckCompatibility: SteamDeckCompatibility = .unknown
    var supportedPlatforms: Set<SteamPlatform> = []
    var isFamilyShared: Bool = false
    var store = GameMetadata()
}

private struct AppInfoNode {
    var value: String?
    private(set) var children: [String: AppInfoNode] = [:]
    /// The keys of the children in file order, which a dictionary forgets.
    private(set) var keys: [String] = []

    init(value: String? = nil) {
        self.value = value
    }

    mutating func set(_ child: AppInfoNode, for key: String) {
        if children.updateValue(child, forKey: key) == nil {
            keys.append(key)
        }
    }

    var boolValue: Bool? {
        guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        if let number = Int(text) {
            return number != 0
        }
        switch text {
        case "true", "yes":
            return true
        case "false", "no":
            return false
        default:
            return nil
        }
    }

    /// Steam stores lists as objects keyed by position, and the position carries the relevance.
    var childrenInOrder: [AppInfoNode] {
        children.sorted { (Int($0.key) ?? .max) < (Int($1.key) ?? .max) }.map(\.value)
    }

    func integer(_ name: String, in range: ClosedRange<Int>) -> Int? {
        children[name]?.value.flatMap(Int.init).flatMap { range.contains($0) ? $0 : nil }
    }
}

private enum AppInfoError: Error { case malformed, limitExceeded }

private struct AppInfoReader {
    let data: Data
    var position = 0
    var remaining: Int { data.count - position }

    mutating func skip(_ count: Int) throws {
        guard count >= 0, count <= remaining else { throw AppInfoError.malformed }
        position += count
    }

    mutating func byte() throws -> UInt8 {
        guard remaining >= 1 else { throw AppInfoError.malformed }
        defer { position += 1 }
        return data[position]
    }

    mutating func uint32() throws -> UInt32 {
        guard remaining >= 4 else { throw AppInfoError.malformed }
        var value: UInt32 = 0
        for shift in 0..<4 { value |= UInt32(try byte()) << (shift * 8) }
        return value
    }

    mutating func uint64() throws -> UInt64 {
        let low = UInt64(try uint32())
        return low | (UInt64(try uint32()) << 32)
    }

    mutating func string() throws -> String {
        let start = position
        while remaining > 0 {
            if try byte() == 0 {
                // Cached localized values can contain legacy/non-UTF8 bytes. A bad display
                // string must not discard every other field in an otherwise bounded entry.
                return String(decoding: data[start..<(position - 1)], as: UTF8.self)
            }
            guard position - start <= 1024 * 1024 else { throw AppInfoError.limitExceeded }
        }
        throw AppInfoError.malformed
    }

    mutating func wideString() throws -> String {
        var values: [UInt16] = []
        while remaining >= 2 {
            let low = UInt16(try byte())
            let value = low | (UInt16(try byte()) << 8)
            if value == 0 { return String(decoding: values, as: UTF16.self) }
            guard values.count < 512 * 1024 else { throw AppInfoError.limitExceeded }
            values.append(value)
        }
        throw AppInfoError.malformed
    }
}
