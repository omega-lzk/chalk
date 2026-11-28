import Foundation

/// Nomi leggibili e uniformi per le materie, sia dalle sigle dell'orario ("L.SIS.RETI")
/// sia dai nomi estesi di ClasseViva ("LINGUA E LETTERATURA ITALIANA").
public enum SubjectNames {
    private static let codes: [String: String] = [
        "ITA": "Italiano", "STO": "Storia", "ING": "Inglese", "MAT": "Matematica",
        "MATCMPL": "Complementi di matematica", "INF": "Informatica", "SISTRETI": "Sistemi e reti",
        "SISRETI": "Sistemi e reti", "TPSIT": "TPSIT", "TELECOM": "Telecomunicazioni", "TEL": "Telecomunicazioni",
        "SCMOT": "Scienze motorie", "REL": "Religione", "IRC": "Religione", "RC": "Religione", "RELALT": "Religione", "DIR": "Diritto", "GEO": "Geografia",
        "FIS": "Fisica", "CHIM": "Chimica", "STA": "Scienze e tecnologie applicate", "TTRG": "Tecnologie grafiche",
        "SCSPERF": "Fisica", "SCSPERC": "Chimica", "SCSPERST": "Scienze della terra", "SUPPL": "Supplenza",
        "GPRO": "Gestione progetto", "ELTELN": "Elettrotecnica", "SISTEL": "Sistemi elettronici", "TPSE": "TPSE"
    ]

    private static let classeViva: [String: String] = [
        "LINGUA E LETTERATURA ITALIANA": "Italiano", "LINGUA INGLESE": "Inglese",
        "SCIENZE MOTORIE E SPORTIVE": "Scienze motorie", "RELIGIONE CATTOLICA": "Religione",
        "RELIGIONE": "Religione", "COMPLEMENTI DI MATEMATICA": "Complementi di matematica", "TPSIT": "TPSIT",
        "TECNOLOGIE E PROGETTAZIONE DI SISTEMI INFORMATICI E DI TELECOMUNICAZIONI": "TPSIT"
    ]

    private static func key(_ code: String) -> String {
        code.uppercased().filter { $0.isLetter }
    }

    /// "L.SIS.RETI" → "Lab. sistemi e reti", "Sc.Mot." → "Scienze motorie".
    public static func name(forCode code: String) -> String {
        var k = key(code)
        var lab = false
        if code.uppercased().hasPrefix("L.") || code.uppercased().hasPrefix("L ") {
            lab = true
            k.removeFirst()
        }
        guard let base = codes[k] else { return code }
        guard lab else { return base }
        let isAcronym = base == base.uppercased()
        return "Lab. " + (isAcronym ? base : base.prefix(1).lowercased() + base.dropFirst())
    }

    /// Nome ClasseViva ("SISTEMI E RETI") → "Sistemi e reti".
    public static func name(forClasseViva desc: String) -> String {
        let upper = desc.uppercased().trimmingCharacters(in: .whitespaces)
        if let known = classeViva[upper] { return known }
        if upper.hasPrefix("RELIGIONE") { return "Religione" }
        // "Tecnologie e progettazione…" oppure "Tecnologie e tecniche di progettazione di sistemi informatici…".
        if upper.hasPrefix("TECNOLOGIE E PROGETTAZIONE") || upper.contains("PROGETTAZIONE DI SISTEMI INFORMATICI") { return "TPSIT" }
        let lower = upper.lowercased()
        return lower.prefix(1).uppercased() + lower.dropFirst()
    }

    /// Sigle dell'ora di religione (solo lettere): "REL", "IRC", "I.R.C.", "RC", "REL/ALT".
    private static let religionKeys: Set<String> = ["REL", "IRC", "RC", "RELALT", "IRCALT", "RELCATT"]

    /// Ora di religione cattolica, comunque sia scritta: nome dell'app ("Religione"), nome di ClasseViva
    /// ("RELIGIONE CATTOLICA", "I.R.C.") o sigla dell'orario ("REL", "IRC", "REL/ALT").
    /// Da usare al posto dei confronti con "Religione": esclusione dai voti e conteggio delle ore.
    public static func isReligion(_ value: String) -> Bool {
        let upper = value.uppercased().trimmingCharacters(in: .whitespaces)
        if upper.hasPrefix("RELIGION") || upper.hasPrefix("IRC ") { return true }
        if base(value).uppercased().hasPrefix("RELIGION") { return true }
        return religionKeys.contains(key(value))
    }

    /// Materia "di base" per colori e raggruppamenti: il laboratorio ha il colore della teoria.
    public static func base(_ name: String) -> String {
        guard name.hasPrefix("Lab. ") else { return name }
        let rest = String(name.dropFirst(5))
        return rest.prefix(1).uppercased() + rest.dropFirst()
    }
}
