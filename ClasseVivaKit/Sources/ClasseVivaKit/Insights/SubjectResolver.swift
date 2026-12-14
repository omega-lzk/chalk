import Foundation

/// Nell'agenda ClasseViva la materia manca quasi sempre: c'è solo il docente.
/// La si ricava dall'orario (docente + giorno + ora) e, in mancanza, dalle lezioni firmate.
public struct SubjectResolver: Sendable {
    private let timetable: Timetable?
    /// Cognome docente → materie ClasseViva con le ore firmate.
    private let lessonSubjects: [String: [String: Int]]

    private static let ignored: Set<String> = ["SOSTEGNO", "SUPPLENZA", "EDUCAZIONE CIVICA"]

    /// Parole del testo che indicano una materia precisa quando il docente ne ha più di una.
    private static let keywords: [String: [String]] = [
        "Italiano": ["letteratura", "italiano", "grammatica", "tema", "antologia", "poesia"],
        "Storia": ["storia", "storico", "preistori"],
        "Matematica": ["matematica", "equazion", "disequazion", "parabola", "funzion"],
        "Complementi di matematica": ["complementi"],
        "Informatica": ["informatica", "c++", "java", "python", "programm"],
        "Sistemi e reti": ["sistemi", "reti", "rete "],
        "Telecomunicazioni": ["telecomunicazion"],
        "Inglese": ["inglese", "english"]
    ]

    public init(timetable: Timetable?, lessons: [Lesson]) {
        self.timetable = timetable
        var map: [String: [String: Int]] = [:]
        for lesson in lessons {
            guard let author = lesson.authorName?.uppercased(), let subject = lesson.subjectDesc?.uppercased(),
                  !Self.ignored.contains(subject) else { continue }
            map[author, default: [:]][subject, default: 0] += lesson.evtDuration ?? 1
        }
        lessonSubjects = map
    }

    /// Cognome con iniziale puntata, con apostrofo o composto, contro il nome completo dell'autore.
    static func matches(teacher: String, author: String) -> Bool {
        let key = teacher.uppercased()
            .split(separator: " ")
            .filter { !$0.hasSuffix(".") }
            .joined(separator: " ")
        guard !key.isEmpty else { return false }
        let a = author.uppercased()
        return a == key || a.hasPrefix(key + " ")
    }

    /// Materia (nome leggibile, senza "Lab.") di un'annotazione; nil se non si riesce a capirla.
    public func subject(for event: AgendaEvent) -> String? {
        if let desc = event.subjectDesc?.nonEmpty { return SubjectNames.name(forClasseViva: desc) }
        guard let author = event.authorName else { return nil }

        var candidates: [String: Int] = [:]
        if let timetable {
            let mine = timetable.slots.filter { $0.teachers.contains { Self.matches(teacher: $0, author: author) } }
            // Annotazione con orario: la lezione in corso in quel momento.
            if event.hasTime, let begin = event.begin {
                let cal = CVDate.calendar
                let minutes = cal.component(.hour, from: begin) * 60 + cal.component(.minute, from: begin)
                let weekday = cal.component(.weekday, from: begin)
                if let slot = mine.first(where: { $0.weekday == weekday && minutes >= $0.start && minutes < $0.end }) {
                    return SubjectNames.base(slot.subject)
                }
            }
            for slot in mine { candidates[SubjectNames.base(slot.subject), default: 0] += slot.span }
        }
        if candidates.isEmpty, let fromLessons = lessonSubjects[author.uppercased()] {
            for (subject, hours) in fromLessons { candidates[SubjectNames.name(forClasseViva: subject), default: 0] += hours }
        }
        guard !candidates.isEmpty else { return nil }
        if candidates.count == 1 { return candidates.keys.first }

        // Vince la candidata con la parola chiave più lunga trovata (all'inizio di una parola); a parità più ore, poi il nome.
        let text = event.text.lowercased()
        var best: (subject: String, length: Int)?
        for subject in candidates.keys.sorted() {
            let longest = (Self.keywords[subject] ?? [subject.lowercased()])
                .filter { Self.startsWord($0, in: text) }
                .map(\.count).max()
            guard let longest else { continue }
            if let current = best {
                let hours = candidates[subject] ?? 0, bestHours = candidates[current.subject] ?? 0
                if longest < current.length || (longest == current.length && hours <= bestHours) { continue }
            }
            best = (subject, longest)
        }
        if let best { return best.subject }
        return candidates.max { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }?.key
    }

    /// La parola chiave (una radice, quindi può continuare) inizia all'inizio di una parola del testo.
    private static func startsWord(_ keyword: String, in text: String) -> Bool {
        var start = text.startIndex
        while let range = text.range(of: keyword, range: start..<text.endIndex) {
            if range.lowerBound == text.startIndex { return true }
            let before = text[text.index(before: range.lowerBound)]
            if !before.isLetter && !before.isNumber { return true }
            start = range.upperBound
        }
        return false
    }
}
