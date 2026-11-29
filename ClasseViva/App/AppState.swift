import ClasseVivaKit
import Foundation
import Observation
#if os(macOS)
import ServiceManagement
#else
import BackgroundTasks
import WidgetKit
#endif

enum AppSection: String, CaseIterable, Identifiable {
    case tomorrow, agenda, homework, grades, absences, notes, documents, noticeboard

    var id: Self { self }

    var title: String {
        switch self {
        case .tomorrow: "Domani"
        case .agenda: "Agenda"
        case .homework: "Classroom"
        case .grades: "Voti"
        case .absences: "Assenze"
        case .notes: "Note"
        case .documents: "Pagelle"
        case .noticeboard: "Bacheca"
        }
    }

    var symbol: String {
        switch self {
        case .tomorrow: "sunrise"
        case .agenda: "calendar"
        case .homework: "classroom"
        case .grades: "chart.line.uptrend.xyaxis"
        case .absences: "figure.walk.departure"
        case .notes: "exclamationmark.bubble"
        case .documents: "doc.text"
        case .noticeboard: "megaphone"
        }
    }

    /// Nome nella barra: su iPhone e iPad la prima sezione è "Oggi" o "Domani" secondo il giorno mostrato.
    func title(focus: FocusDay) -> String {
        #if os(iOS)
        if self == .tomorrow { return focus == .today ? "Oggi" : "Domani" }
        #endif
        return title
    }

    func symbol(focus: FocusDay) -> String {
        #if os(iOS)
        if self == .tomorrow { return focus == .today ? "sun.max" : "sunrise" }
        #endif
        return symbol
    }
}

/// Ora di religione cattolica: chi esce da scuola ha un monte ore (e un limite di assenze) più basso
/// (vedi `AnnualHours.total(leavingReligion:)`).
enum IRCChoice: String, CaseIterable, Identifiable {
    case attends, alternative, leaves

    var id: Self { self }

    var title: String {
        switch self {
        case .attends: "Frequento"
        case .alternative: "Attività alternativa"
        case .leaves: "Esco da scuola"
        }
    }

    /// Chi non si avvale della religione.
    var isNonAdherent: Bool { self != .attends }
}

enum Phase: Equatable {
    case launching, loggedOut, calendarOnboarding, ready
}

/// Impostazioni persistenti, lette sia dalle viste (`@AppStorage`) sia dalla sync.
enum Prefs {
    static let calendarSyncEnabled = "calendarSyncEnabled"
    static let includeHomework = "includeHomework"
    static let homeworkReminderHour = "homeworkReminderHour" // -1 = nessuno
    static let eventReminderMinutes = "eventReminderMinutes" // -1 = nessuno
    static let calendarSourceID = "calendarSourceID"
    static let onboardingDone = "calendarOnboardingDone"
    static let doneHomework = "doneClassroomTasks"
    static let googleClientID = "googleClientID"
    static let googleClientSecret = "googleClientSecret"
    static let ircChoice = ReligionQuestion.choiceKey
    static let showSupportLessons = "showSupportLessons"
    // Notifiche (solo iPhone e iPad)
    static let notifyGrades = "notifyGrades"
    static let notifyNotes = "notifyNotes"
    static let notifyNotices = "notifyNotices"
    static let notifyTests = "notifyTests"
    /// Riga del PDF d'orario scelta a mano e classe del registro per cui vale (vedi `TimetableClassChoice`).
    static let timetableClassOverride = "timetableClassOverride"
    static let timetableClassOverrideClass = "timetableClassOverrideClass"

    static func register() {
        UserDefaults.standard.register(defaults: [
            calendarSyncEnabled: true,
            includeHomework: true,
            homeworkReminderHour: 18,
            eventReminderMinutes: 60,
            notifyGrades: true,
            notifyNotes: true,
            notifyNotices: true,
            notifyTests: true
        ])
    }
}

@MainActor
@Observable
final class AppState {
    var phase: Phase = .launching
    var section: AppSection = .tomorrow
    /// Il giorno della prima pagina: su Mac sempre il prossimo giorno di scuola.
    var focusDay: FocusDay = .nextSchoolDay
    var snapshot = Snapshot() {
        didSet { rebuildDerived() }
    }
    var isRefreshing = false
    var lastError: String?
    var lastSyncReport: SyncReport?
    var calendarError: String?
    /// Compiti Classroom segnati come fatti solo nell'app (es. quelli senza consegna).
    var doneTasks: Set<String> = []

    /// Ore firmate dall'insegnante di sostegno in Agenda: nascoste se non le si chiede.
    var showSupportLessons = false {
        didSet {
            defaults.set(showSupportLessons, forKey: Prefs.showSupportLessons)
            rebuildDerived()
        }
    }

    var ircChoice: IRCChoice = .attends {
        didSet {
            defaults.set(ircChoice.rawValue, forKey: Prefs.ircChoice)
            rebuildDerived()
        }
    }

    /// Classe dell'orario scelta a mano quando quella del registro non si trova o è ambigua.
    private(set) var timetableChoice: TimetableClassChoice? {
        didSet {
            if let timetableChoice {
                defaults.set(timetableChoice.label, forKey: Prefs.timetableClassOverride)
                defaults.set(timetableChoice.classDesc, forKey: Prefs.timetableClassOverrideClass)
            } else {
                defaults.removeObject(forKey: Prefs.timetableClassOverride)
                defaults.removeObject(forKey: Prefs.timetableClassOverrideClass)
            }
        }
    }
    var isLoadingTimetable = false
    // Classroom
    var classroomEmail: String?
    var classroomError: String?
    var isConnectingClassroom = false
    private var classroom: ClassroomClient?

    // Libretto web (giustificazioni online)
    let libretto = LibrettoWebClient()
    var librettoConfig: LibrettoConfig?
    var justifications: [LibrettoJustification] = []
    var librettoError: String?

    // Dati derivati, ricalcolati quando cambia lo snapshot.
    private(set) var resolver = SubjectResolver(timetable: nil, lessons: [])
    private(set) var absenceStats = AbsenceStats(absences: [], lessons: [], timetable: nil)
    /// Il codice con cui si è entrati è di un genitore (inizia per G).
    private(set) var isParentLogin = false
    /// Ore di assenza ufficiali del registro con limite e monte ore dell'utente; `nil` se mai lette (mai una stima).
    var officialAbsence: OfficialAbsenceSummary? {
        // Con un accesso genitore il numero non è verificato: niente valori di un altro tipo di accesso.
        guard parentCredentials == nil, !isParentLogin else { return nil }
        let leaves = ircChoice == .leaves
        return snapshot.officialAbsenceHours.map {
            OfficialAbsenceSummary($0, annualHours: AnnualHours.total(leavingReligion: leaves),
                                   maxAbsentHours: AnnualHours.maxAbsentHours(leavingReligion: leaves))
        }
    }
    /// Agenda e compiti per giorno (mezzanotte): le viste li chiedono giorno per giorno a ogni ridisegno.
    private(set) var agendaByDay: [Date: [AgendaEvent]] = [:]
    private(set) var tasksByDay: [Date: [ClassroomTask]] = [:]
    /// Lezioni firmate per giorno: così come arrivano e già unite in ore e blocchi (vedi `DayLessons`).
    private var signedByDay: [Date: [Lesson]] = [:]
    private var lessonsByDay: [Date: [DayLesson]] = [:]
    private var absencesByDay: [Date: [Absence]] = [:]
    @ObservationIgnored private var subjectCache: [Int: String] = [:]

    let client = ClasseVivaClient()
    let calendar = CalendarSyncService()
    #if os(macOS)
    private var scheduler: NSBackgroundActivityScheduler?
    #endif
    private let defaults = UserDefaults.standard
    @ObservationIgnored private var isBootstrapping = false

    /// Modalità demo (`-demo` all'avvio, anteprime di Xcode, screenshot della CI): dati inventati,
    /// niente rete, niente Calendario, niente cache su disco né Portachiavi.
    let isDemo: Bool
    /// Test automatico della CI (`-autotest`, solo sul simulatore): dati demo di un anno intero, ma con
    /// salvataggio su disco e sincronizzazione del Calendario veri, per trovare i blocchi dell'interfaccia.
    let isAutotest: Bool
    private let snapshotWriter = SnapshotWriter()
    /// L'ultima scrittura dello snapshot in corso (ognuna aspetta la precedente).
    @ObservationIgnored private var pendingSave: Task<Void, Never>?
    #if os(iOS)
    private let widgetWriter = WidgetFeedWriter()
    #endif

    static var launchedInDemo: Bool {
        ProcessInfo.processInfo.arguments.contains("-demo") || ProcessInfo.processInfo.environment["CLASSEVIVA_DEMO"] == "1"
            || launchedInAutotest
    }

    static var launchedInAutotest: Bool { ProcessInfo.processInfo.arguments.contains("-autotest") }

    /// `-section agenda` all'avvio apre direttamente quella sezione (per gli screenshot).
    private static var launchSection: AppSection? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "-section"), index + 1 < args.count else { return nil }
        return AppSection(rawValue: args[index + 1])
    }

    init(demo: Bool = AppState.launchedInDemo) {
        isDemo = demo
        isAutotest = demo && AppState.launchedInAutotest
        Prefs.register()
        // Prima di leggere/scrivere ircChoice: capisce se la domanda sulla religione è già stata fatta.
        ReligionQuestion.migrate()
        ircChoice = defaults.string(forKey: Prefs.ircChoice).flatMap { IRCChoice(rawValue: $0) } ?? .attends
        showSupportLessons = defaults.bool(forKey: Prefs.showSupportLessons)
        if demo { return }
        if let label = defaults.string(forKey: Prefs.timetableClassOverride),
           let classDesc = defaults.string(forKey: Prefs.timetableClassOverrideClass) {
            timetableChoice = TimetableClassChoice(label: label, classDesc: classDesc)
        }
        doneTasks = Set(defaults.stringArray(forKey: Prefs.doneHomework) ?? [])
        if let tokens = GoogleOAuth.storedTokens(), let clientID = googleClientID {
            classroom = ClassroomClient(clientID: clientID, clientSecret: googleClientSecret, tokens: tokens)
            classroomEmail = tokens.email
        }
    }

    // MARK: Ciclo di vita

    func bootstrap() async {
        // Su iOS può partire sia dalla finestra sia da un aggiornamento in background.
        guard phase == .launching, !isBootstrapping else { return }
        if isDemo {
            // L'autotest genera un anno di dati: fuori dal thread principale, come il caricamento vero.
            if isAutotest {
                let full = await Task.detached(priority: .userInitiated) { DemoData.snapshot(full: true) }.value
                loadDemo(full)
            } else {
                loadDemo()
            }
            return
        }
        isBootstrapping = true
        defer { isBootstrapping = false }
        snapshot = await Task.detached(priority: .userInitiated) { SnapshotStore.load() }.value
        resetFocusDay()
        #if os(iOS)
        // Dopo `resetFocusDay`: un tocco su una notifica arrivato prima sceglie la pagina da aprire.
        NotificationRouter.shared.attach(self)
        #endif
        if snapshot.updatedAt != nil { updateWidget(snapshot) }
        guard let credentials = KeychainStore.load() else {
            phase = .loggedOut
            return
        }
        isParentLogin = ParentCode.isParent(credentials.uid)
        await client.restore(credentials: credentials, session: nil)
        phase = defaults.bool(forKey: Prefs.onboardingDone) ? .ready : .calendarOnboarding
        startScheduler()
        await refresh()
    }

    func loadDemo(_ data: Snapshot? = nil) {
        snapshot = data ?? DemoData.snapshot(full: isAutotest)
        classroomEmail = "giulia.esempio@scuola.example"
        section = Self.launchSection ?? .tomorrow
        resetFocusDay()
        // L'autotest parte dalla schermata del Calendario, come un primo accesso vero.
        phase = isAutotest ? .calendarOnboarding : .ready
    }

    /// Per l'autotest: salva come dopo un aggiornamento vero.
    func saveSnapshot() { persist(snapshot) }

    /// Salva la cache su disco, tranne in demo (non deve sovrascrivere i dati veri).
    private func persist(_ snapshot: Snapshot) {
        guard !isDemo || isAutotest else { return }
        // Scrittura su disco in background: lo snapshot di un anno intero è qualche MB di JSON.
        let previous = pendingSave
        let writer = snapshotWriter
        pendingSave = Task {
            await previous?.value
            await writer.save(snapshot)
        }
        updateWidget(snapshot)
    }

    /// Aspetta che lo snapshot sia davvero su disco (prima di chiudere un aggiornamento in background).
    func waitForPendingSave() async {
        await pendingSave?.value
    }

    /// Dati del widget Oggi/Domani nel contenitore condiviso (solo iOS e iPadOS, mai in demo).
    private func updateWidget(_ snapshot: Snapshot) {
        #if os(iOS)
        guard !isDemo else { return }
        let writer = widgetWriter
        Task {
            await writer.save(snapshot)
            WidgetCenter.shared.reloadAllTimelines()
        }
        #endif
    }

    private func clearWidget() {
        #if os(iOS)
        guard !isDemo else { return }
        let writer = widgetWriter
        Task {
            await writer.clear()
            WidgetCenter.shared.reloadAllTimelines()
        }
        #endif
    }

    func login(uid: String, password: String) async throws {
        let credentials = Credentials(uid: uid, password: password)
        let session = try await client.login(credentials)
        try KeychainStore.save(credentials)
        isParentLogin = ParentCode.isParent(uid)
        snapshot = Snapshot()
        snapshot.studentName = session.displayName
        phase = defaults.bool(forKey: Prefs.onboardingDone) ? .ready : .calendarOnboarding
        startScheduler()
        await refresh()
    }

    func finishCalendarOnboarding(enableSync: Bool) async {
        defaults.set(enableSync, forKey: Prefs.calendarSyncEnabled)
        defaults.set(true, forKey: Prefs.onboardingDone)
        phase = .ready
        if enableSync { await syncCalendar() }
    }

    func logout(removeCalendars: Bool) async {
        if isDemo {
            loadDemo()
            return
        }
        stopScheduler()
        await client.logout()
        await libretto.setCredentials(nil)
        await libretto.useWebSession(nil)
        forgetCIESession()
        parentCredentials = nil
        KeychainStore.delete(service: "ClasseViva.parent")
        librettoConfig = nil
        justifications = []
        KeychainStore.delete()
        SnapshotStore.clear()
        #if os(iOS)
        NotificationLedgerStore.clear()
        LocalNotifications.removeAll()
        #endif
        timetableChoice = nil
        clearWidget()
        if removeCalendars, calendar.hasAccess { try? await calendar.removeCalendars() }
        defaults.removeObject(forKey: Prefs.onboardingDone)
        snapshot = Snapshot()
        isParentLogin = false
        lastSyncReport = nil
        lastError = nil
        section = .tomorrow
        resetFocusDay()
        phase = .loggedOut
    }

    // MARK: Dati

    func refresh() async {
        guard !isDemo, !isRefreshing, phase == .ready || phase == .calendarOnboarding else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let now = Date.now
        let range = CVDate.agendaRange(now: now)
        let yearStart = CVDate.schoolYearStart(containing: now)

        do {
            async let agenda = client.agenda(from: range.start, to: range.end)
            async let grades = client.grades()
            async let absences = client.absences()
            async let lessons = try? client.lessons(from: yearStart, to: now)
            async let notices = client.noticeboard()
            async let periods = client.periods()
            async let card = try? client.card()
            async let notes = try? client.notes()
            async let documents = try? client.documents()

            var next = snapshot
            next.agenda = try await agenda.sorted { ($0.begin ?? .distantPast) < ($1.begin ?? .distantPast) }
            next.grades = try await grades.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            next.absences = try await absences.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            if let lessons = await lessons { next.yearLessons = lessons }
            next.notices = try await notices.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            next.periods = try await periods
            if let card = await card { next.card = card }
            if let notes = await notes {
                // Il testo di una nota aperta dall'app resta anche se l'elenco lo manda vuoto.
                let known = Dictionary(next.notes.map { ($0.evtId, $0.evtText) }, uniquingKeysWith: { a, _ in a })
                next.notes = notes.map { note in
                    var note = note
                    if note.text.isEmpty, let text = known[note.evtId] ?? nil { note.evtText = text }
                    return note
                }
            }
            if let documents = await documents {
                next.documents = documents.documents
                next.schoolReports = documents.reports
            }
            if let session = await client.session, !session.displayName.isEmpty {
                next.studentName = session.displayName
            }
            await updateTimetable(in: &next)
            next.updatedAt = now
            snapshot = next
            persist(next)
            #if os(iOS)
            await deliverNotifications(for: next)
            #endif
            lastError = nil
            await loadNoticeReplies()
            await refreshOfficialHours()
        } catch {
            Log.write(.app, .error, "aggiornamento fallito: \(error.localizedDescription)")
            lastError = error.localizedDescription
            if case ClasseVivaError.invalidCredentials = error {
                await logout(removeCalendars: false)
                lastError = error.localizedDescription
                return
            }
        }

        await refreshClassroom()
        if phase == .ready { await syncCalendar() }
    }

    /// Totale ufficiale di ore di assenza dal registro web (scheda Sintetica). Non fa mai fallire `refresh()`:
    /// se la pagina non risponde, non è più valida o non contiene il numero, resta l'ultimo valore ufficiale
    /// (con la sua data), mai 0 né una stima. Non si legge in demo né con l'account genitore (non verificato).
    private func refreshOfficialHours() async {
        guard !isDemo, parentCredentials == nil, let credentials = KeychainStore.load(), !isParentLogin,
              let studentId = await client.session?.studentId else { return }
        // Con CIE/SPID vale la sessione del sito e `LibrettoWebClient` non rifà mai il login con la password.
        await libretto.useWebSession(cieSession)
        await libretto.setCredentials(credentials)
        do {
            guard let official = try await libretto.officialAbsenceHours() else { return }
            // Nel frattempo c'è stato un logout o un cambio di account: il valore non è più di questo studente.
            guard phase == .ready || phase == .calendarOnboarding,
                  await client.session?.studentId == studentId else { return }
            var next = snapshot
            next.officialAbsenceHours = official
            snapshot = next
            persist(next)
        } catch {
            Log.write(.app, .error, "ore di assenza ufficiali: \(error.localizedDescription)")
        }
    }

    /// Orario dalle circolari in bacheca (PDF), per la classe dello studente. Un orario salvato di un'altra classe
    /// (cambio d'anno) si scarta subito; se la classe non si trova o è ambigua resta lo stato, e lo studente sceglie.
    private func updateTimetable(in next: inout Snapshot) async {
        guard let classDesc = next.classDesc else { return }
        // La scelta a mano vale solo per la classe con cui è stata fatta.
        if timetableChoice != nil, TimetableClassChoice.validated(timetableChoice, for: classDesc) == nil {
            timetableChoice = nil
        }
        if let saved = next.timetable, !saved.belongs(to: classDesc, choice: timetableChoice) {
            Log.write(.app, .info, "orario salvato di un'altra classe: scartato")
            next.timetable = nil
            next.timetableStatus = nil
            next.timetableLabels = []
        }
        guard let search = await searchTimetable(notices: next.notices, classDesc: classDesc,
                                                 choice: timetableChoice?.label) else { return }
        let status = search.status
        next.timetableStatus = status
        if !search.labels.isEmpty { next.timetableLabels = search.labels }
        switch status {
        case .ok:
            next.timetable = search.timetable
        case .classNotFound, .ambiguous:
            // Il PDF più recente non ha (con certezza) la classe: meglio nessun orario che quello di un'altra classe.
            next.timetable = nil
        case .noNotice, .unreadable:
            break // si tiene l'orario salvato, se c'è
        }
    }

    /// Prova i PDF candidati dal più recente finché trova la classe. `nil` se un download non è riuscito e
    /// la classe non si è trovata: si riproverà al prossimo aggiornamento, senza toccare quello che c'è.
    private func searchTimetable(notices: [Notice], classDesc: String, choice: String?) async -> TimetableSearch? {
        var search = TimetableSearch(classDesc: classDesc, choice: choice)
        var downloadFailed = false
        for candidate in TimetableSource.candidates(in: notices) {
            let file: URL?
            do {
                file = try await TimetableSource.fetch(candidate.notice, candidate.attachment, client: client)
            } catch {
                Log.write(.app, .error, "allegato orario non scaricato: \(error.localizedDescription)")
                downloadFailed = true
                continue
            }
            var document: TimetableDocument?
            if let file {
                // Lettura del PDF fuori dal thread principale: sull'iPhone bloccava l'interfaccia per secondi.
                document = try? await Task.detached(priority: .utility) { try TimetableParser.read(url: file) }.value
            }
            if search.consider(document) { break }
        }
        let status = search.status
        switch status {
        case .ok, .ambiguous: break
        case .classNotFound, .unreadable, .noNotice:
            // La classe poteva essere proprio nell'allegato non scaricato.
            if downloadFailed { return nil }
        }
        if let timetable = search.timetable {
            Log.write(.app, .info, "orario: \(timetable.weeklyHours) ore")
        } else {
            Log.write(.app, .error, "orario non disponibile: \(status.logLabel)")
        }
        return search
    }

    /// Classe dell'orario scelta dallo studente (`nil` = di nuovo automatica); rilegge subito i PDF già in cache.
    func chooseTimetableClass(_ label: String?) async {
        guard !isDemo, let classDesc = snapshot.classDesc else { return }
        timetableChoice = label.map { TimetableClassChoice(label: $0, classDesc: classDesc) }
        isLoadingTimetable = true
        defer { isLoadingTimetable = false }
        var next = snapshot
        await updateTimetable(in: &next)
        snapshot = next
        persist(next)
    }

    private func rebuildDerived() {
        resolver = SubjectResolver(timetable: snapshot.timetable, lessons: snapshot.yearLessons)
        let classDesc = snapshot.classDesc
        // L'orario di un'altra classe non dice quali ore ha perso lo studente (la riga scelta a mano invece vale).
        let classTimetable = snapshot.timetable.flatMap { timetable -> Timetable? in
            guard let classDesc else { return timetable }
            return timetable.belongs(to: classDesc, choice: timetableChoice) ? timetable : nil
        }
        let leaves = ircChoice == .leaves
        absenceStats = AbsenceStats(absences: snapshot.absences, lessons: snapshot.yearLessons, timetable: classTimetable,
                                    excludingReligion: leaves)
        subjectCache = [:]
        let cal = CVDate.calendar
        agendaByDay = Dictionary(grouping: snapshot.agenda.filter { $0.begin != nil }) { cal.startOfDay(for: $0.begin!) }
        tasksByDay = Dictionary(grouping: snapshot.classroom.filter { $0.dueDay != nil }) { $0.dueDay! }
        let timetable = snapshot.timetable
        let showSupport = showSupportLessons
        signedByDay = Dictionary(grouping: snapshot.yearLessons.filter { $0.date != nil && (showSupport || !$0.isSupport) }) {
            cal.startOfDay(for: $0.date!)
        }
        absencesByDay = Dictionary(grouping: snapshot.absences.filter { $0.date != nil }) { cal.startOfDay(for: $0.date!) }
        lessonsByDay = Dictionary(uniqueKeysWithValues: signedByDay.map { day, lessons in
            (day, DayLessons.build(signed: lessons, timetable: timetable, weekday: cal.component(.weekday, from: day)))
        })
    }

    /// Materia di un'annotazione (ricavata da docente e orario), memorizzata.
    func subject(for event: AgendaEvent) -> String? {
        if let cached = subjectCache[event.evtId] { return cached.isEmpty ? nil : cached }
        let subject = resolver.subject(for: event)
        subjectCache[event.evtId] = subject ?? ""
        return subject
    }

    func syncCalendar() async {
        guard !isDemo || isAutotest, defaults.bool(forKey: Prefs.calendarSyncEnabled), !snapshot.agenda.isEmpty else { return }
        // Permesso mai chiesto (o azzerato da macOS dopo un aggiornamento dell'app): si chiede ora.
        if !calendar.hasAccess, !calendar.accessWasDenied {
            _ = await calendar.requestAccess()
        }
        guard calendar.hasAccess else {
            calendarError = calendar.accessWasDenied ? CalendarSyncError.accessDenied.localizedDescription : nil
            return
        }
        let range = CVDate.agendaRange()
        let end = CVDate.calendar.date(byAdding: .day, value: 1, to: range.end)!
        let options = syncOptions
        let resolver = self.resolver
        let agenda = snapshot.agenda
        let tasks = classroomTasksForSync
        // Anche la preparazione (materie, hash) fuori dal thread principale.
        let specs = await Task.detached(priority: .utility) {
            SyncPlanner.specs(from: agenda, options: options) { resolver.subject(for: $0) }
                + SyncPlanner.specs(from: tasks, options: options)
        }.value
        do {
            lastSyncReport = try await calendar.sync(
                specs,
                window: DateInterval(start: range.start, end: end),
                options: options,
                sourceID: defaults.string(forKey: Prefs.calendarSourceID))
            calendarError = nil
        } catch {
            Log.write(.sync, .error, "sync calendario fallita: \(error.localizedDescription)")
            calendarError = error.localizedDescription
        }
    }

    /// I compiti segnati come fatti nell'app compaiono come fatti anche nel Calendario.
    private var classroomTasksForSync: [ClassroomTask] {
        snapshot.classroom.map { task in
            guard doneTasks.contains(task.id), !task.isDone else { return task }
            return ClassroomTask(id: task.id, courseId: task.courseId, courseName: task.courseName, title: task.title,
                                 details: task.details, due: task.due, hasDueTime: task.hasDueTime, link: task.link,
                                 state: .turnedIn, late: task.late, maxPoints: task.maxPoints, grade: task.grade)
        }
    }

    private var syncOptions: SyncOptions {
        let hour = defaults.integer(forKey: Prefs.homeworkReminderHour)
        let minutes = defaults.integer(forKey: Prefs.eventReminderMinutes)
        return SyncOptions(
            includeHomework: defaults.bool(forKey: Prefs.includeHomework),
            homeworkReminderHour: hour >= 0 ? hour : nil,
            eventReminderMinutes: minutes >= 0 ? minutes : nil)
    }

    #if os(macOS)
    /// Aggiornamento ogni 30 minuti finché l'app è aperta (anche senza finestre).
    private func startScheduler() {
        guard scheduler == nil else { return }
        let activity = NSBackgroundActivityScheduler(identifier: "ClasseViva.refresh")
        activity.repeats = true
        activity.interval = 30 * 60
        activity.tolerance = 5 * 60
        activity.qualityOfService = .utility
        activity.schedule { [weak self] completion in
            Task { @MainActor in
                await self?.refresh()
                completion(.finished)
            }
        }
        scheduler = activity
    }

    private func stopScheduler() {
        scheduler?.invalidate()
        scheduler = nil
    }
    #else
    /// Deve coincidere con `BGTaskSchedulerPermittedIdentifiers` in Info.plist.
    static let backgroundRefreshID = "local.classeviva.refresh"

    private func startScheduler() { scheduleBackgroundRefresh() }

    private func stopScheduler() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.backgroundRefreshID)
    }

    /// Non prima di 2 ore (poi decide iOS): abbastanza spesso per le notifiche di voti, note e circolari.
    func scheduleBackgroundRefresh() {
        guard !isDemo, phase == .ready else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundRefreshID)
        request.earliestBeginDate = .now.addingTimeInterval(2 * 60 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            Log.write(.app, .error, "aggiornamento in background non programmato: \(error.localizedDescription)")
        }
    }

    func backgroundRefresh() async {
        if phase == .launching {
            await bootstrap()
        } else {
            await refresh()
        }
        // iOS sospende l'app appena il compito finisce: lo snapshot deve essere già scritto.
        await waitForPendingSave()
        scheduleBackgroundRefresh()
    }

    /// Tornando all'app: aggiorna se i dati hanno più di 10 minuti.
    func refreshIfStale() async {
        guard phase == .ready else { return }
        if let updated = snapshot.updatedAt, Date.now.timeIntervalSince(updated) < 10 * 60 { return }
        await refresh()
    }

    // MARK: Notifiche

    var notificationPrefs: NotificationPrefs {
        NotificationPrefs(grades: defaults.bool(forKey: Prefs.notifyGrades),
                          notes: defaults.bool(forKey: Prefs.notifyNotes),
                          notices: defaults.bool(forKey: Prefs.notifyNotices),
                          tests: defaults.bool(forKey: Prefs.notifyTests))
    }

    /// Il permesso si chiede una volta, la prima volta che l'app è pronta (mai in demo o nell'autotest).
    func requestNotificationPermission() async {
        guard !isDemo, phase == .ready else { return }
        if await LocalNotifications.requestAuthorizationIfNeeded() {
            await rescheduleTestReminders()
        }
    }

    /// Dopo un aggiornamento riuscito: novità rispetto al registro e promemoria delle verifiche.
    private func deliverNotifications(for snapshot: Snapshot) async {
        guard !isDemo else { return }
        let ledger = NotificationLedgerStore.load()
        let news = NotificationPlanner.news(snapshot: snapshot, ledger: ledger, prefs: notificationPrefs)
        if news.ledger != ledger { NotificationLedgerStore.save(news.ledger) }
        if !news.alerts.isEmpty { await LocalNotifications.post(news.alerts) }
        await rescheduleTestReminders()
    }

    /// Ricalcola i promemoria delle verifiche (anche quando si cambia l'interruttore nelle Impostazioni).
    func rescheduleTestReminders() async {
        guard !isDemo, phase == .ready || phase == .calendarOnboarding else { return }
        let resolver = self.resolver
        let reminders = NotificationPlanner.testReminders(agenda: snapshot.agenda, prefs: notificationPrefs, now: .now) {
            resolver.subject(for: $0)
        }
        await LocalNotifications.replaceTestReminders(with: reminders)
    }

    /// Tocco su una notifica: la sezione giusta; per una verifica il giorno della verifica.
    func open(_ kind: LocalAlert.Kind, identifier: String) {
        switch kind {
        case .grade: section = .grades
        case .note: section = .notes
        case .notice: section = .noticeboard
        case .test:
            section = .tomorrow
            let day = NotificationPlanner.testDay(fromIdentifier: identifier)
            focusDay = day.map { CVDate.calendar.isDateInToday($0) } == true ? .today : .nextSchoolDay
        }
        // Il ritorno in primo piano non deve rimettere il giorno di prima.
        backgroundedAt = nil
    }
    #endif

    // MARK: Google Classroom

    var googleClientID: String? {
        defaults.string(forKey: Prefs.googleClientID)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    /// Solo per client non iOS (es. "App desktop"); vuoto per i client iOS.
    var googleClientSecret: String? {
        defaults.string(forKey: Prefs.googleClientSecret)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    var isClassroomConnected: Bool { classroom != nil || isDemo }

    /// Primo passo del collegamento: l'URL da aprire nella finestra di accesso di Google.
    func classroomRequest() throws -> GoogleOAuth.Request {
        guard let clientID = googleClientID else { throw GoogleAuthError.missingClientID }
        return try GoogleOAuth.makeRequest(clientID: clientID)
    }

    /// Secondo passo: Google ha rediretto all'app con il codice.
    func finishClassroomLogin(callback: URL, request: GoogleOAuth.Request) async {
        guard let clientID = googleClientID else { return }
        do {
            let tokens = try await GoogleOAuth.finish(callback: callback, request: request,
                                                      clientID: clientID, clientSecret: googleClientSecret)
            GoogleOAuth.store(tokens)
            classroom = ClassroomClient(clientID: clientID, clientSecret: googleClientSecret, tokens: tokens)
            classroomEmail = tokens.email
            classroomError = nil
            await refreshClassroom()
            await syncCalendar()
        } catch {
            classroomError = error.localizedDescription
        }
    }

    func disconnectClassroom() async {
        GoogleOAuth.forget()
        classroom = nil
        classroomEmail = nil
        snapshot.classroom = []
        snapshot.classroomUpdatedAt = nil
        persist(snapshot)
        await syncCalendar()
    }

    func refreshClassroom() async {
        guard !isDemo, let classroom else { return }
        let since = CVDate.calendar.date(byAdding: .day, value: -30, to: CVDate.calendar.startOfDay(for: .now))!
        do {
            let tasks = try await classroom.tasks(since: since)
            snapshot.classroom = tasks
            snapshot.classroomUpdatedAt = .now
            persist(snapshot)
            classroomError = nil
            Log.write(.app, .info, "classroom: \(tasks.count) compiti")
        } catch GoogleAuthError.notConnected {
            // Accesso revocato: si ricollega da capo.
            GoogleOAuth.forget()
            self.classroom = nil
            classroomError = "L'accesso a Classroom è scaduto o è stato revocato. Collegalo di nuovo."
        } catch {
            classroomError = error.localizedDescription
        }
    }

    // MARK: Presa visione e adesione

    /// Voti senza religione: la sezione Voti e le medie la escludono sempre (si valuta con un giudizio).
    var grades: [Grade] { snapshot.grades.filter { !SubjectNames.isReligion($0.subject) } }

    /// Ancora da confermare: manca la presa visione (o l'adesione, se è l'unica cosa che la circolare chiede).
    func needsConfirmation(_ notice: Notice) -> Bool {
        let reply = snapshot.noticeReplies[notice.pubId]
        // L'adesione è una scelta: conta come "da confermare" solo quando la circolare chiede soltanto quella.
        if notice.needSign == true { return reply?.replSign != true }
        return notice.needJoin == true && reply?.replJoin != true
    }

    var noticesToConfirm: [Notice] { snapshot.notices.filter(needsConfirmation) }

    /// Le risposte già date arrivano solo aprendo la comunicazione, che la segna come letta: si chiedono
    /// quindi soltanto per quelle già lette (le altre restano "da confermare" finché non le si apre).
    private func loadNoticeReplies() async {
        guard !isDemo else { return }
        let pending = snapshot.notices.filter { $0.asksConfirmation && $0.isRead && needsConfirmation($0) }.prefix(15)
        guard !pending.isEmpty else { return }
        var replies = snapshot.noticeReplies
        for notice in pending {
            if let reply = try? await client.reply(to: notice) { replies[notice.pubId] = reply }
        }
        guard replies != snapshot.noticeReplies else { return }
        snapshot.noticeReplies = replies
        persist(snapshot)
    }

    /// Conferma presa visione o adesione. Nella demo resta tutto nell'app.
    func answer(_ notice: Notice, with answer: ClasseVivaClient.NoticeAnswer) async throws {
        let reply: NoticeReply
        if isDemo {
            var local = snapshot.noticeReplies[notice.pubId] ?? NoticeReply()
            switch answer {
            case .sign(let accept): local.replSign = accept
            case .join: local.replJoin = true
            }
            reply = local
        } else {
            reply = try await client.answer(notice, with: answer)
        }
        snapshot.noticeReplies[notice.pubId] = reply
        if let index = snapshot.notices.firstIndex(where: { $0.pubId == notice.pubId }) {
            snapshot.notices[index].readStatus = true
        }
        persist(snapshot)
    }

    // MARK: Note

    var unreadNotes: Int { snapshot.notes.filter { !$0.isRead }.count }

    /// Apre la nota sul registro (risulta letta, come dal sito) e ne tiene il testo.
    func read(_ note: DisciplinaryNote) async throws {
        var text: String?
        if !isDemo { text = try await client.read(note) }
        guard let index = snapshot.notes.firstIndex(where: { $0.evtId == note.evtId }) else { return }
        snapshot.notes[index].readStatus = true
        if let text { snapshot.notes[index].evtText = text }
        persist(snapshot)
    }

    /// Aprendo un allegato il server segna la circolare come letta: lo si rispecchia subito.
    func markNoticeRead(_ notice: Notice) {
        guard let index = snapshot.notices.firstIndex(where: { $0.pubId == notice.pubId }),
              !snapshot.notices[index].isRead else { return }
        snapshot.notices[index].readStatus = true
        persist(snapshot)
    }

    // MARK: Libretto web

    enum JustificationState: Equatable {
        case justified, pending, rejected(String?), toJustify
    }

    func justificationState(_ absence: Absence) -> JustificationState {
        if absence.isJustified == true { return .justified }
        if let sent = justifications.first(where: { $0.covers(absence) }) {
            return sent.isRejected ? .rejected(sent.rejectReason) : .pending
        }
        if absence.webJustifStatus == 1 { return .pending }
        return absence.isJustified == false ? .toJustify : .justified
    }

    /// Si può giustificare dall'app: la scuola usa il libretto web e permette questo tipo di evento.
    func canJustify(_ absence: Absence) -> Bool {
        guard let config = librettoConfig, let kind = JustificationKind(absence.kind), config.allows(kind) else { return false }
        switch justificationState(absence) {
        case .toJustify, .rejected: return true
        case .justified, .pending: return false
        }
    }

    func justification(for absence: Absence) -> LibrettoJustification? {
        justifications.first { $0.covers(absence) }
    }

    enum SentJustificationStatus: Equatable {
        case pending, approved, rejected(String?)
    }

    /// Approvata quando l'evento corrispondente risulta giustificato sul registro.
    func status(of justification: LibrettoJustification) -> SentJustificationStatus {
        if justification.isRejected { return .rejected(justification.rejectReason) }
        if snapshot.absences.contains(where: { justification.covers($0) && $0.isJustified == true }) { return .approved }
        return .pending
    }

    /// Le più recenti (e quelle in anticipo) in cima.
    var sortedJustifications: [LibrettoJustification] {
        justifications.sorted { ($0.startDate ?? .distantPast, $0.id) > ($1.startDate ?? .distantPast, $1.id) }
    }

    /// Il libretto web è attivo per questo account: si possono creare giustificazioni.
    var canCreateJustifications: Bool {
        guard let config = librettoConfig else { return false }
        return JustificationKind.allCases.contains(where: config.allows)
    }

    /// Configurazione e giustificazioni inviate. Si carica aprendo Assenze (fa un login web a parte).
    func loadLibretto() async {
        if isDemo {
            librettoConfig = DemoData.librettoConfig
            if justifications.isEmpty { justifications = DemoData.justifications() }
            return
        }
        guard let credentials = KeychainStore.load(), let studentId = await client.session?.studentId else { return }
        // Prima l'accesso CIE, poi l'account genitore, infine le credenziali dello studente.
        await libretto.useWebSession(cieSession)
        await libretto.setCredentials(parentCredentials ?? credentials)
        do {
            let config = try await libretto.config(studentId: studentId)
            librettoConfig = config
            justifications = (try? await libretto.justifications(studentId: studentId)) ?? justifications
            librettoError = nil
        } catch LibrettoError.webSessionExpired {
            forgetCIESession()
            librettoConfig = nil
            librettoError = LibrettoError.webSessionExpired.localizedDescription
        } catch {
            Log.write(.app, .error, "libretto web: \(error.localizedDescription)")
            librettoConfig = nil
            librettoError = error.localizedDescription
        }
    }

    // MARK: Accesso al libretto web: CIE o account genitore

    enum LibrettoAccess: Equatable {
        case student, parent(String), cie
    }

    var librettoAccess: LibrettoAccess {
        if cieSession != nil { return .cie }
        if let parentCredentials { return .parent(parentCredentials.uid) }
        return .student
    }

    /// Credenziali del genitore, usate solo per il libretto web (il resto dell'app resta allo studente).
    private(set) var parentCredentials: Credentials? = KeychainStore.load(Credentials.self, service: "ClasseViva.parent")

    /// Prova l'account genitore sul libretto; se non risponde non lo tiene.
    func useParentAccount(_ credentials: Credentials) async -> Bool {
        let previous = parentCredentials
        parentCredentials = credentials
        await loadLibretto()
        if librettoConfig != nil {
            try? KeychainStore.save(credentials, service: "ClasseViva.parent")
            return true
        }
        parentCredentials = previous
        let error = librettoError
        await loadLibretto()
        librettoError = error
        return false
    }

    func signOutParent() async {
        parentCredentials = nil
        KeychainStore.delete(service: "ClasseViva.parent")
        await loadLibretto()
    }

    /// Sessione del sito ottenuta con CIE: da studente, con la password il libretto non è disponibile,
    /// con la CIE sì. Salvata nel Portachiavi, la si usa finché ClasseViva la accetta.
    private(set) var cieSession: [WebSessionCookie]? = KeychainStore.load([WebSessionCookie].self, service: "ClasseViva.cie")
    var hasCIESession: Bool { cieSession != nil }

    /// Con l'accesso attuale il libretto non c'è (o non permette nulla): si propongono CIE e genitore.
    var shouldOfferLibrettoLogin: Bool { !isDemo && !canCreateJustifications }

    func useCIESession(_ session: [WebSessionCookie]) async {
        cieSession = session
        try? KeychainStore.save(session, service: "ClasseViva.cie")
        await loadLibretto()
    }

    func signOutCIE() async {
        forgetCIESession()
        await loadLibretto()
    }

    private func forgetCIESession() {
        cieSession = nil
        KeychainStore.delete(service: "ClasseViva.cie")
    }

    func submitJustification(_ request: JustificationRequest) async throws {
        if isDemo {
            justifications.append(DemoData.justification(for: request, id: 990_000 + justifications.count))
            return
        }
        guard let studentId = await client.session?.studentId else { throw ClasseVivaError.notLoggedIn }
        try await libretto.submit(request, studentId: studentId)
        await reloadAfterJustification(studentId: studentId)
    }

    func deleteJustification(_ justification: LibrettoJustification) async throws {
        if isDemo {
            justifications.removeAll { $0.id == justification.id }
            return
        }
        guard let studentId = await client.session?.studentId else { throw ClasseVivaError.notLoggedIn }
        try await libretto.delete(id: justification.id, studentId: studentId)
        await reloadAfterJustification(studentId: studentId)
    }

    private func reloadAfterJustification(studentId: String) async {
        justifications = (try? await libretto.justifications(studentId: studentId)) ?? justifications
        if let absences = try? await client.absences() {
            snapshot.absences = absences.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            persist(snapshot)
        }
    }

    // MARK: Compiti

    func isDone(_ task: ClassroomTask) -> Bool { task.isDone || doneTasks.contains(task.id) }

    func toggleDone(_ task: ClassroomTask) {
        if doneTasks.contains(task.id) { doneTasks.remove(task.id) } else { doneTasks.insert(task.id) }
        guard !isDemo else { return }
        defaults.set(Array(doneTasks), forKey: Prefs.doneHomework)
        Task { await syncCalendar() }
    }

    func tasks(dueOn day: Date) -> [ClassroomTask] {
        tasksByDay[CVDate.calendar.startOfDay(for: day)] ?? []
    }

    /// Scaduti e non consegnati.
    var missingTasks: [ClassroomTask] {
        let today = CVDate.calendar.startOfDay(for: .now)
        return snapshot.classroom.filter { !isDone($0) && ($0.dueDay.map { $0 < today } ?? false) }
    }

    #if os(macOS)
    // MARK: Apri al login

    var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                lastError = "Impossibile modificare l'apertura al login: \(error.localizedDescription)"
            }
        }
    }
    #endif

    // MARK: Viste derivate

    /// Giorni di scuola secondo l'orario (lun–ven se l'orario non c'è).
    var schoolWeekdays: [Int] {
        SchoolDays.weekdays(fromTimetable: snapshot.timetable?.weekdays ?? [])
    }

    /// Il prossimo giorno di lezione: domani, ma il venerdì sera si guarda al lunedì.
    var nextSchoolDay: Date { schoolDay(after: .now) }

    func schoolDay(after date: Date) -> Date {
        SchoolDays.schoolDay(after: date, weekdays: schoolWeekdays, calendar: CVDate.calendar)
    }

    /// Il giorno mostrato nella prima pagina.
    var shownDay: Date {
        focusDay == .today ? CVDate.calendar.startOfDay(for: .now) : nextSchoolDay
    }

    /// Oggi è un giorno di lezione secondo l'orario.
    var isSchoolDayToday: Bool {
        SchoolDays.isSchoolDay(.now, weekdays: schoolWeekdays, calendar: CVDate.calendar)
    }

    /// "Oggi", "Domani" oppure il nome del giorno ("Lunedì") quando il prossimo giorno di scuola non è domani.
    var focusTitle: String {
        focusDay == .today ? "Oggi" : nextSchoolDayTitle
    }

    /// "Domani", oppure il nome del giorno (il venerdì "Lunedì").
    var nextSchoolDayTitle: String {
        let day = nextSchoolDay
        return CVDate.calendar.isDateInTomorrow(day) ? "Domani" : Fmt.weekday(day)
    }

    /// Su iPhone e iPad: Oggi nei giorni di scuola (anche dopo l'ultima ora), altrimenti il prossimo giorno di scuola.
    func resetFocusDay() {
        #if os(iOS)
        focusDay = SchoolDays.defaultFocus(now: .now, weekdays: schoolWeekdays, calendar: CVDate.calendar)
        #endif
    }

    /// Quando l'app è andata in background l'ultima volta (per ricalcolare il giorno al ritorno).
    @ObservationIgnored var backgroundedAt: Date?

    /// Al ritorno in primo piano: ricalcola il giorno dopo più di 10 minuti o se nel frattempo è cambiata la data,
    /// così un salto veloce in un'altra app non annulla la scelta fatta con il menu.
    func resetFocusDayIfStale(now: Date = .now) {
        guard let since = backgroundedAt else { return }
        backgroundedAt = nil
        if now.timeIntervalSince(since) > 600 || !CVDate.calendar.isDate(since, inSameDayAs: now) {
            resetFocusDay()
        }
    }

    /// Passa da Oggi al prossimo giorno di scuola e viceversa (menu a tendina; l'animazione la sceglie la vista).
    func toggleFocusDay() {
        focusDay = focusDay == .today ? .nextSchoolDay : .today
    }

    /// Ora di uscita scritta nella giustificazione di un'uscita anticipata, se c'è.
    func exitTime(of absence: Absence) -> String? {
        guard absence.kind == .exit else { return nil }
        return justifications.first { $0.covers(absence) && !$0.isRejected }?.clockTime
    }

    /// Assenze, ritardi e uscite di un giorno.
    func absences(on day: Date) -> [Absence] {
        absencesByDay[CVDate.calendar.startOfDay(for: day)] ?? []
    }

    /// Le ore di lezione di un giorno: quelle firmate e, da oggi in poi, quelle che l'orario prevede ancora.
    func lessons(on day: Date) -> [DayLesson] {
        let cal = CVDate.calendar
        let day = cal.startOfDay(for: day)
        let weekday = cal.component(.weekday, from: day)
        let signed = lessonsByDay[day] ?? []
        // Le ore non firmate si mostrano in grigio da oggi in poi, e nei giorni passati con almeno una firma
        // (un docente che non ha ancora firmato). Un giorno passato senza firme resta vuoto: festa, gita, sciopero.
        guard day >= cal.startOfDay(for: .now) || !signed.isEmpty, let timetable = snapshot.timetable else { return signed }
        let planned = timetable.slots(on: weekday)
        guard !planned.isEmpty else { return signed }
        return DayLessons.build(signed: signedByDay[day] ?? [], planned: planned, timetable: timetable, weekday: weekday)
    }

    func items(on day: Date) -> [AgendaEvent] {
        agendaByDay[CVDate.calendar.startOfDay(for: day)] ?? []
    }

    var studentFirstName: String {
        snapshot.card?.firstName?.localizedCapitalized
            ?? snapshot.studentName?.split(separator: " ").first.map(String.init) ?? ""
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
