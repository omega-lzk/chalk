import Foundation

/// La domanda "Esci da scuola durante l'ora di religione?" si fa una sola volta, nell'onboarding.
/// Si ricorda con una chiave propria (`religionAsked`): `ircChoice` non basta, perché l'app può scriverla
/// da sola al primo avvio (valore predefinito "frequento").
public enum ReligionQuestion {
    public static let choiceKey = "ircChoice"
    public static let askedKey = "religionAsked"
    static let migratedKey = "religionAskedMigrated"

    /// Da chiamare a ogni avvio prima che l'app scriva `ircChoice`; agisce solo la prima volta per installazione:
    /// chi ha già la scelta salvata (installazione precedente) è come se avesse già risposto.
    public static func migrate(_ defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: migratedKey) else { return }
        defaults.set(true, forKey: migratedKey)
        if defaults.object(forKey: choiceKey) != nil { defaults.set(true, forKey: askedKey) }
    }

    /// La domanda va mostrata: non è ancora stata fatta.
    public static func needsAsking(_ defaults: UserDefaults = .standard) -> Bool {
        migrate(defaults)
        return !defaults.bool(forKey: askedKey)
    }

    public static func markAsked(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: askedKey)
    }
}
