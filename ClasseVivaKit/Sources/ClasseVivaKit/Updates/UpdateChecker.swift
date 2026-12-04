import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Una versione pubblicata fra le release di GitHub del repository.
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
    /// L'ultima release del repository (le bozze e le pre-release non contano).
    public static let releaseURL = URL(string: "https://api.github.com/repos/omega-lzk/chalk/releases/latest")!
    public static let interval: TimeInterval = 24 * 60 * 60

    /// Il pezzo della release che serve. Il tag è `b<numero di build>` (come lo crea `ipa.yml`).
    struct Release: Decodable {
        struct Asset: Decodable {
            var name: String
            var browserDownloadURL: URL

            enum CodingKeys: String, CodingKey { case name, browserDownloadURL = "browser_download_url" }
        }

        var tagName: String
        var name: String?
        var body: String?
        var publishedAt: String?
        var htmlURL: URL
        var assets: [Asset]?

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name", name, body, publishedAt = "published_at", htmlURL = "html_url", assets
        }
    }

    /// L'ultima versione pubblicata, dalla risposta di `releases/latest`. Il numero di build è nel tag ("b58");
    /// la versione ("0.1.0") è la prima nel titolo della release; il link è quello dell'IPA, o della pagina della release.
    /// `assetSuffix`: il file della release che serve (".ipa" per iPhone e iPad, ".apk" per Android).
    public static func latest(in data: Data, assetSuffix: String = ".ipa") throws -> AvailableUpdate? {
        let release = try JSONDecoder().decode(Release.self, from: data)
        let tag = release.tagName.trimmingCharacters(in: .whitespaces)
        guard let build = Int(tag.drop { !$0.isNumber }) else { return nil }
        let version = release.name?.firstMatch(of: #/\d+(?:\.\d+)+/#).map { String($0.output) } ?? "\(build)"
        let notes = release.body?.trimmingCharacters(in: .whitespacesAndNewlines)
        let file = release.assets?.first { $0.name.lowercased().hasSuffix(assetSuffix.lowercased()) }?.browserDownloadURL
        return AvailableUpdate(version: version, build: build, notes: notes?.isEmpty == true ? nil : notes,
                               date: release.publishedAt.map { String($0.prefix(10)) },
                               downloadURL: file ?? release.htmlURL)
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

    /// Chiede a GitHub l'ultima release (senza cache). Senza release (404) o con altri errori: nessun aggiornamento.
    /// Il file da cercare nella release: l'APK su Android, l'IPA altrove.
    public static var platformAssetSuffix: String {
        #if os(Android)
        ".apk"
        #else
        ".ipa"
        #endif
    }

    public static func fetchLatest(session: URLSession = .shared, assetSuffix: String = platformAssetSuffix) async throws -> AvailableUpdate? {
        var request = URLRequest(url: releaseURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Chalk", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try latest(in: data, assetSuffix: assetSuffix)
    }
}
