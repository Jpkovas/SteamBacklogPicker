import Foundation

/// Identifies whose library is on screen: a SteamID64, or the profile of this computer when there is none.
enum SteamAccount {
    static let local = "local"
    private static let firstIndividual: UInt64 = 76_561_197_960_265_728

    /// Nil for text that is not an account, so that it never becomes part of a file name or of a saved key.
    static func normalized(_ id: String) -> String? {
        if id == local {
            return local
        }
        guard id.allSatisfy({ $0.isASCII && $0.isNumber }), let number = UInt64(id), isIndividual(number) else { return nil }
        return String(number)
    }

    /// The account that a Steam token was made for. Steam checks the signature, this only reads the name on it.
    static func holder(ofToken token: String) -> String? {
        struct Claims: Decodable {
            let sub: String
        }
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload), let claims = try? JSONDecoder().decode(Claims.self, from: data),
              claims.sub != local
        else { return nil }
        return normalized(claims.sub)
    }

    static func isIndividual(_ steamId: UInt64) -> Bool {
        steamId > firstIndividual && steamId - firstIndividual <= UInt64(UInt32.max)
    }
}
