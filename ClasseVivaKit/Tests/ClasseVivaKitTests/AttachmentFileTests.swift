import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Nome dei file scaricati")
struct AttachmentFileTests {
    let pdf = Data("%PDF-1.7\n".utf8)

    @Test func keepsAKnownExtension() {
        #expect(AttachmentFile.name("Circolare 45.pdf", fallback: "x", data: pdf) == "Circolare 45.pdf")
        #expect(AttachmentFile.name("foto.JPG", fallback: "x", data: Data([0xFF, 0xD8, 0xFF])) == "foto.JPG")
    }

    @Test func addsTheExtensionWhenTheNameHasNone() {
        #expect(AttachmentFile.name("Circolare n. 45", fallback: "x", data: pdf) == "Circolare n. 45.pdf")
        #expect(AttachmentFile.name("immagine", fallback: "x", data: Data([0x89, 0x50, 0x4E, 0x47])) == "immagine.png")
    }

    @Test func replacesAWrongOrUnknownSuffixOfTheContent() {
        // "n. 45" ha un "punto" ma non un'estensione vera.
        #expect(AttachmentFile.name("Avviso n. 45", fallback: "x", data: pdf) == "Avviso n. 45.pdf")
    }

    @Test func usesTheFallbackForMissingOrUnsafeNames() {
        #expect(AttachmentFile.name(nil, fallback: "allegato-12", data: pdf) == "allegato-12.pdf")
        #expect(AttachmentFile.name("a/b:c.pdf", fallback: "x", data: pdf) == "a-b-c.pdf")
        #expect(AttachmentFile.name("   ", fallback: "allegato-12", data: pdf) == "allegato-12.pdf")
    }

    @Test func unknownContentFallsBackToPDF() {
        #expect(AttachmentFile.name("dati", fallback: "x", data: Data([1, 2, 3])) == "dati.pdf")
    }

    @Test func emptyDataIsRejected() {
        #expect(throws: AttachmentFile.EmptyError.self) { try AttachmentFile.validate(Data()) }
        #expect(throws: Never.self) { try AttachmentFile.validate(pdf) }
    }
}
