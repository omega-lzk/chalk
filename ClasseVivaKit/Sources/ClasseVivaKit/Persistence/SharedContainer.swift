import Foundation

/// Il contenitore condiviso tra app e widget (App Group).
/// Chi installa l'IPA con SideStore, AltStore o Sideloadly si ritrova un gruppo con un nome diverso
/// (es. `group.me.massimojanconte.chalk.ABCDE12345`): il nome si cerca quindi a runtime.
public enum SharedContainer {
    public static let defaultGroup = "group.me.massimojanconte.chalk"

    /// I gruppi possibili, in ordine:
    /// 1. `ALTAppGroups` nell'Info.plist (lo scrivono SideStore e AltStore), il primo che inizia per `group.me.massimojanconte.chalk`;
    /// 2. i gruppi negli entitlements del profilo di provisioning incluso nell'app;
    /// 3. `group.me.massimojanconte.chalk`.
    static func candidates(infoDictionary: [String: Any]?, provisioningProfile: Data?) -> [String] {
        var result: [String] = []
        if let groups = infoDictionary?["ALTAppGroups"] as? [String],
           let group = groups.first(where: { $0.hasPrefix(defaultGroup) }) {
            result.append(group)
        }
        if let provisioningProfile {
            for group in appGroups(inProvisioningProfile: provisioningProfile)
            where group.hasPrefix(defaultGroup) && !result.contains(group) {
                result.append(group)
            }
        }
        if !result.contains(defaultGroup) { result.append(defaultGroup) }
        return result
    }

    /// I gruppi in `com.apple.security.application-groups` di un `embedded.mobileprovision`:
    /// un plist XML dentro una firma CMS, che si ritaglia senza decodificare la firma.
    static func appGroups(inProvisioningProfile data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return [] }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }

    /// Il primo gruppo a cui l'app ha davvero accesso, con la sua cartella. nil senza gruppo (es. sul Mac).
    public static func resolve(bundle: Bundle = .main) -> (group: String, url: URL)? {
        let profile = bundle.url(forResource: "embedded", withExtension: "mobileprovision").flatMap { try? Data(contentsOf: $0) }
        for group in candidates(infoDictionary: bundle.infoDictionary, provisioningProfile: profile) {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
                return (group, url)
            }
        }
        return nil
    }

    /// La cartella del contenitore condiviso, cercata una volta sola.
    public static let url: URL? = resolve()?.url
}

/// `widget.json` nel contenitore condiviso. Senza gruppo non fa niente.
public enum WidgetFeedStore {
    static var url: URL? { SharedContainer.url?.appending(path: "widget.json") }

    public static func load() -> WidgetFeed? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetFeed.self, from: data)
    }

    public static func save(_ feed: WidgetFeed) {
        guard let url, let data = try? JSONEncoder().encode(feed) else { return }
        // Il widget legge anche a telefono bloccato: protezione fino al primo sblocco, non completa.
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    public static func clear() {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
