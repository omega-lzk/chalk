import Foundation

/// Il testo di "Segnala un problema": app, dispositivo, stato e ultime righe del registro.
/// Dallo snapshot prende solo la data dell'ultimo aggiornamento: niente nome, scuola, classe, voti, ID o credenziali.
public struct DiagnosticReport: Sendable, Equatable {
    public struct AppInfo: Sendable, Equatable {
        public var version: String
        public var build: String
        public var commit: String

        public init(version: String, build: String, commit: String) {
            self.version = version
            self.build = build
            self.commit = commit
        }

        /// Da `Info.plist`: `CFBundleShortVersionString`, `CFBundleVersion`, `CVCommit`.
        public init(info: [String: Any]?) {
            func value(_ key: String) -> String {
                (info?[key] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "—"
            }
            self.init(version: value("CFBundleShortVersionString"), build: value("CFBundleVersion"), commit: value("CVCommit"))
        }
    }

    public struct DeviceInfo: Sendable, Equatable {
        /// Identificativo del modello, es. "iPhone16,1".
        public var model: String
        /// Es. "iOS 26.1".
        public var system: String
        /// "iPhone", "iPad" o "Mac".
        public var kind: String
        public var language: String
        /// "scuro" o "chiaro".
        public var theme: String

        public init(model: String, system: String, kind: String, language: String, theme: String) {
            self.model = model
            self.system = system
            self.kind = kind
            self.language = language
            self.theme = theme
        }

        /// Identificativo del modello da `uname` (sul simulatore quello del dispositivo simulato).
        public static func modelIdentifier() -> String {
            if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
            #if canImport(Darwin)
            var info = utsname()
            uname(&info)
            let machine = withUnsafeBytes(of: info.machine) { buffer in
                String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
            }
            return machine.isEmpty ? "—" : machine
            #else
            // shortcut: su Android il modello (Build.MODEL) arriva con la fase 3 del piano.
            return "—"
            #endif
        }

        /// "26.1" o "26.1.2".
        public static func systemVersion() -> String {
            let v = ProcessInfo.processInfo.operatingSystemVersion
            return v.patchVersion > 0 ? "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)" : "\(v.majorVersion).\(v.minorVersion)"
        }
    }

    public struct Status: Sendable, Equatable {
        public var loggedIn: Bool
        /// Come si accede al libretto web: "studente", "genitore", "CIE" o "non disponibile".
        public var libretto: String
        public var calendarAuthorized: Bool
        public var lastUpdate: Date?

        public init(loggedIn: Bool, libretto: String, calendarAuthorized: Bool, lastUpdate: Date?) {
            self.loggedIn = loggedIn
            self.libretto = libretto
            self.calendarAuthorized = calendarAuthorized
            self.lastUpdate = lastUpdate
        }

        public init(snapshot: Snapshot, loggedIn: Bool, libretto: String, calendarAuthorized: Bool) {
            self.init(loggedIn: loggedIn, libretto: libretto, calendarAuthorized: calendarAuthorized, lastUpdate: snapshot.updatedAt)
        }
    }

    public static let maxLogLines = 100

    public var app: AppInfo
    public var device: DeviceInfo
    public var status: Status
    public var logLines: [String]

    public init(app: AppInfo, device: DeviceInfo, status: Status, logLines: [String]) {
        self.app = app
        self.device = device
        self.status = status
        // Le righe sono già state ripulite quando sono state scritte: si ripassano per sicurezza.
        self.logLines = logLines.suffix(Self.maxLogLines).map(Self.redactMessage)
    }

    /// Il testo da inviare, con in cima quello che ha scritto lo studente (se ha scritto qualcosa).
    public func text(note: String = "", now: Date = .now) -> String {
        var lines: [String] = []
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty {
            lines += [note, ""]
        }
        lines += [
            "Chalk \(app.version) (\(app.build)) · \(app.commit)",
            "\(device.kind) \(device.model) · \(device.system)",
            "Lingua \(device.language) · tema \(device.theme)",
            "Accesso: \(status.loggedIn ? "sì" : "no")",
            "Libretto: \(status.libretto)",
            "Calendario: \(status.calendarAuthorized ? "autorizzato" : "non autorizzato")",
            "Ultimo aggiornamento: \(status.lastUpdate.map { Self.relative($0, now: now) } ?? "mai")",
        ]
        if !logLines.isEmpty {
            lines += ["", "Registro:"] + logLines
        }
        return lines.joined(separator: "\n")
    }

    /// Lascia intatte data e ora in testa alla riga (`2026-11-28 10:15:03 `), ripulisce il resto.
    static func redactMessage(_ line: String) -> String {
        let stamp = line.prefix(20)
        guard stamp.count == 20, DiagnosticLog.Entry.parse(String(stamp.prefix(19))) != nil else { return Redactor.redact(line) }
        return String(stamp) + Redactor.redact(String(line.dropFirst(20)), truncate: false)
    }

    /// "adesso", "5 minuti fa", "3 ore fa", "2 giorni fa".
    public static func relative(_ date: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        switch seconds {
        case ..<60: return "adesso"
        case ..<3600:
            let minutes = seconds / 60
            return minutes == 1 ? "1 minuto fa" : "\(minutes) minuti fa"
        case ..<86_400:
            let hours = seconds / 3600
            return hours == 1 ? "1 ora fa" : "\(hours) ore fa"
        default:
            let days = seconds / 86_400
            return days == 1 ? "1 giorno fa" : "\(days) giorni fa"
        }
    }
}
