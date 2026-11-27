import Foundation

/// I tre bottoni del menu che appare tirando giù la pagina Oggi.
public enum PullMenuItem: Sendable, Hashable {
    case reloadLeft, switchDay, reloadRight
}

/// Decide quale bottone del menu a tendina è evidenziato, da quanto si tira la pagina e da dove sta il dito.
public struct PullMenuTracker: Sendable, Equatable {
    /// Punti di trascinamento oltre la cima perché il menu si attivi.
    public static let armThreshold: Double = 72
    /// Spostamento orizzontale dal punto di partenza per passare a un bottone laterale.
    public static let sideThreshold: Double = 60

    public private(set) var pull: Double = 0
    public private(set) var horizontalOffset: Double = 0
    /// Il trascinamento è iniziato con la pagina ancora tirata (rimbalzo dopo un rilascio): si ignora.
    public private(set) var isIgnored = false

    public init() {}

    /// Inizio di un trascinamento: se la pagina non è ancora tornata in cima, il menu resta spento fino al rilascio.
    public mutating func begin(pull: Double) {
        self = PullMenuTracker()
        isIgnored = pull > 1
    }

    /// - Parameters:
    ///   - pull: quanto la pagina è tirata oltre la cima (≥ 0).
    ///   - horizontalOffset: x attuale del dito meno x di partenza.
    public mutating func update(pull: Double, horizontalOffset: Double) {
        self.pull = max(0, pull)
        self.horizontalOffset = horizontalOffset
    }

    public var isArmed: Bool { !isIgnored && pull >= Self.armThreshold }

    public var highlighted: PullMenuItem? {
        guard isArmed else { return nil }
        if horizontalOffset <= -Self.sideThreshold { return .reloadLeft }
        if horizontalOffset >= Self.sideThreshold { return .reloadRight }
        return .switchDay
    }

    /// Il bottone scelto al rilascio (nil se il menu non era attivo); lo stato si azzera.
    public mutating func release() -> PullMenuItem? {
        let item = highlighted
        self = PullMenuTracker()
        return item
    }
}
