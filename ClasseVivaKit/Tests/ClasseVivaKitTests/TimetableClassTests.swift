import Foundation
import Testing
@testable import ClasseVivaKit

/// Pagina d'orario inventata, nello stesso formato dei PDF di EDT: intestazione con giorni e ore,
/// etichette delle classi a sinistra, una cella per ora con sigla e docente.
enum SyntheticTimetable {
    static let days = ["lunedì", "martedì", "mercoledì"]
    static let hoursPerDay = 3
    private static let left: CGFloat = 100
    private static let width: CGFloat = 60
    private static let headerY: CGFloat = 500

    /// Una riga per classe: `(etichetta, sigla)`; la sigla riempie tutte le ore della riga.
    static func page(_ rows: [(label: String, code: String)], title: String = "Orario dal 1 dicembre") -> [TextRun] {
        var runs: [TextRun] = [TextRun(text: title, rect: CGRect(x: left, y: 600, width: 200, height: 12))]
        for (d, day) in days.enumerated() {
            runs.append(TextRun(text: day, rect: CGRect(x: left + CGFloat(d * hoursPerDay) * width + 60, y: 530,
                                                         width: 50, height: 10)))
        }
        let columns = days.count * hoursPerDay
        for c in 0..<columns {
            runs.append(TextRun(text: "\(8 + c % hoursPerDay)h00",
                                rect: CGRect(x: left + CGFloat(c) * width, y: headerY, width: 30, height: 10)))
        }
        // Fine dell'ultima ora.
        runs.append(TextRun(text: "\(8 + hoursPerDay)h00",
                            rect: CGRect(x: left + CGFloat(columns) * width, y: headerY, width: 30, height: 10)))
        for (r, row) in rows.enumerated() {
            let y = headerY - 60 - CGFloat(r) * 60
            runs.append(TextRun(text: row.label, rect: CGRect(x: 20, y: y, width: 30, height: 10)))
            for c in 0..<columns {
                let center = left + CGFloat(c) * width + width / 2 - 1
                runs.append(TextRun(text: row.code, rect: CGRect(x: center - 10, y: y + 6, width: 20, height: 8)))
                runs.append(TextRun(text: "DOCA ALFA", rect: CGRect(x: center - 10, y: y - 6, width: 20, height: 8)))
            }
        }
        return runs
    }

    static func document(_ rows: [(label: String, code: String)]) -> TimetableDocument {
        TimetableDocument(pages: [page(rows)])
    }
}

@Suite("Classe nell'orario")
struct TimetableClassTests {
    // MARK: Codice della classe

    @Test func parseClassDesc() {
        #expect(ClassCode.parse("1^A") == "1A")
        #expect(ClassCode.parse("1 A") == "1A")
        #expect(ClassCode.parse("3B INFORMATICA") == "3B")
        #expect(ClassCode.parse("1° A") == "1A")
        #expect(ClassCode.parse("1AG GRAFICA") == "1AG")
        #expect(ClassCode.parse("INFORMATICA") == nil)
        #expect(TimetableParser.classCode(from: "3B INFORMATICA") == "3B")
    }

    @Test func normalizeLabels() {
        #expect(ClassCode.normalize("3B_INF") == "3BINF")
        #expect(ClassCode.normalize("1^a") == "1A")
    }

    // MARK: Abbinamento

    @Test func exactLabelWinsOverLongerOne() {
        #expect(ClassCode.match(code: "1A", labels: ["1A", "1AG"]) == .found("1A"))
        #expect(ClassCode.match(code: "1A", labels: ["1AG", "1A"]) == .found("1A"))
    }

    @Test func otherClassIsNeverTakenSilently() {
        #expect(ClassCode.match(code: "1A", labels: ["1AG"]) == .notFound)
        #expect(ClassCode.match(classDesc: "1^A", labels: ["1AG", "1B"]) == .notFound)
        #expect(ClassCode.match(code: "1A", labels: ["11A", "1A2"]) == .notFound)
    }

    @Test func splitClassIsAmbiguous() {
        #expect(ClassCode.match(code: "5A", labels: ["5AI", "5AT", "5B"]) == .ambiguous(["5AI", "5AT"]))
    }

    @Test func specializationLetterFromRegister() {
        #expect(ClassCode.match(classDesc: "3B INFORMATICA", labels: ["4B", "3BI", "4D"]) == .found("3BI"))
        #expect(ClassCode.match(classDesc: "5A INFORMATICA", labels: ["5AI", "5AT"]) == .found("5AI"))
        #expect(ClassCode.match(classDesc: "3B_INF", labels: ["3B INF"]) == .found("3B INF"))
    }

    // MARK: Documento

    @Test func documentListsAllLabels() {
        let document = SyntheticTimetable.document([("1A", "MAT"), ("1AG", "ITA"), ("1^B", "STO")])
        #expect(document.hasGrid)
        #expect(document.labels == ["1A", "1AG", "1^B"])
    }

    @Test func documentPicksTheRightRow() throws {
        let document = SyntheticTimetable.document([("1AG", "ITA"), ("1A", "MAT")])
        guard case .found(let timetable) = document.lookup(classDesc: "1^A", choice: nil) else {
            Issue.record("classe non trovata"); return
        }
        #expect(timetable.className == "1A")
        #expect(timetable.title == "Orario dal 1 dicembre")
        #expect(timetable.weekdays == [2, 3, 4])
        #expect(timetable.slots.count == 9)
        #expect(timetable.slots.allSatisfy { $0.code == "MAT" && $0.teachers == ["DOCA ALFA"] })
        let first = try #require(timetable.slots(on: 2).first)
        #expect(first.hour == 1)
        #expect(first.start == 480)
        #expect(first.end == 540)
    }

    @Test func documentReportsMissingAndAmbiguousClasses() {
        let onlyOther = SyntheticTimetable.document([("1AG", "ITA")])
        #expect(onlyOther.lookup(classDesc: "1A", choice: nil) == .notFound(code: "1A"))

        let split = SyntheticTimetable.document([("5AI", "INF"), ("5AT", "TEL")])
        #expect(split.lookup(classDesc: "5A", choice: nil) == .ambiguous(["5AI", "5AT"]))
        guard case .found(let chosen) = split.lookup(classDesc: "5A", choice: "5AT") else {
            Issue.record("scelta ignorata"); return
        }
        #expect(chosen.className == "5AT")
        #expect(chosen.slots.allSatisfy { $0.code == "TEL" })
    }

    @Test func choiceMissingFromNewPDFFallsBackToAutomatic() {
        let document = SyntheticTimetable.document([("3B", "INF")])
        guard case .found(let timetable) = document.lookup(classDesc: "3B INFORMATICA", choice: "3BX") else {
            Issue.record("classe non trovata"); return
        }
        #expect(timetable.className == "3B")
    }

    // MARK: Ricerca fra più PDF

    @Test func searchGoesOnUntilTheClassIsFound() {
        var search = TimetableSearch(classDesc: "2B", choice: nil)
        let notPDF = search.consider(nil)
        #expect(!notPDF)
        let other = search.consider(SyntheticTimetable.document([("1A", "MAT")]))
        #expect(!other)
        #expect(search.status == .classNotFound(code: "2B", labels: ["1A"]))
        let right = search.consider(SyntheticTimetable.document([("2A", "ITA"), ("2B", "STO")]))
        #expect(right)
        #expect(search.status == .ok)
        #expect(search.timetable?.className == "2B")
        #expect(search.labels == ["2A", "2B"])
    }

    @Test func searchStatuses() {
        #expect(TimetableSearch(classDesc: "2B", choice: nil).status == .noNotice)

        var unreadable = TimetableSearch(classDesc: "2B", choice: nil)
        _ = unreadable.consider(nil)
        _ = unreadable.consider(TimetableDocument(pages: [[]]))
        #expect(unreadable.status == .unreadable)

        var split = TimetableSearch(classDesc: "5A", choice: nil)
        let done = split.consider(SyntheticTimetable.document([("5AI", "INF"), ("5AT", "TEL")]))
        #expect(done)
        #expect(split.status == .ambiguous(labels: ["5AI", "5AT"]))
        #expect(split.status.needsChoice)
        #expect(split.timetable == nil)
    }

    // MARK: Circolari e allegati

    private func notice(_ id: Int, _ title: String, day: String, files: [String]) throws -> Notice {
        let attachments = files.enumerated().map { ["fileName": $0.element, "attachNum": $0.offset + 1] as [String: Any] }
        let json: [String: Any] = ["pubId": id, "pubDT": "\(day)T10:00:00+01:00", "evtCode": "CF",
                                   "cntTitle": title, "attachments": attachments]
        return try JSONDecoder().decode(Notice.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func candidatesSkipReceptionHoursAndTryEveryPDF() throws {
        let notices = [
            try notice(1, "Orario dal 15 settembre", day: "2026-09-12", files: ["Orario_Classi.pdf"]),
            try notice(2, "Orari di ricevimento dei docenti", day: "2026-11-20", files: ["Ricevimento_Classi.pdf"]),
            try notice(3, "Orari segreteria", day: "2026-11-21", files: ["orari.pdf"]),
            try notice(4, "Orario dal 30 novembre", day: "2026-11-27",
                       files: ["Circolare.pdf", "Orario_Docenti.pdf", "Orario_Classi_biennio.pdf",
                               "Orario_Classi_triennio.pdf", "Aule.xlsx"]),
            try notice(5, "Uscita didattica", day: "2026-11-28", files: ["Classi.pdf"])
        ]
        let candidates = TimetableSource.candidates(in: notices).map { "\($0.notice.pubId)/\($0.attachment.fileName ?? "")" }
        #expect(candidates == [
            "4/Orario_Classi_biennio.pdf", "4/Orario_Classi_triennio.pdf", "4/Circolare.pdf", "4/Orario_Docenti.pdf",
            "1/Orario_Classi.pdf"
        ])
    }

    // MARK: Scelta a mano e orario salvato

    @Test func choiceIsClearedWhenTheClassChanges() {
        let choice = TimetableClassChoice(label: "5AT", classDesc: "5A INFORMATICA")
        #expect(TimetableClassChoice.validated(choice, for: "5A INFORMATICA") == choice)
        #expect(TimetableClassChoice.validated(choice, for: "5A  informatica") == choice)
        #expect(TimetableClassChoice.validated(choice, for: nil) == choice)
        #expect(TimetableClassChoice.validated(choice, for: "1A INFORMATICA") == nil)
    }

    @Test func savedTimetableIsDiscardedForAnotherClass() {
        let old = Timetable(className: "3B", title: "", slots: [])
        #expect(old.belongs(to: "3B INFORMATICA", choice: nil))
        #expect(!old.belongs(to: "5C INFORMATICA", choice: nil))

        let lab = Timetable(className: "3BI", title: "", slots: [])
        #expect(lab.belongs(to: "3B INFORMATICA", choice: nil))
        #expect(!Timetable(className: "1AG", title: "", slots: []).belongs(to: "1A", choice: nil))

        let chosen = Timetable(className: "5AT", title: "", slots: [])
        let choice = TimetableClassChoice(label: "5AT", classDesc: "5A")
        #expect(chosen.belongs(to: "5A", choice: choice))
        #expect(!chosen.belongs(to: "1A", choice: choice))
    }

    @Test func statusSurvivesTheSnapshotCache() throws {
        var snapshot = Snapshot()
        snapshot.timetableStatus = .classNotFound(code: "1A", labels: ["1AG", "1B"])
        snapshot.timetableLabels = ["1AG", "1B"]
        let decoded = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(decoded.timetableStatus == snapshot.timetableStatus)
        #expect(decoded.timetableLabels == ["1AG", "1B"])
    }
}
