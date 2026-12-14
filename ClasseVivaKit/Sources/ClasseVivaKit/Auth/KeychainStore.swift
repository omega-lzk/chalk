import Foundation
import Security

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

    #if os(iOS)
    /// Su iPhone e iPad i segreti restano su questo dispositivo: non passano a un telefono nuovo con il backup.
    /// Le voci salvate prima (solo "dopo il primo sblocco") si aggiornano qui, a ogni avvio (costa poco).
    private static var accessibility: CFString { kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly }

    /// Tutte le voci dell'app: credenziali, account genitore, sessione CIE, token Google.
    private static let allServices = [classeVivaService, "ClasseViva.parent", "ClasseViva.cie", GoogleOAuth.keychainService]

    public static func restrictToThisDevice() {
        for service in allServices {
            let attributes = [kSecAttrAccessible as String: accessibility]
            SecItemUpdate(query(service: service) as CFDictionary, attributes as CFDictionary)
        }
    }
    #else
    private static var accessibility: CFString { kSecAttrAccessibleAfterFirstUnlock }
    #endif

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
        q[kSecAttrAccessible as String] = accessibility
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
}
