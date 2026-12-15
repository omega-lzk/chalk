import Foundation

extension URL {
    /// Link arrivati dal server o da Google: si aprono solo se sono https (mai `tel:`, `file:`, schemi di altre app).
    public var isHTTPS: Bool { scheme?.lowercased() == "https" }
}
