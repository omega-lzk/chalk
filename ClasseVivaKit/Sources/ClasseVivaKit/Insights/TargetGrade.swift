import Foundation

/// Con la media della materia sotto il 6: quanti voti uguali, e quali, servono per arrivare al 6.
public struct TargetGrade: Equatable, Sendable {
    /// Sempre la sufficienza.
    public let target: Int
    /// Il voto richiesto, arrotondato per eccesso al mezzo voto (mai oltre 10).
    public let grade: Double
    /// Il numero minimo di voti uguali, a peso pieno.
    public let count: Int

    public init(target: Int, grade: Double, count: Int) {
        self.target = target
        self.grade = grade
        self.count = count
    }

    /// "Per il 6 serve almeno 7½" · "Per il 6 servono due voti da 8½" · "Per il 6 servono 25 voti da 10".
    public var text: String {
        let whole = Int(grade.rounded(.down))
        let value = "\(whole)" + (grade - Double(whole) >= 0.5 ? "½" : "")
        guard count > 1 else { return "Per il \(target) serve almeno \(value)" }
        let words = ["due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove", "dieci"]
        let number = count <= 10 ? words[count - 2] : "\(count)"
        return "Per il \(target) servono \(number) voti da \(value)"
    }
}

public extension Array where Element == Grade {
    /// Nil se non ci sono voti che fanno media o se la media è già almeno 6.
    var targetGrade: TargetGrade? {
        let w = weightedGrades
        let total = w.weights.reduce(0, +)
        guard total > 0 else { return nil }
        let sum = zip(w.values, w.weights).reduce(0) { $0 + $1.0 * $1.1 }
        let target = 6.0
        guard sum / total + 1e-9 < target else { return nil }
        // Con n voti da x: (sum + n·x·full) / (total + n·full) ≥ 6. Al crescere di n, x scende verso 6.
        for count in 1...1000 {
            let n = Double(count)
            let needed = (target * (total + n * w.full) - sum) / (n * w.full)
            let grade = ((needed * 2) - 1e-9).rounded(.up) / 2
            if grade <= 10 { return TargetGrade(target: Int(target), grade: grade, count: count) }
        }
        return nil
    }
}
