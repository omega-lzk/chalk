import Foundation

/// Registro circolare della diagnostica: `Application Support/Diagnostica/log.txt`.
/// Al massimo 300 righe e 7 giorni; le righe arrivano già passate dal `Redactor`.
public actor DiagnosticLog {
    public struct Entry: Sendable, Equatable {
        public var date: Date
        public var category: String
        public var level: String
        public var message: String

        public init(date: Date, category: String, level: String, message: String) {
            self.date = date
            self.category = category
            self.level = level
            self.message = message
        }

        /// `2026-11-28 10:15:03 api error: …` (ora italiana, come il resto dell'app).
        var line: String {
            "\(Self.format(date)) \(category) \(level): \(message.replacingOccurrences(of: "\n", with: " "))"
        }

        init?(line: String) {
            // Data e ora (19 caratteri), spazio, categoria, spazio, livello e due punti, spazio, messaggio.
            guard line.count > 20, let date = Self.parse(String(line.prefix(19))) else { return nil }
            let rest = line.dropFirst(20)
            let parts = rest.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3, parts[1].hasSuffix(":") else { return nil }
            self.init(date: date, category: String(parts[0]), level: String(parts[1].dropLast()), message: String(parts[2]))
        }

        /// DateFormatter è sicuro tra thread diversi da iOS 7 e macOS 10.9.
        nonisolated(unsafe) private static let formatter: DateFormatter = {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "Europe/Rome")
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            return formatter
        }()

        static func format(_ date: Date) -> String { formatter.string(from: date) }
        static func parse(_ text: String) -> Date? { formatter.date(from: text) }
    }

    public static let maxLines = 300
    public static let maxAge: TimeInterval = 7 * 24 * 60 * 60

    public static let shared = DiagnosticLog(url: defaultURL)

    public static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Diagnostica", isDirectory: true).appendingPathComponent("log.txt")
    }

    private let url: URL
    private var entries: [Entry]?

    public init(url: URL) {
        self.url = url
    }

    public func append(_ entry: Entry) {
        var all = load()
        // Le scritture arrivano da Task diversi: se una è in ritardo, si rimette in ordine.
        if let last = all.last, last.date > entry.date {
            let index = all.lastIndex { $0.date <= entry.date }.map { $0 + 1 } ?? 0
            all.insert(entry, at: index)
        } else {
            all.append(entry)
        }
        entries = Self.trimmed(all, now: entry.date)
        save()
    }

    /// Le ultime `limit` righe, dalla più vecchia alla più recente.
    public func lines(last limit: Int = 100, now: Date = .now) -> [String] {
        Self.trimmed(load(), now: now).suffix(limit).map(\.line)
    }

    public func clear() {
        entries = []
        try? FileManager.default.removeItem(at: url)
    }

    static func trimmed(_ entries: [Entry], now: Date) -> [Entry] {
        let recent = entries.filter { now.timeIntervalSince($0.date) <= maxAge }
        return Array(recent.suffix(maxLines))
    }

    private func load() -> [Entry] {
        if let entries { return entries }
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let loaded = text.split(separator: "\n").compactMap { Entry(line: String($0)) }
        entries = loaded
        return loaded
    }

    private func save() {
        guard let entries else { return }
        let text = entries.map(\.line).joined(separator: "\n") + "\n"
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if canImport(Darwin)
        // Anche dall'aggiornamento in background, a telefono bloccato.
        try? Data(text.utf8).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? Data(text.utf8).write(to: url, options: .atomic)
        #endif
    }
}
