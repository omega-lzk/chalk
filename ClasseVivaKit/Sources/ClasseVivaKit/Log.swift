import Foundation
#if canImport(os)
import os
#endif

/// Log visibili in Console.app o con:
/// `log stream --predicate 'subsystem == "me.eurus.newreg"' --level debug`
/// Ogni riga passa prima dal `Redactor`: codici utente, ID, email e token diventano `•` o `#`, e il testo è tagliato.
/// Su iOS e Android le righe finiscono anche nel registro della diagnostica (`DiagnosticLog`), che si invia con "Segnala un problema".
public enum Log {
    public enum Category: String, Sendable {
        case api, sync, app
    }

    public enum Level: String, Sendable {
        case debug, info, error
    }

    #if canImport(os)
    private static let api = Logger(subsystem: "me.eurus.newreg", category: "api")
    private static let sync = Logger(subsystem: "me.eurus.newreg", category: "sync")
    private static let app = Logger(subsystem: "me.eurus.newreg", category: "app")
    #endif

    public static func write(_ category: Category, _ level: Level, _ message: String) {
        let text = Redactor.redact(message)
        #if canImport(os)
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
        #else
        // shortcut: su Android finisce su stderr; il passaggio a logcat arriva con la fase 3 del piano.
        FileHandle.standardError.write(Data("[\(category.rawValue)] \(level.rawValue): \(text)\n".utf8))
        #endif
        #if os(iOS) || os(Android)
        let entry = DiagnosticLog.Entry(date: .now, category: category.rawValue, level: level.rawValue, message: text)
        Task { await DiagnosticLog.shared.append(entry) }
        #endif
    }
}
