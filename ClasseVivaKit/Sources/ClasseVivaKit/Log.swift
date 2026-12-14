import Foundation
import os

/// Log visibili in Console.app o con:
/// `log stream --predicate 'subsystem == "me.massimojanconte.chalk"' --level debug`
/// Ogni riga passa prima dal `Redactor`: codici utente, ID, email e token diventano `•` o `#`, e il testo è tagliato.
/// Su iOS le righe finiscono anche nel registro della diagnostica (`DiagnosticLog`), che si invia con "Segnala un problema".
public enum Log {
    public enum Category: String, Sendable {
        case api, sync, app
    }

    public enum Level: String, Sendable {
        case debug, info, error
    }

    private static let api = Logger(subsystem: "me.massimojanconte.chalk", category: "api")
    private static let sync = Logger(subsystem: "me.massimojanconte.chalk", category: "sync")
    private static let app = Logger(subsystem: "me.massimojanconte.chalk", category: "app")

    public static func write(_ category: Category, _ level: Level, _ message: String) {
        let text = Redactor.redact(message)
        let logger = switch category {
        case .api: api
        case .sync: sync
        case .app: app
        }
        switch level {
        case .debug: logger.debug("\(text, privacy: .public)")
        case .info: logger.info("\(text, privacy: .public)")
        case .error: logger.error("\(text, privacy: .public)")
        }
        #if os(iOS)
        let entry = DiagnosticLog.Entry(date: .now, category: category.rawValue, level: level.rawValue, message: text)
        Task { await DiagnosticLog.shared.append(entry) }
        #endif
    }
}
