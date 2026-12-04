import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Segnalazione su GitHub")
struct IssueDraftTests {
    private func report(kind: String = "iPhone", lines: [String] = ["2026-12-03 10:15:03 avvio"]) -> DiagnosticReport {
        DiagnosticReport(
            app: .init(version: "1.0", build: "42", commit: "abc1234"),
            device: .init(model: "iPhone16,1", system: "iOS 26.1", kind: kind, language: "it-IT", theme: "scuro"),
            status: .init(loggedIn: true, libretto: "studente", calendarAuthorized: false, lastUpdate: nil),
            logLines: lines)
    }

    private func items(_ url: URL) -> [String: String] {
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(query.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
    }

    @Test func shortReportGoesWholeIntoTheForm() {
        let draft = report().issueDraft(note: "Non si apre l'Agenda")
        let fields = items(draft.url)
        #expect(draft.url.absoluteString.hasPrefix("https://github.com/omega-lzk/chalk/issues/new?"))
        #expect(fields["template"] == "bug_report.yml")
        #expect(fields["cosa"] == "Non si apre l'Agenda")
        #expect(fields["dispositivo"] == "iPhone")
        #expect(fields["diagnostica"]?.contains("Chalk 1.0 (42)") == true)
        #expect(fields["diagnostica"]?.contains("avvio") == true)
        #expect(draft.includesFullReport)
    }

    @Test func longLogKeepsOnlyTheHeaderInTheLink() {
        let lines = (0..<100).map { "2026-12-03 10:15:03 riga numero \($0) " + String(repeating: "x", count: 150) }
        let draft = report(kind: "Android", lines: lines).issueDraft(note: "Crash")
        let fields = items(draft.url)
        #expect(!draft.includesFullReport)
        #expect(draft.url.absoluteString.count <= 7000)
        #expect(fields["dispositivo"] == "Android")
        #expect(fields["diagnostica"]?.contains("Chalk 1.0 (42)") == true)
        #expect(fields["diagnostica"]?.contains("riga numero 50") == false)
        #expect(fields["diagnostica"]?.localizedCaseInsensitiveContains("appunti") == true)
    }

    @Test func specialCharactersInTheNoteSurvive() {
        let note = "Voto 7½ & \"prova\" #1\ncon accento è"
        #expect(items(report().issueDraft(note: note).url)["cosa"] == note)
    }

    @Test func emptyNoteLeavesTheFieldOut() {
        #expect(items(report().issueDraft(note: "  \n ").url)["cosa"] == nil)
    }
}
