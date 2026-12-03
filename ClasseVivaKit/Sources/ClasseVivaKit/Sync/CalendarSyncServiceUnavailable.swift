#if !canImport(EventKit)
import Foundation

// Stessa interfaccia di `CalendarSyncService` (EventKit) per i sistemi senza EventKit.

public struct CalendarSourceOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
}

public enum CalendarSyncError: LocalizedError {
    case accessDenied
    case noSource

    public var errorDescription: String? {
        switch self {
        case .accessDenied: "Chalk non ha il permesso di usare il Calendario. Concedilo dalle impostazioni del telefono, in Autorizzazioni."
        case .noSource: "Nessun account calendario disponibile per creare i calendari Chalk."
        }
    }
}

/// Dove non c'è EventKit il calendario lo fornisce l'app con `CalendarBackendRegistry.current` (Android: CalendarContract);
/// finché non c'è, il Calendario non è disponibile.
public enum CalendarBackendRegistry {
    nonisolated(unsafe) public static var current: CalendarBackend?
}

public actor CalendarSyncService {
    public init() {}

    private nonisolated var backend: CalendarBackend? { CalendarBackendRegistry.current }

    public nonisolated var hasAccess: Bool { backend?.hasAccess ?? false }
    public nonisolated var accessWasDenied: Bool { backend?.accessWasDenied ?? false }

    public func requestAccess() async -> Bool { await backend?.requestAccess() ?? false }
    /// Su Android i calendari Chalk sono locali al telefono: non si sceglie nessun account.
    public func availableSources() -> [CalendarSourceOption] { [] }

    public func removeCalendars() throws {
        guard let backend else { return }
        try CalendarSyncEngine(backend: backend).removeCalendars()
    }

    public func sync(_ specs: [CalendarItemSpec], window: DateInterval, options: SyncOptions, sourceID: String?) throws -> SyncReport {
        guard let backend else { throw CalendarSyncError.accessDenied }
        return try CalendarSyncEngine(backend: backend).sync(specs, window: window, options: options)
    }
}
#endif
