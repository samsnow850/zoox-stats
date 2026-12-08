import Foundation
import Security

/// Zoox tokens live in the Keychain, on this device only (never restored onto another phone).
enum TokenVault {
    private static let service = "zoox.tokens"
    private static let account = "default"

    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    static func load() -> ZooxTokens? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        guard let t = try? JSONDecoder().decode(ZooxTokens.self, from: data), !t.accessToken.isEmpty, !t.refreshToken.isEmpty else { return nil }
        return t
    }

    static func save(_ tokens: ZooxTokens) throws {
        let data = try JSONEncoder().encode(tokens)
        SecItemDelete(query as CFDictionary)
        var q = query
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    static func clear() { SecItemDelete(query as CFDictionary) }
}

/// Rides can be a few hundred KB, too big for the Keychain, so they live in a file in the
/// app's private documents folder (protected while the phone is locked).
enum RideFile {
    private static var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("zoox-rides.json")
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static func load() -> RideStoreData? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(RideStoreData.self, from: data)
    }

    static func save(_ store: RideStoreData) throws {
        try encoder.encode(store).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func clear() { try? FileManager.default.removeItem(at: url) }
}
