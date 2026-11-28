import Foundation

/// Il voto che serve alla prossima verifica per portare la media della materia al primo intero sopra.
public struct TargetGrade: Equatable, Sendable {
    /// Il primo intero strettamente sopra la media vera.
    public let target: Int
    /// Il voto richiesto, arrotondato per eccesso al mezzo voto.
    public let grade: Double
    /// Quanti voti uguali, a peso pieno: 1 o 2.
    public let count: Int

    public init(target: Int, grade: Double, count: Int) {
        self.target = target
        self.grade = grade
        self.count = count
    }

    /// "Per il 6 serve almeno 7½" · "Per il 6 servono due voti da 8".
    public var text: String {
        let whole = Int(grade.rounded(.down))
        let value = "\(whole)" + (grade - Double(whole) >= 0.5 ? "½" : "")
        return count == 1 ? "Per il \(target) serve almeno \(value)" : "Per il \(target) servono due voti da \(value)"
    }
}

public extension Array where Element == Grade {
    /// Nil se non ci sono voti che fanno media, se l'obiettivo supera 10 o se non bastano due 10.
    var targetGrade: TargetGrade? {
        let w = weightedGrades
        let total = w.weights.reduce(0, +)
        guard total > 0 else { return nil }
        let sum = zip(w.values, w.weights).reduce(0) { $0 + $1.0 * $1.1 }
        let target = Int((sum / total + 1e-9).rounded(.down)) + 1
        guard target <= 10 else { return nil }
        for count in 1...2 {
            let n = Double(count)
            let needed = (Double(target) * (total + n * w.full) - sum) / (n * w.full)
            let grade = ((needed * 2) - 1e-9).rounded(.up) / 2
            if grade <= 10 { return TargetGrade(target: target, grade: grade, count: count) }
        }
        return nil
    }
}
