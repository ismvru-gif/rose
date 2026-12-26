import Foundation
import Security

/// Sauvegarde JSON toute simple dans Application Support.
enum JSONStore {
    private static var dir: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Rose", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent(name + ".json")) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(T.self, from: data)
    }

    static func remove(_ name: String) {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(name + ".json"))
    }

    static func save<T: Encodable>(_ value: T, to name: String) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        guard let data = try? enc.encode(value) else { return }
        try? data.write(to: dir.appendingPathComponent(name + ".json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// Stockage sécurisé (jeton Pronote).
struct Keychain: SecretStore {
    private static let service = "com.rose.pronote"

    private func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Self.service,
         kSecAttrAccount as String: key]
    }

    /// Remplace la valeur sans jamais l'effacer d'abord : une écriture ratée laisse l'ancienne en place.
    @discardableResult
    func write(_ value: String?, for key: String) -> Bool {
        let query = query(key)
        guard let value else {
            let status = SecItemDelete(query as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let content: [String: Any] = [kSecValueData as String: Data(value.utf8),
                                      // Lisible en arrière-plan après le premier déverrouillage
                                      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, content as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(query.merging(content) { $1 } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    func read(_ key: String) -> SecretRead {
        var out: AnyObject?
        let status = SecItemCopyMatching(query(key).merging([kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]) { $1 } as CFDictionary, &out)
        switch status {
        case errSecSuccess: return (out as? Data).flatMap { String(data: $0, encoding: .utf8) }.map(SecretRead.value) ?? .missing
        case errSecItemNotFound: return .missing
        default: return .locked // iPhone redémarré et pas encore déverrouillé, ou Trousseau occupé
        }
    }
}
