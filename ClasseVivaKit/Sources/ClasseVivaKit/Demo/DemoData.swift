import Foundation

/// Dati d'esempio per la modalità demo, le anteprime di Xcode e gli screenshot della CI.
/// Tutto inventato (studente, docenti, voti): nessun dato reale finisce nel repository.
/// Le date sono relative a `now`, così l'app sembra sempre "viva".
public enum DemoData {
    public static let className = "4C INFORMATICA"

    /// `full`: volumi da anno scolastico vero (agenda fino a giugno, mesi di lezioni, tante circolari),
    /// per l'autotest della CI che cerca i blocchi dell'interfaccia.
    public static func snapshot(now: Date = .now, full: Bool = false) -> Snapshot {
        let json: [String: Any] = [
            "studentName": "Giulia Esempio",
            "card": ["firstName": "GIULIA", "lastName": "ESEMPIO", "schName": "Istituto Tecnico", "schDedication": "Demo"],
            "agenda": agenda(now: now, full: full),
            "grades": grades(now: now),
            "absences": absences(now: now),
            "yearLessons": lessons(now: now, full: full),
            "notices": notices(now: now, full: full),
            "periods": periods(now: now),
            "notes": notes(now: now),
            "documents": [["hash": "demo-pagella-1", "desc": "Pagella 1° quadrimestre"]],
            "schoolReports": [["desc": "Esito scrutinio finale (anno precedente)", "viewLink": "https://web.spaggiari.eu/"]],
            "timetable": timetable
        ]
        let data = try! JSONSerialization.data(withJSONObject: json)
        var snapshot = try! JSONDecoder().decode(Snapshot.self, from: data)
        snapshot.classroom = classroom(now: now)
        snapshot.classroomUpdatedAt = now
        snapshot.updatedAt = now
        return snapshot
    }

    // MARK: Orario (32 ore)

    private struct Teacher {
        static let italiano = "ROSSI MARIA"
        static let matematica = "BIANCHI LUCA"
        static let informatica = "VERDI ANNA"
        static let sistemi = "NERI PAOLO"
        static let tpsit = "GALLI SARA"
        static let telecom = "COSTA MARCO"
        static let inglese = "FONTANA ELENA"
        static let motorie = "RICCI GIORGIO"
        static let religione = "MORETTI LUIGI"
        static let labInfo = "SARTORI DAVIDE"
    }

    /// weekday → (sigla, ore, docenti, aula)
    private static let week: [Int: [(String, Int, [String], String)]] = [
        2: [("ITA", 2, [Teacher.italiano], "A12"), ("MAT", 1, [Teacher.matematica], "A12"),
            ("INF", 2, [Teacher.informatica], "A12"), ("ING", 1, [Teacher.inglese], "A12")],
        3: [("SISRETI", 2, [Teacher.sistemi], "A12"), ("TPSIT", 2, [Teacher.tpsit], "A12"),
            ("MAT", 1, [Teacher.matematica], "A12"), ("STO", 1, [Teacher.italiano], "A12"),
            ("REL", 1, [Teacher.religione], "A12")],
        4: [("L.INF", 2, [Teacher.informatica, Teacher.labInfo], "LAB3"), ("TELECOM", 2, [Teacher.telecom], "A12"),
            ("ITA", 1, [Teacher.italiano], "A12"), ("ING", 1, [Teacher.inglese], "A12")],
        5: [("MAT", 2, [Teacher.matematica], "A12"), ("Sc.Mot.", 2, [Teacher.motorie], "PAL"),
            ("L.SIS.RETI", 2, [Teacher.sistemi, Teacher.labInfo], "LAB1"), ("STO", 1, [Teacher.italiano], "A12")],
        6: [("L.TPSIT", 2, [Teacher.tpsit, Teacher.labInfo], "LAB2"), ("ING", 1, [Teacher.inglese], "A12"),
            ("ITA", 1, [Teacher.italiano], "A12"), ("INF", 1, [Teacher.informatica], "A12"),
            ("TELECOM", 1, [Teacher.telecom], "A12")]
    ]

    private static func hourStart(_ hour: Int) -> Int { 8 * 60 + 10 + (hour - 1) * 60 }

    private static var timetable: [String: Any] {
        var slots: [[String: Any]] = []
        for (weekday, lessons) in week {
            var hour = 1
            for (code, span, teachers, room) in lessons {
                slots.append(["weekday": weekday, "hour": hour, "span": span, "code": code, "teachers": teachers,
                              "room": room, "start": hourStart(hour), "end": hourStart(hour + span)])
                hour += span
            }
        }
        return ["className": "4C", "title": "Orario dal 15 settembre", "slots": slots]
    }

    // MARK: Date

    private static let cal = CVDate.calendar

    private static func day(_ offset: Int, from now: Date) -> Date {
        cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now))!
    }

    private static func dayString(_ date: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    private static func dateTime(_ date: Date, minutes: Int = 0) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        let offset = CVDate.timeZone.secondsFromGMT(for: date) / 3600
        return String(format: "%04d-%02d-%02dT%02d:%02d:00+%02d:00", c.year!, c.month!, c.day!, minutes / 60, minutes % 60, offset)
    }

    private static func isSchoolDay(_ date: Date) -> Bool { (2...6).contains(cal.component(.weekday, from: date)) }

    /// I giorni di scuola da `from` a `to` (compresi), rispetto a oggi.
    private static func schoolDays(_ from: Int, _ to: Int, now: Date) -> [Date] {
        (from...to).map { day($0, from: now) }.filter(isSchoolDay)
    }

    // MARK: Agenda

    private static let annotations: [(String, String, Bool)] = [
        (Teacher.matematica, "Verifica scritta: equazioni e disequazioni esponenziali e logaritmiche", false),
        (Teacher.informatica, "Es 3, 4, 5 pag 212: query SQL con JOIN e GROUP BY", false),
        (Teacher.italiano, "Leggere il capitolo 8 dei Promessi sposi e scrivere un riassunto di una pagina", false),
        (Teacher.inglese, "Interrogazione programmata: unit 4 (present perfect vs past simple)", false),
        (Teacher.sistemi, "Portare il quaderno di laboratorio e il cavo di rete", true),
        (Teacher.tpsit, "Consegna del progetto: client/server con socket TCP", false),
        (Teacher.italiano, "Storia: studiare da pag 140 a pag 156 (Restaurazione e moti del 1820-21)", false),
        (Teacher.telecom, "Test pratico sull'oscilloscopio", true),
        (Teacher.religione, "Uscita didattica: incontro con l'associazione di volontariato in aula magna", true),
        (Teacher.matematica, "Es 12-18 pag 88 sulle funzioni logaritmiche", false),
        (Teacher.motorie, "Portare le scarpe da ginnastica: test di resistenza", false),
        (Teacher.informatica, "Studiare le forme normali (1NF, 2NF, 3NF)", false)
    ]

    private static func agenda(now: Date, full: Bool = false) -> [[String: Any]] {
        var events: [[String: Any]] = []
        var id = 900_000
        for (index, date) in (full ? schoolDays(-30, 220, now: now) : schoolDays(-14, 28, now: now)).enumerated() {
            // Uno o due eventi al giorno, qualche giorno libero.
            let picks = index % 4 == 3 ? [] : index % 3 == 0 ? [index, index + 5] : [index]
            for pick in picks {
                let (teacher, text, timed) = annotations[pick % annotations.count]
                id += 1
                let start = timed ? hourStart(3) : 0
                events.append([
                    "evtId": id, "evtCode": "AGNT",
                    "evtDatetimeBegin": dateTime(date, minutes: start),
                    "evtDatetimeEnd": dateTime(date, minutes: timed ? start + 60 : 23 * 60 + 59),
                    "isFullDay": !timed, "notes": text, "authorName": teacher, "classDesc": className
                ])
            }
        }
        return events
    }

    // MARK: Voti

    private static let gradeRows: [(String, [(Double, String, String)])] = [
        ("MATEMATICA", [(7.5, "7½", "Scritto"), (6.25, "6+", "Orale"), (8, "8", "Scritto"), (5.5, "5½", "Scritto")]),
        ("INFORMATICA", [(8.5, "8½", "Pratico"), (9, "9", "Scritto"), (7.75, "8-", "Orale")]),
        ("LINGUA E LETTERATURA ITALIANA", [(6.5, "6½", "Scritto"), (7, "7", "Orale"), (6, "6", "Scritto")]),
        ("STORIA", [(7.25, "7+", "Orale"), (8, "8", "Orale")]),
        ("LINGUA INGLESE", [(6.75, "7-", "Scritto"), (7.5, "7½", "Orale"), (8, "8", "Scritto")]),
        ("SISTEMI E RETI", [(5.75, "6-", "Scritto"), (6.5, "6½", "Pratico"), (7, "7", "Orale")]),
        ("TECNOLOGIE E PROGETTAZIONE DI SISTEMI INFORMATICI E DI TELECOMUNICAZIONI", [(7, "7", "Pratico"), (8.25, "8+", "Scritto")]),
        ("TELECOMUNICAZIONI", [(4.5, "4½", "Scritto"), (6, "6", "Orale")]),
        ("SCIENZE MOTORIE E SPORTIVE", [(9, "9", "Pratico"), (8.5, "8½", "Pratico")])
    ]

    private static func grades(now: Date) -> [[String: Any]] {
        var result: [[String: Any]] = []
        var id = 800_000
        for (s, (subject, values)) in gradeRows.enumerated() {
            for (i, (value, display, component)) in values.enumerated() {
                id += 1
                let date = day(-(3 + i * 11 + s * 2), from: now)
                result.append([
                    "evtId": id, "evtCode": "GRV0", "evtDate": dayString(date), "subjectDesc": subject,
                    "decimalValue": value, "displayValue": display, "color": value < 6 ? "red" : "green",
                    "canceled": false, "periodPos": 1, "periodDesc": "Primo quadrimestre", "componentDesc": component,
                    "weightFactor": 1, "notesForFamily": i == 0 && s % 3 == 0 ? "Buona comprensione, qualche errore di calcolo." : ""
                ])
            }
        }
        // Un voto blu, che non fa media.
        result.append([
            "evtId": 899_999, "evtCode": "GRV0", "evtDate": dayString(day(-6, from: now)), "subjectDesc": "INFORMATICA",
            "decimalValue": 8, "displayValue": "8", "color": "blue", "canceled": false, "periodPos": 1,
            "componentDesc": "Pratico", "weightFactor": 0
        ])
        return result
    }

    private static func periods(now: Date) -> [[String: Any]] {
        let start = CVDate.schoolYearStart(containing: now)
        let mid = cal.date(byAdding: .month, value: 4, to: start)!
        return [
            ["periodCode": "Q1", "periodPos": 1, "periodDesc": "PRIMO QUADRIMESTRE", "isFinal": false,
             "dateStart": dayString(start), "dateEnd": dayString(mid)],
            ["periodCode": "Q2", "periodPos": 2, "periodDesc": "SECONDO QUADRIMESTRE", "isFinal": false,
             "dateStart": dayString(mid), "dateEnd": dayString(CVDate.schoolYearEnd(containing: now))]
        ]
    }

    // MARK: Assenze e lezioni

    private static func absences(now: Date) -> [[String: Any]] {
        let days = schoolDays(-40, -1, now: now)
        func at(_ back: Int) -> String { dayString(days[max(0, days.count - back)]) }
        return [
            ["evtId": 700_001, "evtCode": "ABA0", "evtDate": at(3), "isJustified": false],
            ["evtId": 700_002, "evtCode": "ABR0", "evtDate": at(7), "evtHPos": 2, "evtValue": 1,
             "isJustified": true, "justifReasonDesc": "Motivi di trasporto"],
            ["evtId": 700_003, "evtCode": "ABU0", "evtDate": at(12), "evtHPos": 5, "evtValue": 2,
             "isJustified": true, "justifReasonDesc": "Visita medica"],
            ["evtId": 700_004, "evtCode": "ABA0", "evtDate": at(18), "isJustified": true, "justifReasonDesc": "Motivi di salute"],
            ["evtId": 700_005, "evtCode": "ABR1", "evtDate": at(22), "evtHPos": 1, "isJustified": true]
        ]
    }

    /// Argomenti inventati, per materia: scorrono giorno dopo giorno.
    private static let topics: [String: [String]] = [
        "ITA": ["I Promessi sposi: capitoli 7 e 8", "Analisi del testo: \"Il cinque maggio\"", "Il romanzo storico",
                "Correzione del tema argomentativo"],
        "STO": ["La Restaurazione e il Congresso di Vienna", "I moti del 1820-21", "Il Risorgimento: Mazzini e Garibaldi"],
        "MAT": ["Funzioni esponenziali", "Logaritmi e proprietà", "Equazioni logaritmiche: esercizi", "Correzione della verifica"],
        "INF": ["Modello relazionale e chiavi", "SQL: SELECT con JOIN", "Forme normali: 1NF, 2NF, 3NF", "GROUP BY e HAVING"],
        "L.INF": ["Laboratorio: creazione del database della biblioteca", "Laboratorio: query su MySQL"],
        "SISRETI": ["Il modello ISO/OSI", "Indirizzamento IPv4 e subnetting", "Protocolli di livello trasporto: TCP e UDP"],
        "L.SIS.RETI": ["Laboratorio: configurazione di uno switch con Packet Tracer", "Laboratorio: cablaggio e test dei cavi"],
        "TPSIT": ["Processi e thread", "Socket TCP in Java", "Architettura client/server"],
        "L.TPSIT": ["Laboratorio: server multithread", "Laboratorio: chat con i socket"],
        "TELECOM": ["Segnali analogici e digitali", "Modulazione AM e FM", "L'oscilloscopio: misure"],
        "ING": ["Unit 4: present perfect vs past simple", "Reading: \"The digital revolution\"", "Listening and vocabulary"],
        "Sc.Mot.": ["Pallavolo: fondamentali", "Test di resistenza", "Atletica: corsa veloce"],
        "REL": ["Etica e tecnologia", "Il volontariato"]
    ]

    /// Le lezioni firmate dall'inizio dell'anno (più le prime due ore di oggi): servono per l'Agenda,
    /// le ore svolte e le materie dei docenti.
    private static func lessons(now: Date, full: Bool = false) -> [[String: Any]] {
        let start = CVDate.schoolYearStart(containing: now)
        let back = max(0, cal.dateComponents([.day], from: start, to: cal.startOfDay(for: now)).day ?? 0)
        var result: [[String: Any]] = []
        var id = 600_000
        let days = full ? 150 : min(back, 60)
        guard days > 0 else { return [] }
        for (index, date) in (schoolDays(-days, 0, now: now)).enumerated() {
            let isToday = cal.isDate(date, inSameDayAs: now)
            var hour = 1
            for (code, span, teachers, _) in week[cal.component(.weekday, from: date)] ?? [] {
                if isToday && hour > 2 { break }
                let list = topics[code] ?? []
                let topic = list.isEmpty ? nil : list[(index + hour) % list.count]
                for (position, teacher) in teachers.enumerated() {
                    id += 1
                    var lesson: [String: Any] = [
                        "evtId": id, "evtDate": dayString(date), "classDesc": className, "evtCode": "LSF0",
                        "evtHPos": hour, "evtDuration": span, "authorName": teacher,
                        "subjectDesc": SubjectNames.base(SubjectNames.name(forCode: code)).uppercased(),
                        "lessonType": position == 0 ? (code.hasPrefix("L.") ? "Laboratorio" : "Lezione") : "Compresenza"
                    ]
                    if let topic { lesson["lessonArg"] = topic }
                    result.append(lesson)
                }
                hour += span
            }
        }
        return result
    }

    // MARK: Note

    private static func notes(now: Date) -> [[String: Any]] {
        [
            ["evtId": 810_001, "evtDate": dayString(day(-4, from: now)), "authorName": Teacher.tpsit, "readStatus": false,
             "evtText": "Lo studente non ha portato il materiale di laboratorio richiesto.", "category": "NTTE"],
            ["evtId": 810_002, "evtDate": dayString(day(-35, from: now)), "authorName": Teacher.matematica, "readStatus": true,
             "evtText": "Ottima partecipazione durante la correzione della verifica.", "category": "NTTE"],
            ["evtId": 810_003, "evtDate": dayString(day(-50, from: now)), "authorName": Teacher.inglese, "readStatus": true,
             "evtText": "Uso del cellulare durante la lezione.", "category": "NTCL"]
        ]
    }

    // MARK: Libretto web

    /// Le causali tipiche delle scuole ClasseViva.
    public static let librettoConfig = LibrettoConfig(causals: [
        LibrettoCausal(code: "A", shortdesc: "Salute", longdesc: "Motivi di salute"),
        LibrettoCausal(code: "AC", shortdesc: "Salute + certificato", longdesc: "Motivi di salute con certificato medico"),
        LibrettoCausal(code: "B", shortdesc: "Famiglia", longdesc: "Motivi di famiglia"),
        LibrettoCausal(code: "C", shortdesc: "Altro", longdesc: "Altri motivi"),
        LibrettoCausal(code: "D", shortdesc: "Trasporti", longdesc: "Problemi di trasporto")
    ])

    /// Una giustificazione già inviata in anticipo: un'uscita fra qualche giorno di scuola.
    public static func justifications(now: Date = .now) -> [LibrettoJustification] {
        let day = schoolDays(3, 10, now: now)[1]
        let time = cal.date(byAdding: .minute, value: 11 * 60 + 10, to: day)!
        let request = JustificationRequest(kind: .exit, causalCode: "B", start: day, reason: "Visita medica già prenotata",
                                           time: time, pickup: "Mamma")
        return [justification(for: request, id: 980_001)]
    }

    /// Nella demo l'invio non va in rete: la giustificazione compare "in attesa" come farebbe quella vera.
    public static func justification(for request: JustificationRequest, id: Int) -> LibrettoJustification {
        let json: [String: Any] = [
            "evtId": id, "evtType": request.evtType.rawValue, "causalCode": request.causalCode,
            "dateStart": request.dateStart, "dateEnd": request.dateEnd, "reason": request.reason,
            "time": request.time ?? NSNull(),
            "isEditable": true, "isDeletable": true, "isRejected": false, "authorType": "G"
        ]
        return try! JSONDecoder().decode(LibrettoJustification.self, from: JSONSerialization.data(withJSONObject: json))
    }

    // MARK: Bacheca

    private static func notices(now: Date, full: Bool = false) -> [[String: Any]] {
        var rows: [(Int, String, String, Bool, [String])] = [
            (1, "Assemblea di istituto", "Circolare", false, ["Circolare_assemblea.pdf"]),
            (3, "Uscita didattica al museo della scienza: autorizzazione", "Circolare", false, ["Autorizzazione.pdf", "Programma.pdf"]),
            (6, "Orario dal 15 settembre", "Circolare", true, ["Orario_Classi.pdf"]),
            (9, "Colloqui con i docenti: calendario", "Comunicazione", true, []),
            (15, "Sportello di matematica", "Comunicazione", true, ["Sportello.pdf"])
        ]
        if full {
            // Un anno di circolari: tante, quasi tutte lette.
            for i in 0..<120 {
                let files = i % 2 == 0 ? ["Circolare_\(300 - i).pdf"] : []
                rows.append((20 + i, "Circolare n. \(300 - i)", i % 3 == 0 ? "Comunicazione" : "Circolare", true, files))
            }
        }
        return rows.enumerated().map { index, row -> [String: Any] in
            let (back, title, category, read, files) = row
            let attachments: [[String: Any]] = files.enumerated().map { ["fileName": $1, "attachNum": $0 + 1] }
            // L'assemblea chiede la presa visione, l'uscita didattica l'adesione.
            return [
                "pubId": 500_000 + index, "pubDT": dateTime(day(-back, from: now), minutes: 9 * 60), "readStatus": read,
                "evtCode": "CF", "cntTitle": title, "cntCategory": category, "cntHasAttach": !files.isEmpty,
                "attachments": attachments, "needSign": index == 0, "needJoin": index == 1,
                "needReply": false, "needFile": false
            ]
        }
    }

    // MARK: Classroom

    private static func classroom(now: Date) -> [ClassroomTask] {
        let next = schoolDays(1, 7, now: now)
        func due(_ date: Date, _ minutes: Int?) -> Date {
            cal.date(byAdding: .minute, value: minutes ?? 23 * 60 + 59, to: date)!
        }
        func task(_ id: String, _ course: String, _ title: String, _ details: String?, _ date: Date, time: Int? = nil,
                  state: ClassroomTask.State = .created, late: Bool = false, grade: Double? = nil) -> ClassroomTask {
            ClassroomTask(id: id, courseId: "demo-\(course)", courseName: "4C \(course)", title: title, details: details,
                          due: due(date, time), hasDueTime: time != nil, link: URL(string: "https://classroom.google.com/"),
                          state: state, late: late, maxPoints: 10, grade: grade)
        }
        return [
            task("d1", "Informatica", "Esercitazione SQL: biblioteca", "Scrivere le query richieste nel file allegato e caricare lo script .sql.", next[0], time: 8 * 60),
            task("d2", "Sistemi e reti", "Relazione di laboratorio: subnetting", "Relazione in PDF, massimo 3 pagine.", next[0]),
            task("d3", "Inglese", "Essay: technology at school", nil, next[1]),
            task("d4", "TPSIT", "Progetto socket TCP", "Consegnare il repository zippato con il README.", next[3], time: 14 * 60),
            task("d5", "Matematica", "Scheda esercizi logaritmi", nil, day(-2, from: now), late: true),
            task("d6", "Informatica", "Normalizzazione di uno schema", nil, day(-5, from: now), state: .returned, grade: 8.5),
            task("d7", "Italiano", "Analisi del testo: Leopardi", nil, day(-8, from: now), state: .turnedIn)
        ]
    }
}
