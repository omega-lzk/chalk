import Foundation
import Testing
@testable import ClasseVivaKit

@Suite("Cartelle dell'app")
struct AppDirectoriesTests {
    #if canImport(Darwin)
    /// Su Apple le cartelle devono restare quelle di prima (dove sono già salvati snapshot e cache degli utenti).
    @Test func helpersMatchTheFoundationDirectories() {
        #expect(URL.chalkApplicationSupport == URL.applicationSupportDirectory)
        #expect(URL.chalkCaches == URL.cachesDirectory)
    }
    #endif

    @Test func helpersGiveAbsoluteFileURLs() {
        #expect(URL.chalkApplicationSupport.isFileURL)
        #expect(URL.chalkCaches.isFileURL)
        #expect(URL.chalkApplicationSupport.path.hasPrefix("/"))
    }
}
