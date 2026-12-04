import Foundation

extension URL {
    /// `URL.applicationSupportDirectory` e `URL.cachesDirectory` mancano nella Foundation di Android: si chiedono al
    /// `FileManager`, che su Apple dà lo stesso risultato.
    static var chalkApplicationSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
    }

    static var chalkCaches: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
    }
}
