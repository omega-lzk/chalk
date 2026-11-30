import Foundation

/// Cosa è già stato visto (e quindi non va più notificato): voti, note e circolari.
/// Il primo aggiornamento segna tutto come visto senza avvisi, così non arriva una valanga di notifiche.
public struct NotificationLedger: Codable, Sendable, Equatable {
    /// `Grade.evtId`
    public var seenGrades: Set<Int> = []
    /// "categoria-evtId" (`NotificationLedger.key(for:)`): gli `evtId` delle note si ripetono tra categorie.
    public var seenNotes: Set<String> = []
    /// `Notice.pubId`
    public var seenNotices: Set<Int> = []
    /// Falso finché il primo aggiornamento non ha segnato tutto come visto.
    public var isSeeded = false

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seenGrades = (try? c.decodeIfPresent(Set<Int>.self, forKey: .seenGrades)) ?? []
        seenNotes = (try? c.decodeIfPresent(Set<String>.self, forKey: .seenNotes)) ?? []
        seenNotices = (try? c.decodeIfPresent(Set<Int>.self, forKey: .seenNotices)) ?? []
        isSeeded = (try? c.decodeIfPresent(Bool.self, forKey: .isSeeded)) ?? false
    }

    public static func key(for note: DisciplinaryNote) -> String {
        "\(note.category ?? "")-\(note.evtId)"
    }
}

/// Il registro delle notifiche su disco, accanto allo snapshot. Leggibile anche a telefono bloccato
/// (dopo il primo sblocco), perché serve all'aggiornamento in background.
public enum NotificationLedgerStore {
    private static var url: URL {
        let dir = URL.applicationSupportDirectory.appending(path: "ClasseViva", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "notifications.json")
    }

    public static func load() -> NotificationLedger {
        guard let data = try? Data(contentsOf: url),
              let ledger = try? JSONDecoder().decode(NotificationLedger.self, from: data) else { return NotificationLedger() }
        return ledger
    }

    public static func save(_ ledger: NotificationLedger) {
        guard let data = try? JSONEncoder().encode(ledger) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    public static func clear() {
        try? FileManager.default.removeItem(at: url)
    }
}
