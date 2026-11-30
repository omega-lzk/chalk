import Foundation

/// La classe dello studente e il suo abbinamento alle etichette delle righe del PDF d'orario.
///
/// Il registro scrive la classe in modi diversi ("4C INFORMATICA", "1^A", "1 A"); il PDF ha etichette come
/// "1A", "1AG", "4CI", "5AT". Si confrontano solo lettere e cifre e non si sceglie mai a caso: se l'abbinamento
/// non è sicuro lo si dice (`notFound`, `ambiguous`) e decide lo studente.
public enum ClassCode {
    public enum Match: Sendable, Equatable {
        /// L'etichetta trovata, com'è scritta nel PDF.
        case found(String)
        case notFound
        /// Le etichette possibili, come sono scritte nel PDF.
        case ambiguous([String])
    }

    private static let separators: Set<Character> = [" ", "^", "°", "º", "ª", "-", "_", ".", "/"]

    /// Numero e lettere della classe: "4C INFORMATICA" → "4C", "1^A" → "1A", "1 A" → "1A".
    /// `nil` se non c'è un numero seguito da almeno una lettera.
    public static func parse(_ classDesc: String) -> String? {
        split(classDesc)?.code
    }

    /// Codice della classe e parole che lo seguono ("4C INFORMATICA" → "4C", ["INFORMATICA"]).
    static func split(_ classDesc: String) -> (code: String, hint: [String])? {
        let chars = Array(classDesc.uppercased())
        guard var i = chars.firstIndex(where: isDigit) else { return nil }
        var code = ""
        while i < chars.count, isDigit(chars[i]) {
            code.append(chars[i])
            i += 1
        }
        while i < chars.count, separators.contains(chars[i]) { i += 1 }
        var letters = ""
        while i < chars.count, chars[i].isLetter {
            letters.append(chars[i])
            i += 1
        }
        guard !letters.isEmpty else { return nil }
        let hint = String(chars[i...]).split(whereSeparator: { !$0.isLetter }).map(String.init)
        return (code + letters, hint)
    }

    /// Solo lettere e cifre, maiuscole: "4C_INF" → "4CINF", "1^A" → "1A".
    public static func normalize(_ label: String) -> String {
        label.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    /// `label` (normalizzata) è il codice seguito solo da lettere: "1AG" per "1A", "4CI" per "4C"; non "1A2", non "11A".
    static func isExtension(_ label: String, of code: String) -> Bool {
        !code.isEmpty && label.count > code.count && label.hasPrefix(code)
            && label.dropFirst(code.count).allSatisfy(\.isLetter)
    }

    /// Le lettere in più dell'etichetta sono confermate dalle parole dopo il codice nel registro:
    /// "I" o "INF" per "INFORMATICA", "IET" per "INFORMATICA E TELECOMUNICAZIONI". Senza parole, mai.
    static func hintConfirms(extension label: String, of code: String, hint: [String]) -> Bool {
        guard isExtension(label, of: code), let first = hint.first else { return false }
        let suffix = String(label.dropFirst(code.count))
        let initials = String(hint.compactMap(\.first))
        return first.hasPrefix(suffix) || initials.hasPrefix(suffix)
    }

    /// Abbinamento della classe del registro ("4C INFORMATICA") alle etichette del PDF.
    public static func match(classDesc: String, labels: [String]) -> Match {
        guard let parts = split(classDesc) else { return match(code: normalize(classDesc), labels: labels) }
        return match(code: parts.code, hint: parts.hint, labels: labels)
    }

    /// 1) etichetta uguale al codice → presa;
    /// 2) altrimenti le etichette "codice + sole lettere" ("1AG", "4CI"): se una sola ha le lettere in più confermate
    ///    da `hint` → presa; se sono due o più → `.ambiguous`; una sola non confermata ("1AG" per "1A") → `.notFound`:
    ///    è quasi sempre un'altra classe, e mostrarne l'orario in silenzio è l'errore peggiore;
    /// 3) nessuna → `.notFound`.
    public static func match(code: String, hint: [String] = [], labels: [String]) -> Match {
        let code = normalize(code)
        guard !code.isEmpty else { return .notFound }
        var seen = Set<String>()
        let unique = labels
            .map { (label: $0, key: normalize($0)) }
            .filter { !$0.key.isEmpty && seen.insert($0.key).inserted }
        if let exact = unique.first(where: { $0.key == code }) { return .found(exact.label) }
        let candidates = unique.filter { isExtension($0.key, of: code) }
        let confirmed = candidates.filter { hintConfirms(extension: $0.key, of: code, hint: hint) }
        if confirmed.count == 1 { return .found(confirmed[0].label) }
        if confirmed.count > 1 { return .ambiguous(confirmed.map(\.label)) }
        return candidates.count > 1 ? .ambiguous(candidates.map(\.label)) : .notFound
    }

    /// L'etichetta di un orario salvato è ancora quella giusta per questa classe (stesse regole di `match`).
    static func accepts(label: String, classDesc: String) -> Bool {
        let key = normalize(label)
        guard let parts = split(classDesc) else { return key == normalize(classDesc) }
        return key == parts.code || hintConfirms(extension: key, of: parts.code, hint: parts.hint)
    }

    private static func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }
}
