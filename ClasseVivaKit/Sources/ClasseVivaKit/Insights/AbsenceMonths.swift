import Foundation

public enum AbsenceDayState: Sendable, Hashable {
    case present, absence, exit, delay, future
}

/// Un giorno di scuola nelle statistiche, con gli eventi del registro di quel giorno.
public struct AbsenceDay: Sendable, Hashable, Identifiable {
    public let date: Date
    public let state: AbsenceDayState
    public let events: [Absence]

    public var id: Date { date }
}

public struct AbsenceMonth: Sendable, Hashable, Identifiable {
    public let start: Date
    public let days: [AbsenceDay]

    public var id: Date { start }
    public var absences: Int { count(.absence) }
    public var delays: Int { count(.delay) }
    public var exits: Int { count(.exit) }
    /// Il mese ha almeno un giorno già passato o in corso con dati.
    public var hasStarted: Bool { days.contains { $0.state != .future } }

    private func count(_ kind: Absence.Kind) -> Int {
        days.reduce(0) { total, day in
            total + day.events.filter { event in
                switch kind {
                case .delay: event.kind == .delay || event.kind == .shortDelay
                default: event.kind == kind
                }
            }.count
        }
    }
}

/// Le assenze di un anno scolastico (settembre–agosto), un punto per giorno di scuola: com'è nell'app del registro.
/// Un giorno passato è "di scuola" se ha lezioni firmate o eventi; un giorno futuro se è feriale (non si conoscono le vacanze).
public enum AbsenceMonths {
    public static func months(absences: [Absence], lessons: [Lesson], today: Date,
                              weekdays: [Int] = SchoolDays.defaultWeekdays,
                              calendar: Calendar = CVDate.calendar) -> [AbsenceMonth] {
        let startYear = calendar.component(.month, from: today) >= 9
            ? calendar.component(.year, from: today) : calendar.component(.year, from: today) - 1
        let today = calendar.startOfDay(for: today)
        var eventsByDay: [Date: [Absence]] = [:]
        for event in absences {
            if let date = event.date { eventsByDay[calendar.startOfDay(for: date), default: []].append(event) }
        }
        let lessonDays = Set(lessons.compactMap { $0.evtDate }.compactMap { CVDate.day($0) }.map { calendar.startOfDay(for: $0) })

        return (0..<12).compactMap { offset -> AbsenceMonth? in
            let month = (8 + offset) % 12 + 1 // 9, 10, 11, 12, 1, … 8
            let year = month >= 9 ? startYear : startYear + 1
            guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
                  let range = calendar.range(of: .day, in: .month, for: first) else { return nil }
            let days = range.compactMap { number -> AbsenceDay? in
                guard let date = calendar.date(byAdding: .day, value: number - 1, to: first) else { return nil }
                let events = eventsByDay[date] ?? []
                let hasData = !events.isEmpty || lessonDays.contains(date)
                if date > today || (date == today && !hasData) {
                    guard weekdays.contains(calendar.component(.weekday, from: date)) else { return nil }
                    return AbsenceDay(date: date, state: .future, events: [])
                }
                guard hasData else { return nil }
                return AbsenceDay(date: date, state: state(of: events), events: events)
            }
            return AbsenceMonth(start: first, days: days)
        }
    }

    private static func state(of events: [Absence]) -> AbsenceDayState {
        if events.contains(where: { $0.kind == .absence }) { return .absence }
        if events.contains(where: { $0.kind == .exit }) { return .exit }
        if events.contains(where: { $0.kind == .delay || $0.kind == .shortDelay }) { return .delay }
        return .present
    }
}
