import Foundation

/// Tutto ciò che identifica il client presso Spaggiari sta qui.
/// Se l'API smette di rispondere (400/403 al login), è il primo posto da aggiornare.
public enum APIConstants {
    public static let baseURL = URL(string: "https://web.spaggiari.eu/rest/v1/")!
    public static let userAgent = "CVVS/std/4.2.3 Android/12"
    public static let devApiKey = "Tg1NWEwNGIgIC0K"

    /// Il token dura ~90 minuti; lo rinnoviamo con un po' di margine.
    public static let tokenRefreshMargin: TimeInterval = 120
}
