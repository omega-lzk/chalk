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
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CLASSEVIVA_REAL_PDF"] != nil))
    func realPDFAgreesWithPDFKit() throws {
        let url = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["CLASSEVIVA_REAL_PDF"]))
        let portable = try TimetableParser.readPortable(url: url)
        let reference = try TimetableParser.read(url: url)
        #expect(portable.labels == reference.labels)
        for label in reference.labels {
            #expect(portable.timetable(forLabel: label)?.slots == reference.timetable(forLabel: label)?.slots, "classe \(label)")
        }
    }
    #endif

    @Test func accentedLettersSurviveTheFontEncoding() throws {
        let runs = try PortablePDF.pages(of: Data(contentsOf: fixtureURL())).flatMap { $0 }.map(\.text)
        #expect(runs.contains("lunedì") && runs.contains("mercoledì"))
    }

    @Test func fragmentedTextIsRejoined() {
        func piece(_ text: String, x: CGFloat) -> TextRun { TextRun(text: text, rect: CGRect(x: x, y: 100, width: 5, height: 8)) }
        let runs = TextRun.normalize([piece("B", x: 20), piece("_", x: 25), piece("20", x: 30), piece("DOCA", x: 80)])
        #expect(runs.map(\.text) == ["B_20", "DOCA"])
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
