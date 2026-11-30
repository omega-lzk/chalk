import Foundation

/// Totale ufficiale di ore di assenza letto dal registro web, con il momento della lettura.
public struct OfficialAbsenceHours: Codable, Sendable, Equatable {
    public let hours: Double
    public let readAt: Date

    public init(hours: Double, readAt: Date) {
        self.hours = hours
        self.readAt = readAt
    }
}

/// Scheda Sintetica del registro web (`consultasingolo.php`): il server scrive nell'HTML
/// "ore di assenza: N (P %)". Dettagli in `docs/sintetica-ore-assenza.md`.
public enum SinteticaPage {
    /// Le ore di assenza ufficiali, o `nil` se la frase non c'è (mai 0 al suo posto).
    public static func parse(html: String) -> Double? {
        let regex = #/ore di assenza:(?:\s|&nbsp;)*(\d+(?:[.,]\d+)?)(?:\s|&nbsp;)*\((?:\s|&nbsp;)*(\d+(?:[.,]\d+)?)(?:\s|&nbsp;)*%(?:\s|&nbsp;)*\)/#
        guard let match = html.firstMatch(of: regex) else { return nil }
        return Double(match.1.replacingOccurrences(of: ",", with: "."))
    }

    /// La risposta è la pagina di login (sessione scaduta o assente): non contiene la scheda.
    public static func isLogin(html: String) -> Bool {
        html.contains("Login CVV") && !html.contains("skeda_sintesi")
    }
}
