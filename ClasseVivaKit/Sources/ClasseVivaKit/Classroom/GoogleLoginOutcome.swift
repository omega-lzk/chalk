import Foundation

/// Cosa fare dopo un accesso a Google, da Classroom o dal Calendario. Il token è uno solo per tutte le funzioni
/// (un solo `GoogleTokens` nel Portachiavi): salvandolo lo si sostituisce per tutte, quindi il nuovo accesso non deve
/// mai lasciare una funzione già in uso senza i suoi permessi o con l'account di un'altra persona.
public struct GoogleLoginOutcome: Equatable, Sendable {
    public enum Problem: Equatable, Sendable {
        /// Account diverso da quello delle funzioni già in uso: non si salva niente.
        case otherAccount(current: String)
        /// Google non ha detto con quale account si è fatto l'accesso (es. lettura dell'email fallita) e una funzione
        /// è già in uso con un account noto: non si può controllare che sia lo stesso, quindi non si salva niente.
        case accountNotVerified(current: String)
        /// Il token nuovo non copre una funzione già in uso: si tiene quello di prima.
        case wouldDisconnect([GoogleFeature])
        /// Permessi tolti nella schermata di Google: quelle funzioni non si collegano (le altre sì).
        case notGranted([GoogleFeature])
    }

    /// Le funzioni da usare con il token nuovo. Vuoto: il token nuovo non si salva e resta tutto com'era.
    public let connect: Set<GoogleFeature>
    /// `nil` se Google ha concesso tutto quello che si è chiesto.
    public let problem: Problem?

    /// Vero se il token nuovo va salvato (al posto di quello di prima).
    public var storesTokens: Bool { !connect.isEmpty }

    /// - Parameters:
    ///   - requested: le funzioni chieste con questo accesso.
    ///   - inUse: le funzioni già collegate prima di questo accesso.
    ///   - currentEmail: l'account delle funzioni in uso, se lo si conosce.
    ///   - tokens: i token appena ricevuti da Google.
    public static func evaluate(requested: Set<GoogleFeature>, inUse: Set<GoogleFeature>,
                                currentEmail: String?, tokens: GoogleTokens) -> GoogleLoginOutcome {
        // Regola dello stesso account: con una funzione già in uso, il nuovo accesso deve essere dello stesso account
        // Google. Altrimenti, sostituendo il token unico, la funzione in uso passerebbe di nascosto all'altro account.
        // Per cambiare account si scollegano prima le funzioni in uso. Se l'account in uso è noto e quello nuovo no,
        // non si può controllare: si chiede di riprovare. L'accesso è ammesso senza controllo solo se non si conosce
        // l'account in uso (token salvati senza email).
        if !inUse.isEmpty, let current = currentEmail, !current.isEmpty {
            guard let chosen = tokens.email, !chosen.isEmpty else {
                return GoogleLoginOutcome(connect: [], problem: .accountNotVerified(current: current))
            }
            if current.caseInsensitiveCompare(chosen) != .orderedSame {
                return GoogleLoginOutcome(connect: [], problem: .otherAccount(current: current))
            }
        }
        // Una funzione già in uso che il token nuovo non copre (per esempio se Google non manda `scope` e valgono
        // solo i permessi chiesti): sostituendo il token la si scollegherebbe senza dirlo. Si tiene quello di prima.
        let uncovered = ordered(inUse.filter { !tokens.has($0) })
        if !uncovered.isEmpty {
            return GoogleLoginOutcome(connect: [], problem: .wouldDisconnect(uncovered))
        }
        // Le funzioni chieste e quelle già in uso, se il token nuovo le permette.
        let connect = requested.union(inUse).filter { tokens.has($0) }
        // Con il consenso granulare si può togliere un permesso: quella funzione non si collega.
        let missing = ordered(requested.filter { !tokens.has($0) })
        return GoogleLoginOutcome(connect: connect, problem: missing.isEmpty ? nil : .notGranted(missing))
    }

    /// Il messaggio per l'utente, `nil` se è andato tutto come chiesto.
    public var message: String? {
        guard let problem else { return nil }
        switch problem {
        case .otherAccount(let current):
            return "Usa lo stesso account Google già collegato (\(current)): Classroom e Calendario usano un solo accesso. "
                + "Per usare un altro account scollega prima Classroom e Google Calendar nelle Impostazioni."
        case .accountNotVerified(let current):
            return "Non è stato possibile verificare l'account Google scelto: riprova. "
                + "Deve essere lo stesso già collegato (\(current))."
        case .wouldDisconnect(let features):
            return "Google non ha confermato i permessi di \(Self.names(features)), già in uso: per non scollegare niente "
                + "l'accesso non è stato salvato. Accedi di nuovo lasciando selezionate tutte le caselle."
        case .notGranted(let features):
            return "Non hai concesso il permesso per \(Self.names(features)): accedi di nuovo e lascia selezionate tutte le caselle."
        }
    }

    /// Nell'ordine di `GoogleFeature.allCases`, così i messaggi non cambiano da un avvio all'altro.
    private static func ordered(_ features: Set<GoogleFeature>) -> [GoogleFeature] {
        GoogleFeature.allCases.filter { features.contains($0) }
    }

    private static func names(_ features: [GoogleFeature]) -> String {
        features.map(\.title).joined(separator: " e ")
    }
}
