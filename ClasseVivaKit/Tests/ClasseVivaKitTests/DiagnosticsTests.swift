import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Redactor")
struct RedactorTests {
    @Test func studentPathIsHidden() {
        #expect(Redactor.redact("GET /rest/v1/students/S1234567X/agenda/all → 200")
            == "GET /rest/v1/students/•/agenda/all → 200")
        #expect(Redactor.redact("libretto GET students/9876543/justifications → 401")
            == "libretto GET students/•/justifications → 401")
    }

    @Test func noteTypeIsHidden() {
        #expect(Redactor.redact("GET /rest/v1/students/S1234567X/notes/NTCL/read/4567 → 200")
            == "GET /rest/v1/students/•/notes/•/read/# → 200")
        #expect(Redactor.redact("notes/all → 200") == "notes/all → 200")
    }

    @Test func userCodesAndIdsAreHidden() {
        #expect(Redactor.redact("login S1234567X ok") == "login • ok")
        #expect(Redactor.redact("nota 12345678 letta") == "nota • letta")
        #expect(Redactor.redact("bacheca 4321 (2048 byte)") == "bacheca # (# byte)")
        #expect(Redactor.redact("login → 200") == "login → 200")
    }

    @Test func hashesAndUUIDsAreHidden() {
        #expect(Redactor.redact("evento a1b2c3d4e5f6 aggiornato") == "evento # aggiornato")
        #expect(Redactor.redact("id 123e4567-e89b-12d3-a456-426614174000") == "id #")
        // Parole normali con lettere da a a f restano.
        #expect(Redactor.redact("calendario cafebabe") == "calendario cafebabe")
    }

    @Test func emailsAndSecretsAreHidden() {
        #expect(Redactor.redact("account giulia.rossi@scuola.it collegato") == "account •@• collegato")
        #expect(Redactor.redact("token=abc.def&pass=segreta") == "token=•&pass=•")
        #expect(Redactor.redact("Authorization: Bearer ya29.abc") == "Authorization: •")
        #expect(Redactor.redact(#"{"pwd": "x1y2", "Z-Auth-Token": "q"}"#) == #"{"pwd": "•", "Z-Auth-Token": "•"}"#)
        #expect(Redactor.redact("401, rinnovo il token") == "401, rinnovo il token")
    }

    @Test func longTextIsCut() {
        let text = String(repeating: "parola ", count: 40)
        let redacted = Redactor.redact(text)
        #expect(redacted.count == Redactor.maxLength)
        #expect(redacted.hasSuffix("…"))
    }
}

@Suite("Registro della diagnostica")
struct DiagnosticLogTests {
    func tempURL() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "diag-\(UUID().uuidString)").appending(path: "log.txt")
    }

    @Test func keepsAtMost300Lines() async {
        let url = tempURL()
        let log = DiagnosticLog(url: url)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        for i in 0..<350 {
            await log.append(.init(date: start.addingTimeInterval(Double(i)), category: "api", level: "info", message: "riga \(i)"))
        }
        let lines = await log.lines(last: 1000, now: start.addingTimeInterval(400))
        #expect(lines.count == DiagnosticLog.maxLines)
        #expect(lines.first?.hasSuffix("api info: riga 50") == true)
        #expect(lines.last?.hasSuffix("api info: riga 349") == true)
        // Riletto da disco, uguale.
        let reloaded = await DiagnosticLog(url: url).lines(last: 1000, now: start.addingTimeInterval(400))
        #expect(reloaded == lines)
    }

    @Test func dropsLinesOlderThanAWeek() async {
        let log = DiagnosticLog(url: tempURL())
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        await log.append(.init(date: now.addingTimeInterval(-8 * 86_400), category: "app", level: "error", message: "vecchia"))
        await log.append(.init(date: now.addingTimeInterval(-60), category: "app", level: "info", message: "nuova"))
        let lines = await log.lines(now: now)
        #expect(lines.count == 1)
        #expect(lines.first?.hasSuffix("app info: nuova") == true)
    }

    @Test func lateEntriesAreSorted() async {
        let log = DiagnosticLog(url: tempURL())
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        await log.append(.init(date: now, category: "app", level: "info", message: "seconda"))
        await log.append(.init(date: now.addingTimeInterval(-1), category: "app", level: "info", message: "prima"))
        let lines = await log.lines(now: now)
        #expect(lines.map { $0.components(separatedBy: ": ").last } == ["prima", "seconda"])
    }
}

@Suite("Segnala un problema")
struct DiagnosticReportTests {
    @Test func reportHasNoPersonalData() throws {
        let now = Date.now
        var snapshot = DemoData.snapshot(now: now, full: true)
        snapshot.updatedAt = now.addingTimeInterval(-3 * 3600 - 120)
        let name = try #require(snapshot.studentName)
        let school = try #require(snapshot.card?.schoolDescription)
        let classDesc = try #require(snapshot.classDesc)
        let report = DiagnosticReport(
            app: .init(version: "0.1.0", build: "57", commit: "abc1234"),
            device: .init(model: "iPhone16,1", system: "iOS 26.1", kind: "iPhone", language: "it-IT", theme: "scuro"),
            status: .init(snapshot: snapshot, loggedIn: true, libretto: "studente", calendarAuthorized: true),
            logLines: [
                "2026-11-28 10:15:03 api debug: GET /rest/v1/students/S1234567X/grades → 200",
                "2026-11-28 10:15:04 api error: account giulia@scuola.it token=segreto",
            ])
        let text = report.text(note: "Non si apre la pagella", now: now)

        #expect(text.hasPrefix("Non si apre la pagella\n"))
        #expect(text.contains("Chalk 0.1.0 (57) · abc1234"))
        #expect(text.contains("iPhone iPhone16,1 · iOS 26.1"))
        #expect(text.contains("Ultimo aggiornamento: 3 ore fa"))
        #expect(text.contains("Libretto: studente"))
        #expect(text.contains("2026-11-28 10:15:03 api debug: GET /rest/v1/students/•/grades → 200"))

        for secret in [name, school, classDesc, "S1234567X", "giulia@scuola.it", "segreto"] {
            #expect(!text.localizedCaseInsensitiveContains(secret), "\(secret) nel testo")
        }
        for subject in Set(snapshot.grades.compactMap(\.subjectDesc)) {
            #expect(!text.localizedCaseInsensitiveContains(subject), "\(subject) nel testo")
        }
    }

    @Test func appInfoFromPlist() {
        let info = DiagnosticReport.AppInfo(info: ["CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "57", "CVCommit": ""])
        #expect(info == .init(version: "0.1.0", build: "57", commit: "—"))
    }

    @Test func relativeDates() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(DiagnosticReport.relative(now.addingTimeInterval(-10), now: now) == "adesso")
        #expect(DiagnosticReport.relative(now.addingTimeInterval(-60), now: now) == "1 minuto fa")
        #expect(DiagnosticReport.relative(now.addingTimeInterval(-3 * 3600), now: now) == "3 ore fa")
        #expect(DiagnosticReport.relative(now.addingTimeInterval(-2 * 86_400), now: now) == "2 giorni fa")
    }
}

@Suite("Versione nuova")
struct UpdateCheckerTests {
    /// Risposta di `releases/latest` di GitHub (solo i campi che servono, valori inventati).
    let release = Data("""
    {
      "tag_name": "b58",
      "name": "Chalk 0.1.0 (58)",
      "body": "Segnala un problema",
      "published_at": "2026-11-28T10:15:00Z",
      "html_url": "https://github.com/omega-lzk/chalk/releases/tag/b58",
      "draft": false,
      "assets": [
        {"name": "note.txt", "browser_download_url": "https://github.com/omega-lzk/chalk/releases/download/b58/note.txt"},
        {"name": "ClasseViva.ipa", "browser_download_url": "https://github.com/omega-lzk/chalk/releases/download/b58/ClasseViva.ipa"}
      ]
    }
    """.utf8)

    @Test func readsLatestRelease() throws {
        let latest = try #require(try UpdateChecker.latest(in: release))
        #expect(latest.version == "0.1.0")
        #expect(latest.build == 58)
        #expect(latest.notes == "Segnala un problema")
        #expect(latest.date == "2026-11-28")
        #expect(latest.downloadURL.absoluteString.hasSuffix("/b58/ClasseViva.ipa"))
    }

    @Test func withoutIPAFallsBackToReleasePage() throws {
        let json = #"{"tag_name":"b59","name":"Chalk 0.1.0 (59)","body":"  ","html_url":"https://github.com/omega-lzk/chalk/releases/tag/b59","assets":[]}"#
        let latest = try #require(try UpdateChecker.latest(in: Data(json.utf8)))
        #expect(latest.build == 59)
        #expect(latest.notes == nil)
        #expect(latest.downloadURL.absoluteString.hasSuffix("/releases/tag/b59"))
    }

    @Test func newerBuildOnly() throws {
        let latest = try UpdateChecker.latest(in: release)
        #expect(UpdateChecker.update(latest, currentBuild: 57, ignoredBuild: nil)?.build == 58)
        #expect(UpdateChecker.update(latest, currentBuild: 58, ignoredBuild: nil) == nil)
        #expect(UpdateChecker.update(latest, currentBuild: 60, ignoredBuild: nil) == nil)
        #expect(UpdateChecker.update(latest, currentBuild: nil, ignoredBuild: nil) == nil)
    }

    @Test func ignoredVersionStaysHidden() throws {
        let latest = try UpdateChecker.latest(in: release)
        #expect(UpdateChecker.update(latest, currentBuild: 57, ignoredBuild: 58) == nil)
        #expect(UpdateChecker.update(latest, currentBuild: 57, ignoredBuild: 57)?.build == 58)
    }

    @Test func unusableRelease() throws {
        // Un tag senza numero di build non è una nostra versione.
        let json = #"{"tag_name":"prova","html_url":"https://github.com/omega-lzk/chalk/releases/tag/prova"}"#
        #expect(try UpdateChecker.latest(in: Data(json.utf8)) == nil)
        #expect(throws: (any Error).self) { try UpdateChecker.latest(in: Data("<html>".utf8)) }
        #expect(throws: (any Error).self) { try UpdateChecker.latest(in: Data(#"{"message":"Not Found"}"#.utf8)) }
    }

    @Test func checksAtMostOnceADay() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(UpdateChecker.isDue(lastCheck: nil, now: now))
        #expect(!UpdateChecker.isDue(lastCheck: now.addingTimeInterval(-3600), now: now))
        #expect(UpdateChecker.isDue(lastCheck: now.addingTimeInterval(-25 * 3600), now: now))
    }
}
