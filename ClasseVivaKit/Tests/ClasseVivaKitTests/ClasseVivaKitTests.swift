import Foundation
import Testing
@testable import ClasseVivaKit

private func fixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
}

@Suite("Decodifica")
struct DecodingTests {
    @Test func login() throws {
        let session = try fixture("login", as: Session.self)
        #expect(session.studentId == "1234567")
        #expect(session.displayName == "Mario Rossi")
        #expect(session.expiresAt != nil)
    }

    @Test func studentIdStripsLetters() {
        #expect(Session.studentId(from: "S1234567X") == "1234567")
        #expect(Session.studentId(from: "G9876543Y") == "9876543")
    }

    @Test func agenda() throws {
        let agenda = try fixture("agenda", as: AgendaEnvelope.self).agenda
        #expect(agenda.count == 3)
        #expect(agenda[0].category == .homework) // AGHW
        #expect(agenda[0].firstLine == "Esercizi pag. 42 n. 1-10")
        #expect(agenda[1].category == .test)
        #expect(agenda[1].teacherName == "Docc Alfa")
        #expect(agenda[2].category == .note)
    }

    /// Le annotazioni AGNT vengono classificate dal testo.
    @Test func categoriesFromText() {
        func event(_ notes: String) -> AgendaEvent {
            AgendaEvent(evtId: 1, evtCode: "AGNT", evtDatetimeBegin: "2026-09-24T00:00:00+02:00", evtDatetimeEnd: nil,
                        isFullDay: true, notes: notes, authorName: "DOCA ALFA", classDesc: "3B INFORMATICA",
                        subjectId: nil, subjectDesc: nil)
        }
        #expect(event("TEST PRATICO DI C++, argomenti: sintassi").category == .test)
        #expect(event("Interrogazione DOCA (la parabola)").category == .test)
        #expect(event("Esercizi pag 356 n°214,215").category == .homework)
        #expect(event("Letteratura Es 2,3,4,7 pag 657").category == .homework)
        #expect(event("Compito di letteratura Svolgere es 18").category == .homework)
        #expect(event("PORTARE CAMBIO PER PALESTRA").category == .note)
        #expect(event("LA CLASSE ESCE ALLA FINE DELLA 5^ ORA").category == .note)
    }

    @Test func gradesAndAverage() throws {
        let grades = try fixture("grades", as: GradesEnvelope.self).grades
        #expect(grades.count == 3)
        #expect(!grades[2].countsTowardAverage) // voto blu, senza valore
        #expect(grades.average == 6.5)
    }

    @Test func absences() throws {
        let absences = try fixture("absences", as: AbsencesEnvelope.self).events
        #expect(absences.map(\.kind) == [.absence, .delay])
        #expect(absences[1].isJustified == false)
    }

    @Test func noticeboard() throws {
        let notices = try fixture("noticeboard", as: NoticeboardEnvelope.self).items
        #expect(notices.first?.attachments?.first?.fileName == "circolare12.pdf")
        #expect(notices.first?.isRead == false)
    }
}

@Suite("Date")
struct DateTests {
    @Test func compact() throws {
        let date = try #require(CVDate.day("2025-03-07"))
        #expect(CVDate.compact(date) == "20250307")
    }

    @Test func schoolYear() throws {
        let october = try #require(CVDate.day("2025-10-14"))
        let march = try #require(CVDate.day("2026-03-01"))
        let july = try #require(CVDate.day("2026-07-15"))
        #expect(CVDate.compact(CVDate.schoolYearEnd(containing: october)) == "20260831")
        #expect(CVDate.compact(CVDate.schoolYearEnd(containing: march)) == "20260831")
        #expect(CVDate.compact(CVDate.schoolYearEnd(containing: july)) == "20260831")
        #expect(CVDate.compact(CVDate.schoolYearStart(containing: march)) == "20250901")
        #expect(CVDate.compact(CVDate.schoolYearStart(containing: october)) == "20250901")
    }

    /// Il server accetta solo date tra 1/9 e 31/8 dell'anno in corso (errore 404 altrimenti).
    @Test func agendaRangeStaysInsideSchoolYear() throws {
        let earlySeptember = try #require(CVDate.day("2026-09-24"))
        let range = CVDate.agendaRange(now: earlySeptember)
        #expect(CVDate.compact(range.start) == "20260901")
        #expect(CVDate.compact(range.end) == "20270831")

        let november = try #require(CVDate.day("2026-11-20"))
        #expect(CVDate.compact(CVDate.agendaRange(now: november).start) == "20261021")
    }
}

@Suite("Pianificazione sync")
struct SyncPlannerTests {
    let agenda: [AgendaEvent]

    init() throws {
        agenda = try fixture("agenda", as: AgendaEnvelope.self).agenda
    }

    private func existing(from specs: [CalendarItemSpec]) -> [ExistingItem] {
        specs.map { ExistingItem(identifier: "id-\($0.key)", key: $0.key, hash: $0.contentHash, target: $0.target) }
    }

    private func task(_ id: String, due: String, state: ClassroomTask.State? = nil) -> ClassroomTask {
        ClassroomTask(id: id, courseId: "c", courseName: "3B Informatica", title: "Relazione", details: nil,
                      due: CVDate.day(due), hasDueTime: false, link: nil, state: state, late: false,
                      maxPoints: nil, grade: nil)
    }

    @Test func agendaGoesToAgendaCalendarWithSubject() {
        let specs = SyncPlanner.specs(from: agenda, options: SyncOptions(eventReminderMinutes: 60)) { _ in "Informatica" }
        #expect(specs.allSatisfy { $0.target == .agenda })
        #expect(specs[0].title == "📚 Informatica: Esercizi pag. 42 n. 1-10")
        #expect(specs[1].title.hasPrefix("📝"))
        #expect(!specs[1].isAllDay)
        #expect(specs[1].alarmOffset == TimeInterval(-3600))
        #expect(specs[2].isAllDay)
    }

    @Test func teacherIsUsedWhenSubjectIsUnknown() {
        let specs = SyncPlanner.specs(from: agenda, options: SyncOptions())
        #expect(specs[1].title.hasPrefix("📝 Docc Alfa:"))
    }

    @Test func classroomTasksGoToHomeworkCalendar() {
        let specs = SyncPlanner.specs(from: [task("1", due: "2026-09-25"), task("2", due: "2026-09-26", state: .turnedIn)],
                                      options: SyncOptions())
        #expect(specs.map(\.key) == ["gc-1", "gc-2"])
        #expect(specs.allSatisfy { $0.target == .homework && $0.isAllDay })
        #expect(specs[0].title == "📚 Informatica: Relazione")
        #expect(specs[0].alarmOffset == TimeInterval(-6 * 3600)) // alle 18 del giorno prima
        #expect(specs[1].title.hasPrefix("✅"))
        #expect(specs[1].alarmOffset == nil)
        #expect(SyncPlanner.specs(from: [task("1", due: "2026-09-25")], options: SyncOptions(includeHomework: false)).isEmpty)
    }

    @Test func firstSyncCreatesEverything() {
        let specs = SyncPlanner.specs(from: agenda, options: SyncOptions())
        let plan = SyncPlanner.plan(desired: specs, existing: [])
        #expect(plan.create.count == 3)
        #expect(plan.update.isEmpty && plan.delete.isEmpty)
    }

    @Test func secondSyncIsNoOp() {
        let specs = SyncPlanner.specs(from: agenda, options: SyncOptions())
        let plan = SyncPlanner.plan(desired: specs, existing: existing(from: specs))
        #expect(plan.isEmpty)
    }

    @Test func changedContentIsUpdated() {
        let old = SyncPlanner.specs(from: agenda, options: SyncOptions())
        let new = SyncPlanner.specs(from: agenda, options: SyncOptions(eventReminderMinutes: 15))
        let plan = SyncPlanner.plan(desired: new, existing: existing(from: old))
        #expect(plan.update.map(\.identifier) == ["id-102"]) // l'unico con orario
        #expect(plan.create.isEmpty && plan.delete.isEmpty)
    }

    @Test func removedEventsAndDuplicatesAreDeleted() {
        let specs = SyncPlanner.specs(from: agenda, options: SyncOptions())
        var current = existing(from: specs)
        current.append(ExistingItem(identifier: "dup-102", key: "102", hash: specs[1].contentHash, target: .agenda))
        current.append(ExistingItem(identifier: "id-999", key: "999", hash: "x", target: .agenda))
        let plan = SyncPlanner.plan(desired: specs, existing: current)
        #expect(Set(plan.delete) == ["dup-102", "id-999"])
        #expect(plan.create.isEmpty && plan.update.isEmpty)
    }

    @Test func markerRoundTrip() throws {
        let spec = try #require(SyncPlanner.specs(from: agenda, options: SyncOptions()).first)
        let marker = try #require(SyncMarker.parse(spec.url))
        #expect(marker.key == "101")
        #expect(marker.hash == spec.contentHash)
        let gc = try #require(SyncPlanner.specs(from: [task("777", due: "2026-10-01")], options: SyncOptions()).first)
        #expect(SyncMarker.parse(gc.url)?.key == "gc-777")
        // Eventi creati dalle versioni precedenti (classeviva://evt/123?h=…) restano riconoscibili.
        #expect(SyncMarker.parse(URL(string: "classeviva://evt/123?h=abc"))?.key == "123")
        #expect(SyncMarker.parse(URL(string: "https://example.com/evt/1")) == nil)
    }
}

@Suite("Orario e materie")
struct InsightsTests {
    /// Orario minimo della 3B: lunedì 1ª Lab. informatica, 2ª Storia, 3ª Italiano.
    let timetable = Timetable(className: "3B", title: "Orario", slots: [
        TimetableSlot(weekday: 2, hour: 1, span: 1, code: "L.INF", teachers: ["DOCA", "DOCB"], room: "LIG", start: 490, end: 540),
        TimetableSlot(weekday: 2, hour: 2, span: 1, code: "STO", teachers: ["DOCC"], room: "2_33", start: 540, end: 590),
        TimetableSlot(weekday: 2, hour: 3, span: 1, code: "ITA", teachers: ["DOCC"], room: "2_33", start: 600, end: 660),
        TimetableSlot(weekday: 3, hour: 1, span: 2, code: "SIST RETI", teachers: ["DOCD A.", "DOCE"], room: nil, start: 490, end: 590)
    ])

    private func event(_ notes: String, author: String, begin: String, fullDay: Bool) -> AgendaEvent {
        AgendaEvent(evtId: 1, evtCode: "AGNT", evtDatetimeBegin: begin, evtDatetimeEnd: nil, isFullDay: fullDay,
                    notes: notes, authorName: author, classDesc: "3B INFORMATICA", subjectId: nil, subjectDesc: nil)
    }

    @Test func subjectNames() {
        #expect(SubjectNames.name(forCode: "L.SIS.RETI") == "Lab. sistemi e reti")
        #expect(SubjectNames.name(forCode: "L. TPSIT") == "Lab. TPSIT")
        #expect(SubjectNames.name(forCode: "Sc.Mot.") == "Scienze motorie")
        #expect(SubjectNames.name(forCode: "MAT. CMPL") == "Complementi di matematica")
        #expect(SubjectNames.name(forClasseViva: "LINGUA E LETTERATURA ITALIANA") == "Italiano")
        #expect(SubjectNames.base("Lab. informatica") == "Informatica")
        #expect(TimetableParser.classCode(from: "3B INFORMATICA") == "3B")
    }

    @Test func teacherMatching() {
        #expect(SubjectResolver.matches(teacher: "DOCD A.", author: "DOCD ALFA"))
        #expect(SubjectResolver.matches(teacher: "DOCF'", author: "DOCF' BETA"))
        #expect(!SubjectResolver.matches(teacher: "DOCA", author: "DOCAB ALFA"))
    }

    @Test func subjectFromTimetable() {
        let resolver = SubjectResolver(timetable: timetable, lessons: [])
        // Unica materia del docente.
        #expect(resolver.subject(for: event("TEST PRATICO DI C++", author: "DOCA ALFA",
                                            begin: "2026-09-16T12:00:00+02:00", fullDay: false)) == "Informatica")
        // Più materie: decide l'ora della lezione (lunedì 9:10 = Storia).
        #expect(resolver.subject(for: event("Portare il libro", author: "DOCC BETA",
                                            begin: "2026-09-21T09:10:00+02:00", fullDay: false)) == "Storia")
        // Più materie, tutto il giorno: decide il testo.
        #expect(resolver.subject(for: event("Letteratura Es 2,3 pag 657", author: "DOCC BETA",
                                            begin: "2026-09-17T00:00:00+02:00", fullDay: true)) == "Italiano")
        #expect(resolver.subject(for: event("x", author: "SCONOSCIUTO", begin: "2026-09-17T00:00:00+02:00", fullDay: true)) == nil)
    }
}

@Suite("Materia dalle parole chiave")
struct SubjectKeywordTests {
    private func event(_ text: String, author: String) -> AgendaEvent {
        AgendaEvent(evtId: 1, evtCode: "AGNT", evtDatetimeBegin: "2026-09-17T00:00:00+02:00", evtDatetimeEnd: nil, isFullDay: true,
                    notes: text, authorName: author, classDesc: "3B INFORMATICA", subjectId: nil, subjectDesc: nil)
    }

    @Test func keywordMustStartAWord() {
        // "tema" (Italiano) è dentro "sistema": conta solo "storia".
        let timetable = Timetable(className: "3B", title: "Orario", slots: [
            TimetableSlot(weekday: 2, hour: 1, span: 1, code: "STO", teachers: ["DOCA"], room: nil, start: 490, end: 540),
            TimetableSlot(weekday: 2, hour: 2, span: 2, code: "ITA", teachers: ["DOCA"], room: nil, start: 540, end: 640)
        ])
        let resolver = SubjectResolver(timetable: timetable, lessons: [])
        let verifica = event("Verifica di storia sul sistema feudale", author: "DOCA ALFA")
        for _ in 0..<20 { #expect(resolver.subject(for: verifica) == "Storia") }
    }

    @Test func longestKeywordWins() {
        let timetable = Timetable(className: "3B", title: "Orario", slots: [
            TimetableSlot(weekday: 2, hour: 1, span: 3, code: "MAT", teachers: ["DOCB"], room: nil, start: 490, end: 640),
            TimetableSlot(weekday: 3, hour: 1, span: 1, code: "MAT. CMPL", teachers: ["DOCB"], room: nil, start: 490, end: 540)
        ])
        let resolver = SubjectResolver(timetable: timetable, lessons: [])
        let verifica = event("Verifica di complementi di matematica", author: "DOCB BETA")
        for _ in 0..<20 { #expect(resolver.subject(for: verifica) == "Complementi di matematica") }
    }
}

@Suite("Dati demo")
struct DemoDataTests {
    /// La demo deve riempire tutte le sezioni: se un modello cambia e il JSON non si decodifica più, fallisce qui.
    @Test(arguments: ["2026-09-30T10:00:00+02:00", "2026-09-01T08:00:00+02:00", "2027-01-15T18:00:00+01:00"])
    func fillsEverySection(_ when: String) throws {
        let now = try #require(CVDate.dateTime(when))
        let snapshot = DemoData.snapshot(now: now)
        #expect(snapshot.timetable?.weeklyHours == 32)
        #expect(snapshot.timetable?.weekdays == [2, 3, 4, 5, 6])
        #expect(snapshot.agenda.count > 10)
        #expect(snapshot.agenda.contains { $0.category == .test })
        #expect(snapshot.agenda.contains { $0.category == .homework })
        #expect(snapshot.grades.filter(\.countsTowardAverage).count > 20)
        #expect(snapshot.grades.average != nil)
        #expect(snapshot.absences.count == 5)
        #expect(snapshot.notices.contains { !$0.isRead })
        #expect(snapshot.classroom.contains { !$0.isDone })
        #expect(snapshot.periods.count == 2)
        #expect(snapshot.classDesc == DemoData.className)

        // Le materie delle annotazioni si ricavano dai docenti inventati.
        let resolver = SubjectResolver(timetable: snapshot.timetable, lessons: snapshot.yearLessons)
        let verifica = try #require(snapshot.agenda.first { $0.text.hasPrefix("Verifica scritta") })
        #expect(resolver.subject(for: verifica) == "Matematica")
    }
}

@Suite("Periodi")
struct PeriodTests {
    @Test func shortTitle() {
        let period = Period(periodCode: "Q1", periodPos: 1, periodDesc: "PRIMO QUADRIMESTRE", isFinal: false,
                            dateStart: nil, dateEnd: nil)
        #expect(period.shortTitle == "1° quadrimestre")
        #expect(period.title == "Primo Quadrimestre")
    }
}

@Suite("Libretto web")
struct LibrettoWebTests {
    @Test func configTopLevel() throws {
        let json = #"{"enableJustA":true,"enableJustR":1,"enableJustU":false,"numDaysStopA":99,"otherInfo":[],"causals":[{"code":"A","usercode":"A","shortdesc":"Salute","longdesc":"Motivi di salute"},{"code":"B","shortdesc":"Famiglia"}]}"#
        let config = try JSONDecoder().decode(LibrettoConfig.self, from: Data(json.utf8))
        #expect(config.isEnabled)
        #expect(config.allows(.absence))
        #expect(config.allows(.delay))
        #expect(!config.allows(.exit))
        #expect(config.causals.map(\.title) == ["Motivi di salute", "Famiglia"])
    }

    @Test func configInParams() throws {
        let json = #"{"params":[{"enableJustM":"0","maxPeriodDays":"10","autoApproveA":true}],"causals":[{"code":"C"}],"otherInfo":[{"id":3,"desc":"Certificato"}]}"#
        let config = try JSONDecoder().decode(LibrettoConfig.self, from: Data(json.utf8))
        #expect(!config.isEnabled)
        #expect(!config.allows(.absence))
        #expect(config.maxPeriodDays == 10)
        #expect(config.autoApprove[.absence] == true)
        #expect(config.causals.first?.title == "C")
        #expect(config.otherInfo.first?.desc == "Certificato")
    }

    @Test func justificationsDecodeAndMatch() throws {
        // id come stringa, booleani come 0/1: tollerati.
        let json = #"[{"evtId":"5","evtType":0,"causalCode":"A","dateStart":"2025-10-02","dateEnd":"2025-10-03","reason":"febbre","isDeletable":1,"isRejected":false,"authorType":"G"}]"#
        let items = try JSONDecoder().decode([LibrettoJustification].self, from: Data(json.utf8))
        #expect(items.first?.id == 5)
        #expect(items.first?.isDeletable == true)
        #expect(items.first?.isRejected == false)
        let absences = try fixture("absences", as: AbsencesEnvelope.self).events
        #expect(items.first?.covers(absences[0]) == true)   // ABA0 del 3/10
        #expect(items.first?.covers(absences[1]) == false)  // ritardo del 7/10
    }

    @Test func requestBody() throws {
        let day = try #require(CVDate.day("2026-11-09"))
        let time = try #require(CVDate.dateTime("2026-11-09T11:20:00+01:00"))
        let absence = JustificationRequest(kind: .absence, causalCode: "B", start: day, reason: "  Visita  ", time: time, pickup: "Mamma")
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(absence)) as! [String: Any]
        #expect(encoded["evtType"] as? Int == 0)
        #expect(encoded["dateStart"] as? String == "2026-11-09")
        #expect(encoded["dateEnd"] as? String == "2026-11-09")
        #expect(encoded["reason"] as? String == "Visita")
        #expect(encoded["time"] == nil)
        #expect(encoded["pickup"] == nil)

        let exit = JustificationRequest(kind: .exit, causalCode: "C", start: day, end: day.addingTimeInterval(86_400 * 3),
                                        reason: "Uscita", otherInfo: [3], time: time, pickup: " Papà ")
        let e = try JSONSerialization.jsonObject(with: JSONEncoder().encode(exit)) as! [String: Any]
        #expect(e["evtType"] as? Int == 2)
        #expect(e["dateEnd"] as? String == "2026-11-09") // ritardi e uscite: un giorno solo
        #expect(e["time"] as? String == "11:20")
        #expect(e["pickup"] as? String == "Papà")
        #expect((e["otherInfo"] as? [[String: Int]])?.first?["id"] == 3)
    }

    @Test func formEncodesSpecialCharacters() {
        let body = String(decoding: LibrettoWebClient.form(["uid": "G123", "pwd": "a&b=c+d è"]), as: UTF8.self)
        #expect(body == "pwd=a%26b%3Dc%2Bd%20%C3%A8&uid=G123")
    }

    @Test func absenceJustificationState() throws {
        let json = #"[{"evtId":1,"evtCode":"ABA0","evtDate":"2025-10-03","isJustified":false},{"evtId":2,"evtCode":"ABA0","evtDate":"2025-10-04","isJustified":false,"webJustifStatus":1},{"evtId":3,"evtCode":"ABR0","evtDate":"2025-10-05","isJustified":true,"webJustifStatus":1}]"#
        let list = try JSONDecoder().decode([Absence].self, from: Data(json.utf8))
        #expect(list.map(\.needsJustification) == [true, false, false])
        #expect(list.map(\.isJustificationPending) == [false, true, false])
    }
}

@Suite("Sessione CIE")
struct WebSessionTests {
    @Test func keepsOnlySpaggiariSessionCookies() throws {
        func cookie(_ name: String, _ domain: String) -> HTTPCookie {
            HTTPCookie(properties: [.name: name, .value: "v-\(name)", .domain: domain, .path: "/"])!
        }
        let session = try #require(WebSessionCookie.session(from: [
            cookie("PHPSESSID", "web.spaggiari.eu"), cookie("webidentity", ".spaggiari.eu"), cookie("x", "idserver.servizicie.interno.gov.it")
        ]))
        #expect(session.map(\.name).sorted() == ["PHPSESSID", "webidentity"])
        #expect(session.first?.httpCookie?.value.hasPrefix("v-") == true)
        // Senza PHPSESSID non è una sessione valida.
        #expect(WebSessionCookie.session(from: [cookie("webidentity", ".spaggiari.eu")]) == nil)
        // Si salva e si rilegge (Portachiavi).
        let data = try JSONEncoder().encode(session)
        #expect(try JSONDecoder().decode([WebSessionCookie].self, from: data) == session)
    }

    @Test func onlyHTTPSLinksAreOpened() {
        #expect(URL(string: "https://classroom.google.com/c/1")!.isHTTPS)
        #expect(URL(string: "HTTPS://example.com")!.isHTTPS)
        #expect(!URL(string: "http://example.com")!.isHTTPS)
        #expect(!URL(string: "tel:+390000000")!.isHTTPS)
        #expect(!URL(string: "file:///etc/hosts")!.isHTTPS)
    }

    @Test func spaggiariDomainMustMatchWholeLabel() {
        #expect(WebSessionCookie.isSpaggiari("spaggiari.eu"))
        #expect(WebSessionCookie.isSpaggiari("web.spaggiari.eu"))
        #expect(WebSessionCookie.isSpaggiari(".spaggiari.eu"))
        #expect(WebSessionCookie.isSpaggiari("WEB.Spaggiari.EU"))
        #expect(!WebSessionCookie.isSpaggiari("xspaggiari.eu"))
        #expect(!WebSessionCookie.isSpaggiari("web.xspaggiari.eu"))
        #expect(!WebSessionCookie.isSpaggiari("spaggiari.eu.example.com"))
        #expect(!WebSessionCookie.isSpaggiari(""))
    }
}

@Suite("Ore del giorno")
struct DayLessonsTests {
    private func lesson(_ id: Int, hour: Int, duration: Int = 1, subject: String, teacher: String,
                        topic: String? = nil, type: String = "Lezione") -> Lesson {
        Lesson(evtId: id, evtDate: "2026-11-23", classDesc: "3B INFORMATICA", evtCode: "LSF0", evtHPos: hour,
               evtDuration: duration, authorName: teacher, subjectId: nil, subjectDesc: subject,
               lessonType: type, lessonArg: topic)
    }

    private func slot(_ hour: Int, span: Int = 1, code: String, teacher: String = "DOCA BETA") -> TimetableSlot {
        let start = 8 * 60 + 10 + (hour - 1) * 60
        return TimetableSlot(weekday: 2, hour: hour, span: span, code: code, teachers: [teacher], room: nil,
                             start: start, end: start + span * 60)
    }

    /// Docente e compresenza firmano la stessa ora: una riga con due docenti e gli argomenti di entrambi.
    @Test func mergesCoTeachers() {
        let result = DayLessons.build(signed: [
            lesson(1, hour: 3, subject: "INFORMATICA", teacher: "DOCC ALFA", topic: "Query SQL"),
            lesson(2, hour: 3, subject: "INFORMATICA", teacher: "DOCE ALFA", topic: "Query SQL", type: "Compresenza")
        ])
        #expect(result.count == 1)
        #expect(result[0].teachers == ["Docc Alfa", "Doce Alfa"])
        #expect(result[0].topics == ["Query SQL"])
        #expect(result[0].kind == "Compresenza")
        #expect(result[0].hoursLabel == "3ª")
    }

    /// Due ore della stessa materia (firmate una per una o con durata 2) diventano un blocco "1ª–2ª".
    @Test func joinsConsecutiveHours() {
        let separate = DayLessons.build(signed: [
            lesson(1, hour: 1, subject: "MATEMATICA", teacher: "DOCB ALFA", topic: "Logaritmi"),
            lesson(2, hour: 2, subject: "MATEMATICA", teacher: "DOCB ALFA", topic: "Logaritmi"),
            lesson(3, hour: 3, subject: "STORIA", teacher: "DOCA BETA")
        ])
        #expect(separate.map(\.hoursLabel) == ["1ª–2ª", "3ª"])
        #expect(separate[0].subject == "Matematica")
        let long = DayLessons.build(signed: [lesson(1, hour: 4, duration: 2, subject: "INGLESE", teacher: "DOCF ALFA")])
        #expect(long.map(\.hoursLabel) == ["4ª–5ª"])
    }

    /// Argomenti diversi sulle due ore restano due righe.
    @Test func keepsDifferentTopicsApart() {
        let result = DayLessons.build(signed: [
            lesson(1, hour: 1, subject: "MATEMATICA", teacher: "DOCB ALFA", topic: "Correzione verifica"),
            lesson(2, hour: 2, subject: "MATEMATICA", teacher: "DOCB ALFA", topic: "Logaritmi")
        ])
        #expect(result.count == 2)
    }

    /// Oggi: le ore già firmate più quelle ancora da fare, prese dall'orario.
    @Test func fillsPlannedHours() {
        let timetable = Timetable(className: "3B", title: "", slots: [slot(1, span: 2, code: "ITA"), slot(3, code: "MAT")])
        let result = DayLessons.build(signed: [lesson(1, hour: 1, subject: "LINGUA E LETTERATURA ITALIANA", teacher: "DOCA BETA")],
                                      planned: timetable.slots(on: 2), timetable: timetable, weekday: 2)
        #expect(result.map(\.hoursLabel) == ["1ª", "2ª", "3ª"])
        #expect(result.map(\.isPlanned) == [false, true, true])
        #expect(result[0].start == 490)
        #expect(result[1].start == 550)
        #expect(result[2].subject == "Matematica")
    }

    /// Blocco di tre ore con solo l'ora centrale firmata (es. supplenza): due righe grigie separate, 1ª e 3ª.
    @Test func splitsPlannedBlockAroundSignedHour() {
        let timetable = Timetable(className: "3B", title: "", slots: [slot(1, span: 3, code: "ITA")])
        let result = DayLessons.build(signed: [lesson(1, hour: 2, subject: "MATEMATICA", teacher: "DOCB ALFA", type: "Supplenza")],
                                      planned: timetable.slots(on: 2), timetable: timetable, weekday: 2)
        #expect(result.map(\.hoursLabel) == ["1ª", "2ª", "3ª"])
        #expect(result.map(\.isPlanned) == [true, false, true])
        #expect(result[1].subject == "Matematica")
        #expect(result[0].start == 490 && result[0].end == 550)
        #expect(result[2].start == 610 && result[2].end == 670)
    }

    @Test func truncatesToTenth() {
        let cases: [(Double, Double)] = [(4.75, 4.7), (5.75, 5.7), (5.96, 5.9), (5.999, 5.9), (4.7, 4.7), (6, 6), (8.2, 8.2), (10, 10)]
        for (value, expected) in cases {
            #expect(GradeRounding.truncatedToTenth(value) == expected, "\(value)")
        }
    }

    @Test func roundsToHalfGrade() {
        let cases: [(Double, Double)] = [(5.45, 5.5), (5.5, 5.5), (5.55, 6), (5.74, 6), (5.04, 5), (5.2, 5.5), (9.8, 10), (6, 6), (7.0, 7), (3.1, 3.5)]
        for (value, expected) in cases {
            #expect(GradeRounding.halfStep(value) == expected, "\(value)")
        }
    }
}

@Suite("Bacheca e sostegno")
struct NoticeAndSupportTests {
    @Test func noticeFlagsAndReply() throws {
        let json = #"{"pubId":1,"evtCode":"CF","readStatus":true,"cntTitle":"Assemblea","needSign":true,"needJoin":false,"needReply":false,"needFile":false}"#
        let notice = try JSONDecoder().decode(Notice.self, from: Data(json.utf8))
        #expect(notice.asksConfirmation)
        let read = #"{"item":{"title":"x","text":"y"},"reply":{"replJoin":false,"replText":null,"replFile":null,"replSign":1}}"#
        let reply = try #require(try JSONDecoder().decode(NoticeReadEnvelope.self, from: Data(read.utf8)).reply)
        #expect(reply.replSign == true)
        #expect(reply.replJoin == false)
        // Le vecchie cache senza questi campi restano leggibili.
        let old = try JSONDecoder().decode(Notice.self, from: Data(#"{"pubId":2,"evtCode":"CF"}"#.utf8))
        #expect(!old.asksConfirmation)
    }

    @Test func noticeContent() throws {
        let read = #"{"item":{"title":"ORARIO","text":"Orario in vigore<br>dal 14 dicembre"},"reply":{"replSign":false}}"#
        let content = try JSONDecoder().decode(NoticeReadEnvelope.self, from: Data(read.utf8)).content
        #expect(content.text == "Orario in vigore\ndal 14 dicembre")
        #expect(content.reply.replSign == false)
        // Senza item (o senza testo) resta solo la risposta.
        let bare = try JSONDecoder().decode(NoticeReadEnvelope.self, from: Data(#"{"reply":{}}"#.utf8)).content
        #expect(bare.text == nil)
    }

    @Test func noticePlainText() {
        #expect(NoticeText.plain("<p>Si comunica che l&#39;uscita &egrave; rinviata.</p><p>Grazie &amp; saluti</p>")
                == "Si comunica che l'uscita è rinviata.\nGrazie & saluti")
        #expect(NoticeText.plain("<ul><li>uno</li><li>due</li></ul>") == "• uno\n• due")
        #expect(NoticeText.plain("Righe\r\n\r\n\r\n\r\nseparate") == "Righe\n\nseparate")
        #expect(NoticeText.plain("A & B, 5 < 6") == "A & B, 5 < 6")
        #expect(NoticeText.plain("&#x20AC; 10 &unknown; fine") == "€ 10 &unknown; fine")
        #expect(NoticeText.plain("  <br> ") == nil)
        #expect(NoticeText.plain(nil) == nil)
    }

    @Test func snapshotKeepsNoticeTexts() throws {
        var snapshot = Snapshot()
        snapshot.noticeTexts = [7: "Testo"]
        let decoded = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(decoded.noticeTexts == [7: "Testo"])
        // Le cache vecchie senza il campo restano leggibili.
        let old = try JSONDecoder().decode(Snapshot.self, from: Data("{}".utf8))
        #expect(old.noticeTexts.isEmpty)
    }

    @Test func supportLessons() {
        func lesson(type: String, subject: String) -> Lesson {
            Lesson(evtId: 1, evtDate: "2026-11-23", classDesc: nil, evtCode: "LSF0", evtHPos: 1, evtDuration: 1,
                   authorName: "X", subjectId: nil, subjectDesc: subject, lessonType: type, lessonArg: nil)
        }
        #expect(lesson(type: "Sostegno", subject: "MATEMATICA").isSupport)
        #expect(lesson(type: "Lezione", subject: "SOSTEGNO").isSupport)
        #expect(!lesson(type: "Compresenza", subject: "INFORMATICA").isSupport)
    }
}

@Suite("Note, documenti, materie")
struct NotesDocumentsTests {
    @Test func demoHasNotesAndDocuments() {
        let snapshot = DemoData.snapshot()
        #expect(snapshot.notes.count == 3)
        #expect(snapshot.notes.contains { $0.kind == .disciplinary })
        #expect(snapshot.documents.first?.title == "Pagella 1° quadrimestre")
        #expect(snapshot.schoolReports.first?.url != nil)
    }

    @Test func documentsEnvelope() throws {
        let json = #"{"documents":[{"hash":"abc","desc":"Pagella"}],"schoolReports":[{"desc":"Scrutinio","confirmLink":null,"viewLink":"https://web.spaggiari.eu/x"}]}"#
        let envelope = try JSONDecoder().decode(DocumentsEnvelope.self, from: Data(json.utf8))
        #expect(envelope.documents?.first?.hash == "abc")
        #expect(envelope.schoolReports?.first?.url?.host() == "web.spaggiari.eu")
    }

    @Test func tpsitLongNameIsTPSIT() {
        #expect(SubjectNames.name(forClasseViva: "TECNOLOGIE E TECNICHE DI PROGETTAZIONE DI SISTEMI INFORMATICI E TELECOMUNICAZIONI") == "TPSIT")
        #expect(SubjectNames.name(forClasseViva: "TECNOLOGIE E PROGETTAZIONE DI SISTEMI INFORMATICI E DI TELECOMUNICAZIONI") == "TPSIT")
    }
}

@Suite("Media generale")
struct GeneralAverageTests {
    /// Come ClasseViva: media delle medie delle materie, pesi in percentuale, voti "noAverage" esclusi.
    @Test func averageOfSubjectAverages() throws {
        func grade(_ id: Int, _ subject: String, _ value: Double, weight: Double = 100, noAverage: Bool = false) -> String {
            #"{"evtId":\#(id),"evtDate":"2025-10-10","subjectDesc":"\#(subject)","decimalValue":\#(value),"weightFactor":\#(weight),"noAverage":\#(noAverage),"color":"green"}"#
        }
        let json = "[" + [grade(1, "MATEMATICA", 8), grade(2, "MATEMATICA", 8), grade(3, "MATEMATICA", 8),
                          grade(4, "STORIA", 4), grade(5, "STORIA", 10, noAverage: true),
                          grade(6, "INGLESE", 6, weight: 50), grade(7, "INGLESE", 9, weight: 100)].joined(separator: ",") + "]"
        let grades = try JSONDecoder().decode([Grade].self, from: Data(json.utf8))
        // Matematica 8, Storia 4, Inglese (6·50 + 9·100) / 150 = 8 → (8 + 4 + 8) / 3
        #expect(abs((grades.generalAverage ?? 0) - 20.0 / 3) < 1e-9)
    }
}

@Suite("Ora di uscita")
struct ExitTimeTests {
    @Test func clockTimeFromAnyFormat() throws {
        for (raw, expected) in [("11:10", "11:10"), ("09:05:00", "9:05"), ("2026-11-20T12:15:00+01:00", "12:15")] {
            let json = #"{"evtId":1,"evtType":2,"dateStart":"2026-11-20","time":"\#(raw)","isEditable":false,"isDeletable":false,"isRejected":false}"#
            let justification = try JSONDecoder().decode(LibrettoJustification.self, from: Data(json.utf8))
            #expect(justification.clockTime == expected)
        }
    }
}

@Suite("Voto per il prossimo intero")
struct TargetGradeTests {
    private func json(_ id: Int, _ value: Double, weight: Double? = 100, color: String = "green",
                      noAverage: Bool = false, canceled: Bool = false) -> String {
        let weightField = weight.map { #","weightFactor":\#($0)"# } ?? ""
        return #"{"evtId":\#(id),"evtDate":"2025-10-10","subjectDesc":"MATEMATICA","decimalValue":\#(value)\#(weightField),"noAverage":\#(noAverage),"canceled":\#(canceled),"color":"\#(color)"}"#
    }

    private func decode(_ items: [String]) -> [Grade] {
        (try? JSONDecoder().decode([Grade].self, from: Data(("[" + items.joined(separator: ",") + "]").utf8))) ?? []
    }

    /// Voti a peso pieno (100).
    private func grades(_ values: [Double]) -> [Grade] {
        decode(values.enumerated().map { json($0.offset + 1, $0.element) })
    }

    @Test func oneGradeEnough() throws {
        let t = try #require(grades([5, 6]).targetGrade)               // (6·300 − 1100)/100 = 7
        #expect(t == TargetGrade(target: 6, grade: 7, count: 1))
        #expect(t.text == "Per il 6 serve almeno 7")
        #expect(grades([2]).targetGrade == TargetGrade(target: 6, grade: 10, count: 1))  // 12 − 2 = 10 esatto
    }

    @Test func roundsUpToHalf() throws {
        #expect(try #require(grades([5, 6, 5.5]).targetGrade).text == "Per il 6 serve almeno 7½")  // 7,5
        #expect(grades([5.25, 5.75]).targetGrade?.grade == 7)          // 7 esatto
        #expect(grades([5.2, 5.75]).targetGrade?.grade == 7.5)         // 7,05 → 7½
    }

    @Test func onlyWhenInsufficient() {
        #expect(grades([6.8]).targetGrade == nil)
        #expect(grades([6, 6]).targetGrade == nil)                     // media esatta 6
        #expect(grades([5.9, 6.1]).targetGrade == nil)                 // 6,0 in virgola mobile
        #expect(grades([9.2]).targetGrade == nil)
        #expect(grades([5.9]).targetGrade == TargetGrade(target: 6, grade: 6.5, count: 1))  // 12 − 5,9 = 6,1 → 6½
    }

    @Test func twoGrades() throws {
        #expect(grades([3, 4]).targetGrade == TargetGrade(target: 6, grade: 8.5, count: 2))  // uno: 11; due: 17/2
        // media 5,1 su cinque voti: un voto 42 − 25,5 = 16,5; due (42 − 25,5)/2 = 8,25 → 8½
        let t = try #require(grades([5, 5, 5, 5, 5.5]).targetGrade)
        #expect(t == TargetGrade(target: 6, grade: 8.5, count: 2))
        #expect(t.text == "Per il 6 servono due voti da 8½")
    }

    @Test func manyGrades() throws {
        // dieci 5: uno 16, due 11, tre (78 − 50)/3 = 9,33 → 9½
        let tens = try #require(grades(Array(repeating: 5, count: 10)).targetGrade)
        #expect(tens == TargetGrade(target: 6, grade: 9.5, count: 3))
        #expect(tens.text == "Per il 6 servono tre voti da 9½")
        // dieci 4,5: tre (78 − 45)/3 = 11; quattro (84 − 45)/4 = 9,75 → 10
        #expect(try #require(grades(Array(repeating: 4.5, count: 10)).targetGrade).text == "Per il 6 servono quattro voti da 10")
        // venti 1: n voti da 10 con 6·(20 + n) − 20 ≤ 10·n → n ≥ 25 → (6·45 − 20)/25 = 10
        let low = try #require(grades(Array(repeating: 1, count: 20)).targetGrade)
        #expect(low == TargetGrade(target: 6, grade: 10, count: 25))
        #expect(low.text == "Per il 6 servono 25 voti da 10")
    }

    @Test func hidden() {
        #expect(grades([]).targetGrade == nil)
        #expect(grades([10]).targetGrade == nil)
        #expect(decode([json(1, 5, color: "blue"), json(2, 5, noAverage: true), json(3, 5, canceled: true)]).targetGrade == nil)
    }

    @Test func weightsAndExcludedGrades() {
        // 6 (peso 50) e 5 (peso 100); i 10 blu, noAverage e annullato non contano: (6·250 − 800)/100 = 7
        let mixed = decode([json(1, 6, weight: 50), json(2, 5), json(3, 10, color: "blue"),
                            json(4, 10, noAverage: true), json(5, 10, canceled: true)])
        #expect(mixed.targetGrade == TargetGrade(target: 6, grade: 7, count: 1))
        // senza weightFactor (scala 1): (18 − 11)/1 = 7
        let unweighted = decode([json(1, 5, weight: nil), json(2, 6, weight: nil)])
        #expect(unweighted.targetGrade == TargetGrade(target: 6, grade: 7, count: 1))
    }
}

@Suite("Migliore materia")
struct BestSubjectTests {
    private func grades(_ values: [Double]) -> [Grade] {
        let items = values.enumerated().map {
            #"{"evtId":\#($0.offset + 1),"evtDate":"2025-10-10","subjectDesc":"MATEMATICA","decimalValue":\#($0.element),"weightFactor":100,"color":"green"}"#
        }
        return (try? JSONDecoder().decode([Grade].self, from: Data(("[" + items.joined(separator: ",") + "]").utf8))) ?? []
    }

    @Test func oneHighGradeDoesNotBeatManyGoodOnes() {
        // Un solo 10 contro quattro 8: vince la materia con più voti.
        #expect(BestSubject.index(in: [grades([10]), grades([8, 8, 8, 8])]) == 1)
    }

    @Test func fewerThanThreeGradesIsEnoughWhenNobodyHasThree() {
        // Inizio periodo: nessuna ha 3 voti, si guardano tutte.
        #expect(BestSubject.index(in: [grades([7, 7]), grades([9])]) == 1)
    }

    @Test func threeGradesIsEnough() {
        #expect(BestSubject.index(in: [grades([9, 9]), grades([7, 7, 7])]) == 1)
    }

    @Test func tieKeepsTheFirst() {
        #expect(BestSubject.index(in: [grades([8, 8, 8]), grades([8, 8, 8])]) == 0)
    }

    @Test func noGradesMeansNoBest() {
        #expect(BestSubject.index(in: []) == nil)
        #expect(BestSubject.index(in: [[], []]) == nil)
    }
}
