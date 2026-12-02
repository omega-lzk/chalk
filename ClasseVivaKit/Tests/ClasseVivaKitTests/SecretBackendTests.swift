#if !canImport(Security)
import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Archivio dei segreti senza Portachiavi", .serialized)
struct SecretBackendTests {
    @Test func credentialsRoundTripThroughTheBackendAndDeleteRemovesThem() throws {
        KeychainStore.backend = InMemorySecretBackend()
        defer { KeychainStore.backend = nil }
        try KeychainStore.save(Credentials(uid: "S123", password: "segreto"))
        #expect(KeychainStore.load() == Credentials(uid: "S123", password: "segreto"))
        KeychainStore.delete()
        #expect(KeychainStore.load() == nil)
    }

    @Test func savingWithoutABackendThrowsAndLoadingGivesNothing() {
        KeychainStore.backend = nil
        #expect(throws: (any Error).self) { try KeychainStore.save(Credentials(uid: "S1", password: "x")) }
        #expect(KeychainStore.load() == nil)
    }

    @Test func differentServicesDoNotMix() throws {
        KeychainStore.backend = InMemorySecretBackend()
        defer { KeychainStore.backend = nil }
        try KeychainStore.save(["a"], service: "uno")
        try KeychainStore.save(["b"], service: "due")
        #expect(KeychainStore.load([String].self, service: "uno") == ["a"])
        #expect(KeychainStore.load([String].self, service: "due") == ["b"])
    }
}
#endif
