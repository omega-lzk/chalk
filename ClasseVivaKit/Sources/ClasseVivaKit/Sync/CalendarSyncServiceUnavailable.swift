#if !canImport(EventKit)
import Foundation

// Dove non c'è EventKit (Android) il Calendario di sistema non è ancora disponibile: stessa interfaccia di
// `CalendarSyncService`, ma senza accesso. Il Calendario Android (`CalendarContract`) è della fase 3 del piano.

public struct CalendarSourceOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
}

public enum CalendarSyncError: LocalizedError {
    case accessDenied
    case noSource

    public var errorDescription: String? {
        switch self {
        case .accessDenied: "Il Calendario del telefono non è ancora disponibile in questa versione."
        case .noSource: "Nessun account calendario disponibile per creare i calendari Chalk."
        }
    }
}

public actor CalendarSyncService {
    public init() {}

    public nonisolated var hasAccess: Bool { false }
    public nonisolated var accessWasDenied: Bool { false }

    public func requestAccess() async -> Bool { false }
    public func availableSources() -> [CalendarSourceOption] { [] }
    public func removeCalendars() throws {}

    public func sync(_ specs: [CalendarItemSpec], window: DateInterval, options: SyncOptions, sourceID: String?) throws -> SyncReport {
        throw CalendarSyncError.accessDenied
    }
}
#endif
