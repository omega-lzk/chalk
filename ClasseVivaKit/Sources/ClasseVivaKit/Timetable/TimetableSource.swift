import Foundation

/// L'orario non ha un endpoint: la scuola lo pubblica in bacheca come PDF ("Orario dal … al …",
/// allegato "…Orario_Classi…"). Qui si scelgono i PDF da provare e si tengono in cache.
public enum TimetableSource {
    public typealias Candidate = (notice: Notice, attachment: Notice.Attachment)

    /// Circolari d'orario delle classi, dalla più recente: "orari" nel titolo, ma non gli orari di ricevimento o segreteria.
    public static func notices(in notices: [Notice]) -> [Notice] {
        notices
            .filter {
                let title = $0.title.lowercased()
                return title.contains("orari") && !title.contains("ricevimento") && !title.contains("segreteria")
            }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    /// PDF da provare, in ordine: per ogni circolare (dalla più recente, al massimo `maxNotices`) prima gli allegati
    /// con "classi" nel nome, poi gli altri PDF. Ci si ferma al primo che contiene la classe (`TimetableSearch`).
    public static func candidates(in notices: [Notice], maxNotices: Int = 3) -> [Candidate] {
        Self.notices(in: notices).prefix(maxNotices).flatMap { notice -> [Candidate] in
            let attachments = notice.attachments ?? []
            let classes = attachments.filter { name($0).contains("classi") }
            let others = attachments.filter { !name($0).contains("classi") && mayBePDF($0) }
            return (classes + others).map { (notice: notice, attachment: $0) }
        }
    }

    private static func name(_ attachment: Notice.Attachment) -> String {
        (attachment.fileName ?? "").lowercased()
    }

    /// Nome che finisce in ".pdf" o senza estensione (il contenuto si controlla comunque dopo il download).
    private static func mayBePDF(_ attachment: Notice.Attachment) -> Bool {
        let file = name(attachment)
        return file.hasSuffix(".pdf") || !file.contains(".")
    }

    public static func cachedFile(for notice: Notice, attachment: Notice.Attachment) -> URL {
        directory.appending(path: "\(notice.pubId)-\(attachment.attachNum).pdf")
    }

    private static var directory: URL {
        let dir = URL.applicationSupportDirectory.appending(path: "ClasseViva/timetable", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Scarica l'allegato se non è già in cache e restituisce il percorso locale; `nil` se non è un PDF.
    public static func fetch(_ notice: Notice, _ attachment: Notice.Attachment,
                             client: ClasseVivaClient) async throws -> URL? {
        let url = cachedFile(for: notice, attachment: attachment)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        let data = try await client.attachment(of: notice, number: attachment.attachNum)
        guard data.starts(with: Data("%PDF".utf8)) else {
            Log.api.error("allegato orario non è un PDF (\(data.count, privacy: .public) byte)")
            return nil
        }
        try data.write(to: url, options: .atomic)
        Log.api.info("orario scaricato: \(attachment.fileName ?? "-", privacy: .public)")
        return url
    }
}
