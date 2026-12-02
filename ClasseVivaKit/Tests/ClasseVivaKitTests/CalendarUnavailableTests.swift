#if !canImport(EventKit)
import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Calendario non disponibile")
struct CalendarUnavailableTests {
    @Test func withoutEventKitThereIsNoAccessAndSyncThrows() async {
        let service = CalendarSyncService()
        #expect(service.hasAccess == false)
        #expect(await service.requestAccess() == false)
        #expect(await service.availableSources().isEmpty)
        await #expect(throws: CalendarSyncError.self) {
            try await service.sync([], window: DateInterval(start: .now, duration: 1), options: SyncOptions(), sourceID: nil)
        }
    }
}
#endif
