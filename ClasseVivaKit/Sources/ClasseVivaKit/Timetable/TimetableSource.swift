import Foundation

/// L'orario non ha un endpoint: la scuola lo pubblica in bacheca come PDF ("Orario dal … al …",
/// allegato "…Orario_Classi…"). Qui si trova la circolare più recente e si tiene il PDF in cache.
public enum TimetableSource {
    public static func latest(in notices: [Notice]) -> (notice: Notice, attachment: Notice.Attachment)? {
        notices
            .filter { $0.title.lowercased().contains("orari") }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            .lazy
            .compactMap { notice in
                notice.attachments?
                    .first { ($0.fileName ?? "").lowercased().contains("classi") }
                    .map { (notice, $0) }
            }
            .first
    }

    public static func cachedFile(for notice: Notice, attachment: Notice.Attachment) -> URL {
        directory.appending(path: "\(notice.pubId)-\(attachment.attachNum).pdf")
    }

    private static var directory: URL {
        let dir = URL.applicationSupportDirectory.appending(path: "ClasseViva/timetable", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Scarica il PDF se non è già in cache e restituisce il percorso locale.
    public static func fetch(from notices: [Notice], client: ClasseVivaClient) async throws -> URL? {
        guard let (notice, attachment) = latest(in: notices) else { return nil }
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
