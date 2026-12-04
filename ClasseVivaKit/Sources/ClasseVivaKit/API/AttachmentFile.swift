import Foundation

/// Nome del file temporaneo di un allegato o documento scaricato. QuickLook sceglie come aprire il file dall'estensione:
/// senza (o con un nome tipo "Circolare n. 45", dove ".  45" non è un'estensione) l'anteprima non si apre.
public enum AttachmentFile {
    public struct EmptyError: LocalizedError {
        public var errorDescription: String? { "Il registro ha risposto senza il file. Riprova più tardi." }
    }

    public static func validate(_ data: Data) throws {
        if data.isEmpty { throw EmptyError() }
    }

    private static let knownExtensions: Set<String> = [
        "pdf", "png", "jpg", "jpeg", "gif", "heic", "txt", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "odt", "ods", "zip", "rtf", "csv"
    ]

    public static func name(_ proposed: String?, fallback: String, data: Data) -> String {
        var base = (proposed ?? "")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty { base = fallback }
        let ext = (base as NSString).pathExtension.lowercased()
        if knownExtensions.contains(ext) { return base }
        return base + "." + (sniffedExtension(of: data) ?? "pdf")
    }

    private static func sniffedExtension(of data: Data) -> String? {
        let head = [UInt8](data.prefix(8))
        if head.starts(with: Array("%PDF".utf8)) { return "pdf" }
        if head.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if head.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
        if head.starts(with: Array("GIF8".utf8)) { return "gif" }
        if head.starts(with: [0x50, 0x4B, 0x03, 0x04]) { return "zip" }
        return nil
    }
}
