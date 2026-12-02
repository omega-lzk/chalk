import Foundation

/// I voti per giorno, per l'Agenda e per Oggi.
public enum GradeDays {
    /// Giorno (mezzanotte, ora italiana) → i voti presi quel giorno, in ordine di registrazione.
    /// Gli annullati e quelli senza data non compaiono. Religione e simili si tolgono prima, a monte.
    public static func group(_ grades: [Grade], calendar: Calendar = CVDate.calendar) -> [Date: [Grade]] {
        Dictionary(grouping: grades.filter { $0.canceled != true && $0.date != nil }) { calendar.startOfDay(for: $0.date!) }
            .mapValues { $0.sorted { $0.evtId < $1.evtId } }
    }
}
