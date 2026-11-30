import Foundation

/// Il corpo di un evento come lo vuole l'API di Google Calendar v3 (solo i campi che scriviamo).
public struct GoogleEventBody: Codable, Sendable, Equatable {
    /// Inizio o fine: `date` (tutto il giorno) oppure `dateTime` + `timeZone`.
    public struct When: Codable, Sendable, Equatable {
        public var date: String?
        public var dateTime: String?
        public var timeZone: String?
    }

    public struct Reminders: Codable, Sendable, Equatable {
        public struct Override: Codable, Sendable, Equatable {
            public var method: String
            public var minutes: Int
        }
        public var useDefault: Bool
        public var overrides: [Override]?
    }

    public struct Extended: Codable, Sendable, Equatable {
        public var `private`: [String: String]
    }

    public var summary: String
    public var description: String
    public var start: When
    public var end: When
    public var reminders: Reminders
    public var extendedProperties: Extended
    /// "transparent" (libero) per gli eventi di tutto il giorno, "opaque" (occupato) con l'orario: come `availability` su Apple.
    public var transparency: String?
}

/// Un evento letto da Google: ci servono solo l'id e le proprietà private.
public struct GoogleEvent: Decodable, Sendable {
    struct Extended: Decodable, Sendable {
        let `private`: [String: String]?
    }

    public let id: String
    let extendedProperties: Extended?

    public init(id: String, privateProperties: [String: String]?) {
        self.id = id
        self.extendedProperties = privateProperties.map { Extended(private: $0) }
    }
}

/// Traduzione tra `CalendarItemSpec` (uguale per Apple e Google) e gli eventi di Google Calendar.
public enum GoogleCalendarMapping {
    /// Proprietà private con cui riconosciamo i nostri eventi (come l'URL `classeviva://` su Apple).
    static let keyProperty = "cvKey"
    static let hashProperty = "cvHash"
    static let targetProperty = "cvTarget"

    /// Versione della traduzione: se in futuro cambia il modo di scrivere gli eventi, si cambia il prefisso
    /// e gli eventi già creati si aggiornano alla prima sincronizzazione.
    static let hashVersion = "g1-"

    /// Limite di Google per i promemoria: 4 settimane.
    static let maxReminderMinutes = 40_320

    /// Google accetta descrizioni fino a circa 8192 caratteri: per prudenza se ne scrivono 8000.
    static let maxDescriptionLength = 8000

    public static func body(for spec: CalendarItemSpec) -> GoogleEventBody {
        let zone = CVDate.timeZone.identifier
        let start: GoogleEventBody.When
        let end: GoogleEventBody.When
        if spec.isAllDay {
            // Il giorno di fine è esclusivo: sempre almeno il giorno dopo l'inizio.
            let cal = CVDate.calendar
            let first = cal.startOfDay(for: spec.start)
            var last = cal.startOfDay(for: spec.end)
            if last <= first { last = cal.date(byAdding: .day, value: 1, to: first)! }
            start = .init(date: day(first))
            end = .init(date: day(last))
        } else {
            start = .init(dateTime: dateTime(spec.start), timeZone: zone)
            end = .init(dateTime: dateTime(spec.end), timeZone: zone)
        }

        var reminders = GoogleEventBody.Reminders(useDefault: false, overrides: nil)
        if let offset = spec.alarmOffset {
            let minutes = min(max(Int((-offset / 60).rounded()), 0), maxReminderMinutes)
            reminders.overrides = [.init(method: "popup", minutes: minutes)]
        }

        return GoogleEventBody(
            summary: spec.title, description: String(spec.notes.prefix(maxDescriptionLength)), start: start, end: end, reminders: reminders,
            extendedProperties: .init(private: [
                keyProperty: spec.key, hashProperty: hashVersion + spec.contentHash, targetProperty: spec.target.rawValue
            ]),
            transparency: spec.isAllDay ? "transparent" : "opaque")
    }

    /// `nil` se manca `cvKey`: l'evento non è nostro e non si tocca mai.
    public static func existingItem(from event: GoogleEvent, target: CalendarTarget) -> ExistingItem? {
        guard let properties = event.extendedProperties?.private,
              let key = properties[keyProperty], !key.isEmpty else { return nil }
        // Un'impronta di un'altra versione (o senza prefisso) diventa vuota: non coincide mai e l'evento si aggiorna.
        var hash = properties[hashProperty] ?? ""
        hash = hash.hasPrefix(hashVersion) ? String(hash.dropFirst(hashVersion.count)) : ""
        return ExistingItem(identifier: event.id, key: key, hash: hash, target: target)
    }

    // MARK: Date

    /// "2026-12-03", nel fuso italiano.
    private static func day(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = CVDate.timeZone
        formatter.formatOptions = [.withFullDate]
        return formatter.string(from: date)
    }

    /// RFC 3339 con l'offset del giorno stesso ("2026-03-30T10:00:00+02:00").
    private static func dateTime(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = CVDate.timeZone
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}
