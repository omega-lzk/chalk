#if os(iOS) || os(Android)
import ClasseVivaKit
import Foundation
import Observation
#if canImport(SkipFuse)
import SkipFuse
#endif

/// Versione nuova pubblicata nel repository pubblico: si controlla all'apertura e al ritorno nell'app,
/// al massimo una volta ogni 24 ore. Gli errori si ignorano.
@MainActor
@Observable
final class UpdateModel {
    private(set) var available: AvailableUpdate?

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var isChecking = false

    private enum Key {
        static let lastCheck = "updateLastCheck"
        static let latest = "updateLatest"
        static let ignoredBuild = "updateIgnoredBuild"
    }

    /// "Versione 0.1.0 (57)"
    static var versionText: String {
        let info = DiagnosticReport.AppInfo(info: Bundle.main.infoDictionary)
        return "Versione \(info.version) (\(info.build))"
    }

    private static var currentBuild: Int? {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String).flatMap { Int($0) }
    }

    init() {
        // L'ultima versione vista resta anche senza rete.
        if let data = defaults.data(forKey: Key.latest) {
            apply(try? JSONDecoder().decode(AvailableUpdate.self, from: data))
        }
    }

    func checkIfDue(now: Date = .now) async {
        guard !isChecking, UpdateChecker.isDue(lastCheck: defaults.object(forKey: Key.lastCheck) as? Date, now: now) else { return }
        isChecking = true
        defer { isChecking = false }
        do {
            let latest = try await UpdateChecker.fetchLatest()
            defaults.set(now, forKey: Key.lastCheck)
            if let latest, let data = try? JSONEncoder().encode(latest) {
                defaults.set(data, forKey: Key.latest)
            } else {
                defaults.removeObject(forKey: Key.latest)
            }
            apply(latest)
        } catch {
            Log.write(.app, .info, "controllo della versione non riuscito: \(error.localizedDescription)")
        }
    }

    func ignoreAvailable() {
        guard let available else { return }
        defaults.set(available.build, forKey: Key.ignoredBuild)
        self.available = nil
    }

    private func apply(_ latest: AvailableUpdate?) {
        let ignored = defaults.object(forKey: Key.ignoredBuild) as? Int
        available = UpdateChecker.update(latest, currentBuild: Self.currentBuild, ignoredBuild: ignored)
    }
}
#endif
