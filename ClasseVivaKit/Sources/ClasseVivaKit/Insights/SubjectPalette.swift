import Foundation

/// Un colore come componenti RGB (0…1), con la variante per il tema chiaro e quella per lo scuro.
/// Il tema scuro è quello principale: le varianti scure sono pensate per leggersi sul nero.
public struct PaletteColor: Sendable {
    public let light: (Double, Double, Double)
    public let dark: (Double, Double, Double)

    public init(light: (Double, Double, Double), dark: (Double, Double, Double)) {
        self.light = light
        self.dark = dark
    }
}

/// Colori delle materie, condivisi da app e widget: stesso nome → stesso colore ovunque.
public enum SubjectPalette {
    /// Tavolozza curata per le materie: tinte distinguibili, sature ma non accese.
    public static let colors: [PaletteColor] = [
        PaletteColor(light: (0.36, 0.42, 0.96), dark: (0.53, 0.60, 1.00)), // indaco
        PaletteColor(light: (0.93, 0.48, 0.16), dark: (1.00, 0.64, 0.36)), // arancio
        PaletteColor(light: (0.13, 0.62, 0.50), dark: (0.30, 0.82, 0.68)), // verde acqua
        PaletteColor(light: (0.86, 0.27, 0.46), dark: (1.00, 0.47, 0.62)), // lampone
        PaletteColor(light: (0.53, 0.36, 0.90), dark: (0.70, 0.56, 1.00)), // viola
        PaletteColor(light: (0.11, 0.56, 0.82), dark: (0.36, 0.74, 1.00)), // azzurro
        PaletteColor(light: (0.76, 0.57, 0.04), dark: (0.96, 0.78, 0.30)), // senape
        PaletteColor(light: (0.36, 0.60, 0.20), dark: (0.58, 0.80, 0.40)), // verde oliva
        PaletteColor(light: (0.78, 0.33, 0.22), dark: (0.98, 0.54, 0.42)), // terracotta
        PaletteColor(light: (0.30, 0.49, 0.60), dark: (0.54, 0.72, 0.84))  // ardesia
    ]

    /// Il colore delle verifiche.
    public static let test = PaletteColor(light: (0.86, 0.24, 0.36), dark: (1.00, 0.47, 0.56))

    /// Posizione nella tavolozza: stesso nome → stessa posizione a ogni avvio (hashValue di Swift è casuale, quindi djb2).
    public static func index(for name: String) -> Int {
        let key = SubjectNames.base(name).lowercased().trimmingCharacters(in: .whitespaces)
        let hash = key.unicodeScalars.reduce(UInt64(5381)) { ($0 &<< 5) &+ $0 &+ UInt64($1.value) }
        return Int(hash % UInt64(colors.count))
    }

    public static func color(for name: String) -> PaletteColor {
        colors[index(for: name)]
    }
}
