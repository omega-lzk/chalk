import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Orario dal PDF, su ogni piattaforma")
struct TimetablePDFTests {
    private func fixtureURL() throws -> URL {
        try #require(Bundle.module.url(forResource: "orario-prova", withExtension: "pdf", subdirectory: "Fixtures"))
    }

    @Test func syntheticPDFGivesTheSameLabelsAndSlots() throws {
        let document = try TimetableParser.readPortable(url: fixtureURL())
        #expect(document.labels == ["1A", "1AG"])
        let first = try #require(document.timetable(forLabel: "1A"))
        #expect(first.slots.count == 9)
        #expect(Set(first.slots.map(\.code)) == ["MAT"])
        #expect(Set(try #require(document.timetable(forLabel: "1AG")).slots.map(\.code)) == ["ITA"])
        #expect(document.pages.first?.title == "Orario dal 1 dicembre")
    }

    @Test func pdfReadingMatchesTheSyntheticRuns() throws {
        let expected = SyntheticTimetable.document([("1A", "MAT"), ("1AG", "ITA")])
        let read = try TimetableParser.readPortable(url: fixtureURL())
        func shape(_ timetable: Timetable?) -> [[Int]]? {
            timetable?.slots.map { [$0.weekday, $0.hour, $0.span, $0.start, $0.end] }.sorted { $0.lexicographicallyPrecedes($1) }
        }
        for label in ["1A", "1AG"] {
            #expect(shape(read.timetable(forLabel: label)) == shape(expected.timetable(forLabel: label)))
            #expect(shape(read.timetable(forLabel: label))?.count == 9)
        }
    }

    #if canImport(PDFKit)
    /// Controllo a mano su un orario vero (non è nel repository): `CLASSEVIVA_REAL_PDF=/percorso.pdf swift test --filter realPDF`.
    /// Il lettore portabile non è identico a PDFKit pezzo per pezzo: stesse classi, quasi tutte le lezioni uguali (giorno, ora,
    /// durata, sigla, docenti, aula). Sul PDF del 30 novembre 2026: 43/43 etichette, 42/43 classi con le stesse lezioni, 99% delle ore identiche.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CLASSEVIVA_REAL_PDF"] != nil))
    func realPDFAgreesWithPDFKit() throws {
        let url = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["CLASSEVIVA_REAL_PDF"]))
        let portable = try TimetableParser.readPortable(url: url)
        let reference = try TimetableParser.read(url: url)
        #expect(portable.labels == reference.labels)
        func lessons(_ document: TimetableDocument, _ label: String) -> [String] {
            (document.timetable(forLabel: label)?.slots ?? []).map { "\($0.weekday)/\($0.hour)/\($0.span)/\($0.code)/\($0.teachers)/\($0.room ?? "")" }.sorted()
        }
        var total = 0, same = 0
        for label in reference.labels {
            let expected = lessons(reference, label)
            let actual = Set(lessons(portable, label))
            total += expected.count
            same += expected.filter(actual.contains).count
        }
        #expect(total > 0)
        #expect(Double(same) / Double(max(total, 1)) >= 0.97, "lezioni uguali: \(same) su \(total)")
    }
    #endif

    @Test func encryptedPDFReadsLikeThePlainOne() throws {
        let encrypted = try #require(Bundle.module.url(forResource: "orario-prova-cifrato", withExtension: "pdf", subdirectory: "Fixtures"))
        let read = try TimetableParser.readPortable(url: encrypted)
        #expect(read.labels == ["1A", "1AG"])
        let slots = try #require(read.timetable(forLabel: "1A")).slots
        #expect(slots.count == 9)
        #expect(Set(slots.map(\.code)) == ["MAT"])
        #expect(read.pages.first?.title == "Orario dal 1 dicembre")
    }

    @Test func md5MatchesKnownVectors() {
        func hex(_ text: String) -> String { PDFCrypto.md5(Array(text.utf8)).map { String(format: "%02x", $0) }.joined() }
        #expect(hex("") == "d41d8cd98f00b204e9800998ecf8427e")
        #expect(hex("abc") == "900150983cd24fb0d6963f7d28e17f72")
        #expect(hex(String(repeating: "a", count: 1000)) == "cabe45dcc9ae5b66ba86600cca6b8ba8")
    }

    @Test func rc4MatchesAKnownVector() {
        let out = PDFCrypto.rc4(key: Array("Key".utf8), data: Array("Plaintext".utf8))
        #expect(out.map { String(format: "%02X", $0) }.joined() == "BBF316E8D940AF0AD3")
    }

    @Test func unsupportedEncryptionIsReported() throws {
        // Gestore con AES (V4): non lo leggiamo, e lo diciamo invece di restituire un orario vuoto.
        let pdf = "%PDF-1.6\n1 0 obj\n<< /Filter /Standard /V 4 /R 4 /Length 128 /O <00> /U <00> /P -4 >>\nendobj\n2 0 obj\n<< /Type /Catalog >>\nendobj\ntrailer\n<< /Root 2 0 R /Encrypt 1 0 R /ID [<00> <00>] >>\n"
        #expect(throws: (any Error).self) { try PortablePDF.pages(of: Data(pdf.utf8)) }
    }

    @Test func accentedLettersSurviveTheFontEncoding() throws {
        let runs = try PortablePDF.pages(of: Data(contentsOf: fixtureURL())).flatMap { $0 }.map(\.text)
        #expect(runs.contains("lunedì") && runs.contains("mercoledì"))
    }

    @Test func fragmentedTextIsRejoined() {
        func piece(_ text: String, x: CGFloat) -> TextRun { TextRun(text: text, rect: CGRect(x: x, y: 100, width: 5, height: 8)) }
        let runs = TextRun.normalize([piece("B", x: 20), piece("_", x: 25), piece("20", x: 30), piece("DOCA", x: 80)])
        #expect(runs.map(\.text) == ["B_20", "DOCA"])
    }

    @Test func wordsOnTheSameLineAreJoinedWithASpace() {
        func piece(_ text: String, x: CGFloat, width: CGFloat) -> TextRun { TextRun(text: text, rect: CGRect(x: x, y: 100, width: width, height: 8)) }
        // "3A" e "Inf." a poca distanza → una sola etichetta, come fa PDFKit; "INF" lontano resta un altro pezzo.
        let runs = TextRun.normalize([piece("3A", x: 29, width: 11), piece("Inf.", x: 43, width: 12), piece("INF", x: 90, width: 14)], joinWords: true)
        #expect(runs.map(\.text) == ["3A Inf.", "INF"])
    }

    @Test func inflateReadsAZlibStream() throws {
        let hello: [UInt8] = [0x78, 0x9c, 0xcb, 0x48, 0xcd, 0xc9, 0xc9, 0x07, 0x00, 0x06, 0x2c, 0x02, 0x15]
        #expect(String(decoding: try Inflate.zlib(hello), as: UTF8.self) == "hello")
    }

    @Test func garbageIsReportedNotCrashed() {
        #expect(throws: (any Error).self) { try PortablePDF.pages(of: Data("non è un pdf".utf8)) }
        #expect(throws: (any Error).self) { try Inflate.zlib([0x78, 0x9c, 0xff, 0xff]) }
    }
}
