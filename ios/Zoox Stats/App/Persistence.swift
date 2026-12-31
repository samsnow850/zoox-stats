import Foundation
import Security

/// Zoox tokens live in the Keychain, on this device only (never restored onto another phone).
/// One entry per account; "default" is where the single-account version kept them.
nonisolated enum TokenVault {
    private static let service = "zoox.tokens"

    private static func query(_ id: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: id]
    }

    static func load(id: String) -> ZooxTokens? {
        var q = query(id)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        guard let t = try? JSONDecoder().decode(ZooxTokens.self, from: data), !t.accessToken.isEmpty, !t.refreshToken.isEmpty else { return nil }
        return t
    }

    static func save(_ tokens: ZooxTokens, id: String) throws {
        let data = try JSONEncoder().encode(tokens)
        SecItemDelete(query(id) as CFDictionary)
        var q = query(id)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    static func clear(id: String) { SecItemDelete(query(id) as CFDictionary) }
}

/// Rides can be a few hundred KB, too big for the Keychain, so they live in a file in the
/// app's private documents folder (protected while the phone is locked).
nonisolated enum RideFile {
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

/// All accounts and their rides, in one file in the app's private documents folder.
nonisolated enum LibraryFile {
    private static var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("zoox-library.json")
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

    static func load() -> Library? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(Library.self, from: data)
    }

    private static let writer = LibraryWriter()

    static func save(_ library: Library, order: Int) throws {
        try writer.write(library, order: order)
    }

    @concurrent
    static func saveInBackground(_ library: Library, order: Int) async {
        do { try save(library, order: order) } catch { print("[Library] save failed: \(error)") }
    }

    /// Serialize foreground deletes with background saves so a pending sync cannot restore removed rides.
    private final class LibraryWriter: @unchecked Sendable {
        private let lock = NSLock()
        private var lastOrder = -1

        func write(_ library: Library, order: Int) throws {
            try lock.withLock {
                guard order > lastOrder else { return }
                try encoder.encode(library).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                lastOrder = order
            }
        }
    }
}
