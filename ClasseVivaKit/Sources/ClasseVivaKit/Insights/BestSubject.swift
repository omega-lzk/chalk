import Foundation

/// Scelta della "migliore materia" per il riquadro dei Voti.
/// Una materia con un solo voto alto non deve battere una con molti voti buoni: contano solo le materie
/// con almeno `minimumGrades` voti che fanno media. Se nessuna li ha (inizio periodo), si guardano tutte.
public enum BestSubject {
    public static let minimumGrades = 3

    /// Indice, in `gradeLists`, della materia con la media più alta; nil se nessuna ha una media.
    /// A parità di media vince la prima.
    public static func index(in gradeLists: [[Grade]], minimumGrades: Int = BestSubject.minimumGrades) -> Int? {
        let candidates = gradeLists.enumerated().compactMap { offset, grades -> (Int, Double, Int)? in
            guard let average = grades.average else { return nil }
            return (offset, average, grades.filter(\.countsTowardAverage).count)
        }
        let enough = candidates.filter { $0.2 >= minimumGrades }
        let pool = enough.isEmpty ? candidates : enough
        var best: (Int, Double, Int)?
        for candidate in pool where best == nil || candidate.1 > best!.1 { best = candidate }
        return best?.0
    }
}
