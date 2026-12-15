import Foundation

/// Toglie dai log ciò che può identificare lo studente, prima di scriverli ovunque.
/// - `students/<codice>/` → `students/•/`
/// - `notes/<tipo>/` (4 lettere maiuscole, per esempio il tipo di nota) → `notes/•/`
/// - email → `•@•`
/// - dopo token, pass, pwd, Authorization (e `Bearer`) → `•`
/// - codici utente (`S1234567X`, numeri di 6 o più cifre) → `•`
/// - UUID, hash esadecimali e sequenze di 4 o più cifre → `#`
/// - tutto tagliato a 120 caratteri
public enum Redactor {
    public static let maxLength = 120

    private struct Rule: @unchecked Sendable {
        let regex: NSRegularExpression
        let template: String

        init(_ pattern: String, _ template: String) {
            regex = try! NSRegularExpression(pattern: pattern)
            self.template = template
        }
    }

    /// L'ordine conta: prima le forme più specifiche.
    private static let rules: [Rule] = [
        Rule(#"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#, "•@•"),
        Rule(#"\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b"#, "#"),
        Rule(#"(?i)(students/)[^/\s?]+"#, "$1•"),
        Rule(#"(notes/)[A-Z]{4}\b"#, "$1•"),
        Rule(#"(?i)\b(bearer\s+)[^\s"',;&]+"#, "$1•"),
        Rule(#"(?i)\b((?:[a-z_\-]*token|pass(?:word)?|pwd|authorization)["']?\s*[:=]\s*["']?)(?:bearer\s+)?[^\s"',;&]+"#, "$1•"),
        Rule(#"\b[A-Z]?\d{6,}[A-Z]?\b"#, "•"),
        Rule(#"\b(?=[0-9a-fA-F]*\d)(?=[0-9a-fA-F]*[a-fA-F])[0-9a-fA-F]{8,}\b"#, "#"),
        Rule(#"\d{4,}"#, "#"),
    ]

    public static func redact(_ text: String, truncate: Bool = true) -> String {
        var result = text
        for rule in rules {
            let range = NSRange(result.startIndex..., in: result)
            result = rule.regex.stringByReplacingMatches(in: result, range: range, withTemplate: rule.template)
        }
        if truncate, result.count > maxLength {
            result = String(result.prefix(maxLength - 1)) + "…"
        }
        return result
    }
}
