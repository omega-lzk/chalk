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
}
