import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Una versione pubblicata nel `source.json` del repository pubblico (formato SideStore/AltStore).
public struct AvailableUpdate: Codable, Sendable, Equatable {
    public var version: String
    public var build: Int
    public var notes: String?
    public var date: String?
    public var downloadURL: URL

    public init(version: String, build: Int, notes: String?, date: String?, downloadURL: URL) {
        self.version = version
        self.build = build
        self.notes = notes
        self.date = date
        self.downloadURL = downloadURL
    }
}

/// Controlla se c'è una versione più recente: al massimo una volta ogni 24 ore, gli errori si ignorano.
public enum UpdateChecker {
    public static let sourceURL = URL(string: "https://raw.githubusercontent.com/omega-lzk/classeviva-app/main/source.json")!
    public static let interval: TimeInterval = 24 * 60 * 60

    /// Il pezzo di `source.json` che serve: le versioni della prima app, dalla più recente.
    struct Source: Decodable {
        struct App: Decodable {
            var versions: [Version]?
        }

        struct Version: Decodable {
            var version: String
            var buildVersion: String?
            var date: String?
            var localizedDescription: String?
            var downloadURL: URL
        }

        var apps: [App]
    }

    /// L'ultima versione pubblicata. Si prende la prima app della fonte senza guardare il bundle ID,
    /// perché SideStore e AltStore cambiano quello dell'app installata.
    public static func latest(in data: Data) throws -> AvailableUpdate? {
        let source = try JSONDecoder().decode(Source.self, from: data)
        guard let first = source.apps.first?.versions?.first,
              let build = first.buildVersion.flatMap({ Int($0.trimmingCharacters(in: .whitespaces)) }) else { return nil }
        let notes = first.localizedDescription?.trimmingCharacters(in: .whitespacesAndNewlines)
        return AvailableUpdate(version: first.version, build: build, notes: notes?.isEmpty == true ? nil : notes,
                               date: first.date, downloadURL: first.downloadURL)
    }

    /// L'aggiornamento da mostrare: solo se più recente della build installata e non ignorato.
    public static func update(_ latest: AvailableUpdate?, currentBuild: Int?, ignoredBuild: Int?) -> AvailableUpdate? {
        guard let latest, let currentBuild, latest.build > currentBuild else { return nil }
        if let ignoredBuild, latest.build <= ignoredBuild { return nil }
        return latest
    }

    public static func isDue(lastCheck: Date?, now: Date = .now) -> Bool {
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= interval || now < lastCheck
    }

    /// Scarica `source.json` (senza cache: raw.githubusercontent.com la tiene per qualche minuto comunque).
    public static func fetchLatest(session: URLSession = .shared) async throws -> AvailableUpdate? {
        var request = URLRequest(url: sourceURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try latest(in: data)
    }
}
