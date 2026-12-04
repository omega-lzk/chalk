#if !canImport(Security)
import ClasseVivaKit
import Foundation
import SkipKeychain

/// L'archivio sicuro di Android (`EncryptedSharedPreferences` tramite SkipKeychain) per `KeychainStore`.
struct AndroidSecretBackend: SecretBackend {
    func set(_ value: String, forKey key: String) throws { try Keychain.shared.set(value, forKey: key) }
    func string(forKey key: String) -> String? { (try? Keychain.shared.string(forKey: key)) ?? nil }
    func remove(forKey key: String) throws { try Keychain.shared.removeValue(forKey: key) }
}

enum AndroidSecrets {
    static func install() { KeychainStore.backend = AndroidSecretBackend() }
}
#endif
