import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Scheda Sintetica")
struct SinteticaPageTests {
    func page(_ text: String) -> String {
        "<html><table id=\"skeda_sintesi\"><tr><td><p class=\"double\" align=\"center\">  \(text)\n</td></tr></table></html>"
    }

    @Test func parsesIntegerHours() {
        #expect(SinteticaPage.parse(html: page("ore di assenza: 37  (3.50 %)")) == 37)
    }

    @Test func parsesDecimalWithComma() {
        #expect(SinteticaPage.parse(html: page("ore di assenza: 12,5  (1,18 %)")) == 12.5)
    }

    @Test func parsesDecimalWithPoint() {
        #expect(SinteticaPage.parse(html: page("ore di assenza: 12.5  (1.18 %)")) == 12.5)
    }

    @Test func parsesNonBreakingSpaces() {
        #expect(SinteticaPage.parse(html: page("ore di assenza:&nbsp;37&nbsp;(&nbsp;3.50&nbsp;%&nbsp;)")) == 37)
    }

    @Test func parsesZero() {
        #expect(SinteticaPage.parse(html: page("ore di assenza: 0  (0.00 %)")) == 0)
    }

    @Test func missingPhraseIsNil() {
        #expect(SinteticaPage.parse(html: "<html><table id=\"skeda_sintesi\"><tr><td>niente</td></tr></table></html>") == nil)
    }

    @Test func loginPageIsDetected() {
        let login = "<html><head><title>Login CVV Classeviva</title></head><body>accedi</body></html>"
        #expect(SinteticaPage.isLogin(html: login))
        #expect(SinteticaPage.isLogin(html: page("ore di assenza: 3  (0.3 %)")) == false)
        // Una pagina che nomina il login ma contiene la scheda non è il login.
        #expect(SinteticaPage.isLogin(html: "Login CVV " + page("x")) == false)
    }

    @Test func snapshotWithoutOfficialHoursStillDecodes() throws {
        // Cache scritta da una versione precedente: il campo non c'è.
        let old = try JSONEncoder().encode(Snapshot())
        var object = try #require(try JSONSerialization.jsonObject(with: old) as? [String: Any])
        object.removeValue(forKey: "officialAbsenceHours")
        let data = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(Snapshot.self, from: data)
        #expect(decoded.officialAbsenceHours == nil)
    }

    @Test func snapshotKeepsOfficialHoursRoundTrip() throws {
        var snapshot = Snapshot()
        let official = OfficialAbsenceHours(hours: 12.5, readAt: Date(timeIntervalSince1970: 1_790_000_000))
        snapshot.officialAbsenceHours = official
        let decoded = try JSONDecoder().decode(Snapshot.self, from: try JSONEncoder().encode(snapshot))
        #expect(decoded.officialAbsenceHours == official)
    }

    @Test func freshSnapshotHasNoOfficialHours() {
        // Dopo il logout lo snapshot è nuovo: nessun valore del precedente studente.
        #expect(Snapshot().officialAbsenceHours == nil)
    }
}
