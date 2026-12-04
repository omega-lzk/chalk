import Foundation
#if canImport(Security)
import Security
#endif

public struct Credentials: Codable, Sendable, Equatable {
    public let uid: String
    public let password: String

    public init(uid: String, password: String) {
        self.uid = uid.trimmingCharacters(in: .whitespaces)
        self.password = password
    }
}

/// Segreti nel Portachiavi: niente password o token su disco in chiaro.
public enum KeychainStore {
    private static let classeVivaService = "ClasseViva.credentials"

    public static func save(_ credentials: Credentials) throws {
        try save(credentials, service: classeVivaService)
    }

    public static func load() -> Credentials? {
        load(Credentials.self, service: classeVivaService)
    }

    public static func delete() {
        delete(service: classeVivaService)
    }

#if canImport(Security)
    // MARK: Generico

    private static func query(service: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "default"
        ]
    }

    public static func save<T: Encodable>(_ value: T, service: String) throws {
        let data = try JSONEncoder().encode(value)
        SecItemDelete(query(service: service) as CFDictionary)
        var q = query(service: service)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }

    public static func load<T: Decodable>(_ type: T.Type, service: String) -> T? {
        var q = query(service: service)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    public static func delete(service: String) {
        SecItemDelete(query(service: service) as CFDictionary)
    }
#else
    // MARK: Generico (senza Portachiavi)

    /// Dove non c'è il Portachiavi (Android) i segreti stanno in un archivio fornito dall'app (`SecretBackend`):
    /// l'app Android ci mette sotto `SkipKeychain` (`EncryptedSharedPreferences`). Senza archivio non si salva niente.
    nonisolated(unsafe) private static var storedBackend: (any SecretBackend)?
    private static let backendLock = NSLock()

    public static var backend: (any SecretBackend)? {
        get { backendLock.lock(); defer { backendLock.unlock() }; return storedBackend }
        set { backendLock.lock(); defer { backendLock.unlock() }; storedBackend = newValue }
    }

    public static func save<T: Encodable>(_ value: T, service: String) throws {
        guard let backend else {
            throw NSError(domain: "Chalk.Keychain", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Archivio sicuro non disponibile su questa piattaforma"])
        }
        try backend.set(String(decoding: try JSONEncoder().encode(value), as: UTF8.self), forKey: service)
    }

    public static func load<T: Decodable>(_ type: T.Type, service: String) -> T? {
        guard let text = backend?.string(forKey: service) else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(text.utf8))
    }

    public static func delete(service: String) {
        try? backend?.remove(forKey: service)
    }
#endif
}

/// Archivio chiave/valore sicuro, fornito dall'app dove manca il Portachiavi.
public protocol SecretBackend: Sendable {
    func set(_ value: String, forKey key: String) throws
    func string(forKey key: String) -> String?
    func remove(forKey key: String) throws
}

/// Archivio in memoria, per i test.
public final class InMemorySecretBackend: SecretBackend, @unchecked Sendable {
    private var values: [String: String] = [:]
    private let lock = NSLock()

    public init() {}

    public func set(_ value: String, forKey key: String) throws { lock.lock(); values[key] = value; lock.unlock() }
    public func string(forKey key: String) -> String? { lock.lock(); defer { lock.unlock() }; return values[key] }
    public func remove(forKey key: String) throws { lock.lock(); values[key] = nil; lock.unlock() }
}
