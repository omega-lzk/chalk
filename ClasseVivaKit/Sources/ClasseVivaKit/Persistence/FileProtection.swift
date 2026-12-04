import Foundation

extension Data.WritingOptions {
    /// Scrittura atomica; su Apple anche leggibile a telefono bloccato dopo il primo sblocco (serve all'aggiornamento
    /// in background e al widget). Altrove non esiste la protezione dei file: solo scrittura atomica.
    static var atomicProtected: Data.WritingOptions {
        #if canImport(Darwin)
        [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        #else
        [.atomic]
        #endif
    }
}
