import Foundation

/// Un'ora (o più ore consecutive) per il widget.
public struct WidgetLesson: Codable, Sendable, Hashable {
    /// Prima ora del blocco (1 = 1ª ora).
    public let hour: Int
    public let span: Int
    public let subject: String
    /// Minuti dalla mezzanotte, se l'orario della classe è noto.
    public let start: Int?
    public let end: Int?
    /// C'è una verifica di questa materia nel giorno.
    public let hasTest: Bool

    public init(hour: Int, span: Int, subject: String, start: Int?, end: Int?, hasTest: Bool) {
        self.hour = hour
        self.span = span
        self.subject = subject
        self.start = start
        self.end = end
        self.hasTest = hasTest
    }

    /// "1ª" oppure "1ª–2ª".
    public var hoursLabel: String { span > 1 ? "\(hour)ª–\(hour + span - 1)ª" : "\(hour)ª" }
}

/// Una verifica del giorno.
public struct WidgetTest: Codable, Sendable, Hashable {
    public let subject: String?
    public let text: String

    public init(subject: String?, text: String) {
        self.subject = subject
        self.text = text
    }
}

/// Un giorno di scuola: le ore e le verifiche.
public struct WidgetDay: Codable, Sendable, Hashable {
    /// Mezzanotte del giorno.
    public let date: Date
    public let lessons: [WidgetLesson]
    public let tests: [WidgetTest]

    public init(date: Date, lessons: [WidgetLesson], tests: [WidgetTest]) {
        self.date = date
        self.lessons = lessons
        self.tests = tests
    }

    /// Fine dell'ultima ora, in minuti dalla mezzanotte.
    public var lastEnd: Int? { lessons.compactMap(\.end).max() }
}

/// Cosa mostra il widget in un certo momento.
public struct WidgetFocus: Sendable, Hashable {
    /// "Oggi", "Domani" oppure il nome del giorno ("Lunedì").
    public let title: String
    public let isToday: Bool
    public let day: WidgetDay
    /// Le ore da mostrare: oggi da quella in corso, negli altri giorni dalla 1ª.
    public let lessons: [WidgetLesson]
    /// L'ora in corso (prima ora del blocco), se è oggi e c'è lezione.
    public let currentHour: Int?
}

/// I dati del widget Oggi/Domani: li scrive l'app nel contenitore condiviso, li legge l'estensione.
public struct WidgetFeed: Codable, Sendable, Hashable {
    /// Quando l'app ha preparato i dati.
    public let generatedAt: Date
    /// L'ultimo aggiornamento riuscito dal registro.
    public let updatedAt: Date?
    /// Giorni della settimana con scuola (`Calendar`: domenica = 1).
    public let weekdays: [Int]
    /// Oggi (se è giorno di scuola) e i prossimi giorni di scuola, in ordine.
    public let days: [WidgetDay]

    public init(generatedAt: Date, updatedAt: Date?, weekdays: [Int], days: [WidgetDay]) {
        self.generatedAt = generatedAt
        self.updatedAt = updatedAt
        self.weekdays = weekdays
        self.days = days
    }

    /// Fine delle lezioni quando l'orario non dice a che ora finisce l'ultima.
    public static let defaultEndOfDay = 14 * 60

    /// Quanti giorni di scuola dopo oggi.
    public static let upcomingDays = 6

    /// Oggi (se è giorno di scuola) e i prossimi 6 giorni di scuola, con le ore come le mostra la pagina Oggi:
    /// le firme di oggi e l'orario per le ore non ancora firmate; le verifiche dall'agenda.
    public static func build(snapshot: Snapshot, resolver: SubjectResolver, now: Date,
                             calendar: Calendar = CVDate.calendar) -> WidgetFeed {
        let weekdays = SchoolDays.weekdays(fromTimetable: snapshot.timetable?.weekdays ?? [])
        let today = calendar.startOfDay(for: now)

        var dates: [Date] = []
        if SchoolDays.isSchoolDay(today, weekdays: weekdays, calendar: calendar) { dates.append(today) }
        var cursor = today
        for _ in 0..<upcomingDays {
            cursor = SchoolDays.schoolDay(after: cursor, weekdays: weekdays, calendar: calendar)
            dates.append(cursor)
        }

        let wanted = Set(dates)
        var signed: [Date: [Lesson]] = [:]
        for lesson in snapshot.yearLessons where !lesson.isSupport {
            guard let date = lesson.date else { continue }
            let day = calendar.startOfDay(for: date)
            if wanted.contains(day) { signed[day, default: []].append(lesson) }
        }
        var events: [Date: [AgendaEvent]] = [:]
        for event in snapshot.agenda where event.category == .test {
            guard let begin = event.begin else { continue }
            let day = calendar.startOfDay(for: begin)
            if wanted.contains(day) { events[day, default: []].append(event) }
        }

        let days = dates.map { date -> WidgetDay in
            let weekday = calendar.component(.weekday, from: date)
            let planned = snapshot.timetable?.slots(on: weekday) ?? []
            let lessons = DayLessons.build(signed: signed[date] ?? [], planned: planned,
                                           timetable: snapshot.timetable, weekday: weekday)
            let tests = (events[date] ?? []).map { WidgetTest(subject: resolver.subject(for: $0), text: $0.firstLine) }
            let testSubjects = Set(tests.compactMap { $0.subject.map(SubjectNames.base) })
            return WidgetDay(
                date: date,
                lessons: lessons.map {
                    WidgetLesson(hour: $0.hour, span: $0.span, subject: $0.subject, start: $0.start, end: $0.end,
                                 hasTest: testSubjects.contains(SubjectNames.base($0.subject)))
                },
                tests: tests)
        }
        return WidgetFeed(generatedAt: now, updatedAt: snapshot.updatedAt, weekdays: weekdays, days: days)
    }

    /// Nei giorni di scuola, fino alla fine dell'ultima ora: Oggi, dall'ora in corso.
    /// Dopo l'ultima ora e nei giorni senza scuola: il prossimo giorno di scuola, dalla 1ª ora.
    /// nil se i dati non arrivano fino al giorno che servirebbe.
    public func focus(at now: Date, calendar: Calendar = CVDate.calendar) -> WidgetFocus? {
        let today = calendar.startOfDay(for: now)
        let minutes = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)

        if let day = days.first(where: { calendar.isDate($0.date, inSameDayAs: today) }),
           SchoolDays.isSchoolDay(today, weekdays: weekdays, calendar: calendar),
           minutes < (day.lastEnd ?? Self.defaultEndOfDay) {
            let remaining = day.lessons.filter { ($0.end ?? Int.max) > minutes }
            let current = remaining.first { lesson in
                guard let start = lesson.start, let end = lesson.end else { return false }
                return minutes >= start && minutes < end
            }
            return WidgetFocus(title: "Oggi", isToday: true, day: day, lessons: remaining, currentHour: current?.hour)
        }

        guard let next = days.first(where: { calendar.startOfDay(for: $0.date) > today }) else { return nil }
        return WidgetFocus(title: Self.title(for: next.date, now: now, calendar: calendar), isToday: false,
                           day: next, lessons: next.lessons, currentHour: nil)
    }

    /// "Domani", oppure il nome del giorno ("Lunedì").
    static func title(for date: Date, now: Date, calendar: Calendar) -> String {
        let today = calendar.startOfDay(for: now)
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "Domani"
        }
        let names = ["Domenica", "Lunedì", "Martedì", "Mercoledì", "Giovedì", "Venerdì", "Sabato"]
        return names[(calendar.component(.weekday, from: date) - 1) % 7]
    }

    /// I momenti in cui il widget cambia: inizio e fine di ogni ora di oggi e domani, e le mezzanotti.
    /// Sempre almeno una data futura (la prossima mezzanotte).
    public func timelineDates(after now: Date, calendar: Calendar = CVDate.calendar) -> [Date] {
        let today = calendar.startOfDay(for: now)
        guard let limit = calendar.date(byAdding: .day, value: 2, to: today) else { return [] }
        var dates: Set<Date> = []
        for offset in 1...2 {
            if let midnight = calendar.date(byAdding: .day, value: offset, to: today) { dates.insert(midnight) }
        }
        for day in days where day.date >= today && day.date < limit {
            for lesson in day.lessons {
                for minute in [lesson.start, lesson.end].compactMap({ $0 }) {
                    if let date = calendar.date(byAdding: .minute, value: minute, to: day.date) { dates.insert(date) }
                }
            }
            // Anche senza orari delle ore: oggi il widget passa a "Domani" a fine giornata (vedi `focus`).
            if calendar.isDate(day.date, inSameDayAs: today),
               let end = calendar.date(byAdding: .minute, value: day.lastEnd ?? Self.defaultEndOfDay, to: today) {
                dates.insert(end)
            }
        }
        return dates.filter { $0 > now }.sorted()
    }

    /// Dati più vecchi di 2 giorni: il widget lo segnala con un'icona discreta.
    public func isStale(at now: Date) -> Bool {
        now.timeIntervalSince(updatedAt ?? generatedAt) > 2 * 24 * 3600
    }
}

/// Prepara e salva i dati del widget fuori dal thread principale, una scrittura alla volta.
public actor WidgetFeedWriter {
    public init() {}

    public func save(_ snapshot: Snapshot, now: Date = .now) {
        let resolver = SubjectResolver(timetable: snapshot.timetable, lessons: snapshot.yearLessons)
        WidgetFeedStore.save(WidgetFeed.build(snapshot: snapshot, resolver: resolver, now: now))
    }

    public func clear() {
        WidgetFeedStore.clear()
    }
}
