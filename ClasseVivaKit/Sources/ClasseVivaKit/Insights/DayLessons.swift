import Foundation

/// Un'ora (o più ore consecutive) di lezione di un giorno, per l'Agenda: firmata nel registro oppure,
/// nei giorni che devono ancora venire, prevista dall'orario.
public struct DayLesson: Sendable, Hashable, Identifiable {
    /// Prima ora del blocco (1 = 1ª ora).
    public let hour: Int
    /// Quante ore consecutive.
    public let span: Int
    public let subject: String
    /// "Doca Alfa"; più docenti in compresenza.
    public let teachers: [String]
    /// Argomenti scritti dai docenti nel registro, senza doppioni.
    public let topics: [String]
    /// Tipo di lezione quando non è una lezione normale: "Laboratorio", "Compresenza", "Sostegno"…
    public let kind: String?
    /// Prevista dall'orario, non ancora firmata.
    public let isPlanned: Bool
    /// Minuti dalla mezzanotte, se l'orario della classe è noto.
    public let start: Int?
    public let end: Int?

    public var id: String { "\(hour)-\(subject)-\(isPlanned)" }

    /// "1ª" oppure "1ª–2ª".
    public var hoursLabel: String { span > 1 ? "\(hour)ª–\(hour + span - 1)ª" : "\(hour)ª" }

    public init(hour: Int, span: Int, subject: String, teachers: [String], topics: [String], kind: String?,
                isPlanned: Bool, start: Int?, end: Int?) {
        self.hour = hour
        self.span = span
        self.subject = subject
        self.teachers = teachers
        self.topics = topics
        self.kind = kind
        self.isPlanned = isPlanned
        self.start = start
        self.end = end
    }
}

public enum DayLessons {
    /// Le ore di un giorno, in ordine.
    /// - Le firme della stessa ora e materia (docente + compresenza) diventano una riga con più docenti.
    /// - Ore consecutive della stessa materia con gli stessi docenti diventano un blocco ("1ª–2ª").
    /// - `planned` (l'orario di quel giorno) riempie le ore che non hanno firme: si passa solo per oggi
    ///   e per i giorni futuri, così un giorno passato senza firme resta vuoto (gita, sciopero…).
    public static func build(signed: [Lesson], planned: [TimetableSlot] = [], timetable: Timetable? = nil,
                             weekday: Int? = nil) -> [DayLesson] {
        // 1. Una voce per ora: le firme della stessa ora e materia si uniscono.
        struct Hour { var hour: Int; var subject: String; var teachers: [String]; var topics: [String]; var kind: String? }
        var hours: [Hour] = []
        for lesson in signed.sorted(by: { ($0.evtHPos ?? 0, $0.evtId) < ($1.evtHPos ?? 0, $1.evtId) }) {
            guard let first = lesson.evtHPos else { continue }
            let teacher = lesson.authorName?.nonEmpty?.localizedCapitalized
            let topic = lesson.lessonArg?.nonEmpty
            let kind = lesson.lessonType?.nonEmpty.flatMap { $0.localizedCaseInsensitiveCompare("Lezione") == .orderedSame ? nil : $0.capitalizedFirstLetter }
            for hour in first..<(first + max(lesson.evtDuration ?? 1, 1)) {
                if let index = hours.firstIndex(where: { $0.hour == hour && $0.subject == lesson.subject }) {
                    if let teacher, !hours[index].teachers.contains(teacher) { hours[index].teachers.append(teacher) }
                    if let topic, !hours[index].topics.contains(topic) { hours[index].topics.append(topic) }
                    if hours[index].kind == nil { hours[index].kind = kind }
                } else {
                    hours.append(Hour(hour: hour, subject: lesson.subject, teachers: teacher.map { [$0] } ?? [],
                                      topics: topic.map { [$0] } ?? [], kind: kind))
                }
            }
        }
        hours.sort { ($0.hour, $0.subject) < ($1.hour, $1.subject) }

        // 2. Ore consecutive uguali in un blocco.
        var blocks: [DayLesson] = []
        for hour in hours {
            if let last = blocks.last, !last.isPlanned, last.hour + last.span == hour.hour, last.subject == hour.subject,
               Set(last.teachers) == Set(hour.teachers), last.kind == hour.kind,
               // Uno stesso argomento su due ore resta un blocco; argomenti diversi restano separati.
               hour.topics.isEmpty || last.topics.isEmpty || last.topics == hour.topics {
                blocks[blocks.count - 1] = DayLesson(
                    hour: last.hour, span: last.span + 1, subject: last.subject, teachers: last.teachers,
                    topics: last.topics.isEmpty ? hour.topics : last.topics, kind: last.kind, isPlanned: false,
                    start: last.start, end: times(hour: hour.hour, timetable: timetable, weekday: weekday)?.end ?? last.end)
            } else {
                let time = times(hour: hour.hour, timetable: timetable, weekday: weekday)
                blocks.append(DayLesson(hour: hour.hour, span: 1, subject: hour.subject, teachers: hour.teachers,
                                        topics: hour.topics, kind: hour.kind, isPlanned: false,
                                        start: time?.start, end: time?.end))
            }
        }

        // 3. Le ore previste dall'orario che non hanno firme.
        let signedHours = Set(hours.map(\.hour))
        for slot in planned.sorted(by: { $0.hour < $1.hour }) {
            let free = (slot.hour..<(slot.hour + max(slot.span, 1))).filter { !signedHours.contains($0) }
            let duration = (slot.end - slot.start) / max(slot.span, 1)
            // Le ore libere in tratti consecutivi: un blocco di tre ore con la centrale firmata (es. supplenza)
            // dà due righe grigie, 1ª e 3ª, non un blocco unico che coprirebbe anche la 2ª.
            var runs: [(first: Int, length: Int)] = []
            for hour in free {
                if let last = runs.last, last.first + last.length == hour {
                    runs[runs.count - 1].length += 1
                } else {
                    runs.append((hour, 1))
                }
            }
            for run in runs {
                let start = slot.start + (run.first - slot.hour) * duration
                blocks.append(DayLesson(hour: run.first, span: run.length, subject: slot.subject,
                                        teachers: slot.teachers.map(\.localizedCapitalized), topics: [],
                                        kind: nil, isPlanned: true,
                                        start: start, end: start + run.length * duration))
            }
        }
        return blocks.sorted { ($0.hour, $0.isPlanned ? 1 : 0) < ($1.hour, $1.isPlanned ? 1 : 0) }
    }

    /// Inizio e fine di un'ora secondo l'orario: dello stesso giorno se c'è, altrimenti di un giorno qualsiasi.
    static func times(hour: Int, timetable: Timetable?, weekday: Int?) -> (start: Int, end: Int)? {
        guard let timetable else { return nil }
        func covering(_ slots: [TimetableSlot]) -> (start: Int, end: Int)? {
            guard let slot = slots.first(where: { hour >= $0.hour && hour < $0.hour + max($0.span, 1) }) else { return nil }
            let duration = (slot.end - slot.start) / max(slot.span, 1)
            let start = slot.start + (hour - slot.hour) * duration
            return (start, start + duration)
        }
        if let weekday, let found = covering(timetable.slots(on: weekday)) { return found }
        return covering(timetable.slots)
    }
}

// MARK: - Voti

public enum GradeRounding {
    /// Troncata (non arrotondata) al primo decimale, solo per mostrarla: 4,75 → 4,7; 5,96 → 5,9.
    public static func truncatedToTenth(_ value: Double) -> Double {
        ((value * 10) + 1e-9).rounded(.down) / 10
    }

    /// Solo per l'anello su Mac.
    /// Al mezzo voto, senza più e meno: prima al decimo, poi al mezzo voto superiore.
    /// 5,45 → 5,5 → 5,5; 5,55 → 5,6 → 6; 5,04 → 5,0 → 5; 5,2 → 5,5.
    public static func halfStep(_ value: Double) -> Double {
        let tenths = ((value * 10) + 1e-9).rounded(.toNearestOrAwayFromZero) / 10
        return ((tenths * 2) - 1e-9).rounded(.up) / 2
    }
}

extension String {
    var capitalizedFirstLetter: String { prefix(1).uppercased() + dropFirst() }
}
