import Foundation
import Testing
@testable import ClasseVivaKit
#if canImport(CryptoKit)
import CryptoKit
#endif

@Suite("SHA-256")
struct SHA256Tests {
    func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined() }

    @Test func pureImplementationMatchesKnownVectors() {
        #expect(hex(PureSHA256.hash(Data())) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(hex(PureSHA256.hash(Data("abc".utf8))) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        let long = "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
        #expect(hex(PureSHA256.hash(Data(long.utf8))) == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
    }

    @Test func digestUsesTheSameResultOnEveryPlatform() {
        #expect(hex(Digest.sha256(Data("abc".utf8))) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    #if canImport(CryptoKit)
    /// I confini del riempimento (55, 56, 63, 64, 65 byte) sono dove un SHA-256 scritto a mano sbaglia.
    @Test func pureImplementationMatchesCryptoKitAroundThePaddingBoundaries() {
        for length in [0, 1, 54, 55, 56, 57, 63, 64, 65, 119, 120, 128, 1000] {
            let data = Data((0..<length).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
            #expect(PureSHA256.hash(data) == Array(SHA256.hash(data: data)), "\(length) byte")
        }
    }
    #endif
}
