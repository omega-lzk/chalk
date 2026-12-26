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

/// Dove si scrivono gli eventi. Google Calendar solo su iPhone e iPad.
enum CalendarDestination: String {
    case apple, google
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
    /// Funzioni Google in uso (vedi `AppState.savedGoogleFeatures`).
    static let googleFeatures = "googleFeatures"
    #if os(iOS)
    static let calendarDestination = "calendarDestination" // "apple" (predefinito) o "google"
    #endif
    static let ircChoice = ReligionQuestion.choiceKey
    static let showSupportLessons = "showSupportLessons"
    // Notifiche (solo iPhone e iPad)
    static let notifyGrades = "notifyGrades"
    static let notifyNotes = "notifyNotes"
    static let notifyNotices = "notifyNotices"
    static let notifyTests = "notifyTests"
    static let notifyHideDetails = "notifyHideDetails"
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
            notifyTests: true,
            notifyHideDetails: false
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
    /// Cambia a ogni uscita: un aggiornamento partito prima non scrive i dati di chi è uscito (vedi `refresh()`).
    @ObservationIgnored private var accountEpoch = 0
    /// Un `refresh()` chiesto mentre ne girava già uno (vedi il `defer` di `refresh()`).
    @ObservationIgnored private var refreshMissed = false
    var lastError: String?
    var lastSyncReport: SyncReport?
    var calendarError: String?
    /// La sincronizzazione del calendario in corso: una alla volta (vedi `syncCalendar()`).
    @ObservationIgnored private var calendarSyncTask: Task<Void, Never>?
    /// Richiesta arrivata durante una sincronizzazione: finita quella, se ne fa un'altra sola.
    @ObservationIgnored private var calendarSyncAgain = false
    #if os(iOS)
    /// Dove è riuscita l'ultima sincronizzazione: cambiando posto, da quello vecchio si tolgono i calendari
    /// solo dopo una sincronizzazione riuscita nel nuovo (vedi `setCalendarDestination`).
    @ObservationIgnored private var lastSyncedDestination: CalendarDestination?
    /// Durante l'uscita nessuna sincronizzazione (vedi `logout`).
    @ObservationIgnored private var isLoggingOut = false
    /// Quando ClasseViva ha rifiutato la password salvata (vedi `refresh()`); `nil` appena un accesso riesce.
    @ObservationIgnored private var passwordRejectedAt: Date?
    #endif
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

    // Google Calendar: lo stesso accesso Google di Classroom. Usati solo su iPhone e iPad (su Mac restano nil);
    // dichiarati fuori da `#if` perché l'osservazione delle viste li segua di sicuro.
    /// Account Google con cui il Calendario è collegato.
    private(set) var googleEmail: String?
    /// Errore dell'ultimo accesso a Google fatto dalla scheda del Calendario.
    var googleError: String?
    private var googleCalendar: GoogleCalendarClient?

    // Libretto web (giustificazioni online)
    let libretto = LibrettoWebClient()
    var librettoConfig: LibrettoConfig?
    var justifications: [LibrettoJustification] = []
    var librettoError: String?

    // Dati derivati, ricalcolati quando cambia lo snapshot.
    private(set) var resolver = SubjectResolver(timetable: nil, lessons: [])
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
    /// I voti per giorno (senza annullati né Religione), per Agenda e Oggi.
    private var gradesByDay: [Date: [Grade]] = [:]
    /// La materia che la pagina Voti deve aprire appena compare (si azzera quando l'ha aperta).
    var pendingGradesSubject: String?
    @ObservationIgnored private var subjectCache: [Int: String] = [:]

    #if os(iOS)
    let client = ClasseVivaClient(retryDelays: [.milliseconds(500), .milliseconds(1500)])
    #else
    let client = ClasseVivaClient()
    #endif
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
        // Solo le funzioni in uso e permesse dal token (un token di solo Calendario non collega Classroom).
        if let tokens = GoogleOAuth.storedTokens(), let clientID = googleClientID {
            useGoogleTokens(tokens, clientID: clientID, features: savedGoogleFeatures)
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
        #if os(iOS)
        KeychainStore.restrictToThisDevice()
        #endif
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
        #if os(iOS)
        googleEmail = classroomEmail
        #endif
        section = Self.launchSection ?? .tomorrow
        resetFocusDay()
        // L'autotest parte dalla schermata del Calendario, come un primo accesso vero.
        phase = isAutotest ? .calendarOnboarding : .ready
    }

    /// Per l'autotest: salva come dopo un aggiornamento vero.
    func saveSnapshot() { persist(snapshot) }

    /// Salva la cache su disco, tranne in demo (non deve sovrascrivere i dati veri).
    private func persist(_ snapshot: Snapshot) {
        guard !isDemo || isAutotest, phase != .loggedOut else { return }
        #if os(iOS)
        // Durante l'uscita (che può aspettare la sincronizzazione e Google) un aggiornamento ancora in corso
        // non deve riscrivere su disco e nel widget i dati di chi esce, già cancellati.
        if isLoggingOut { return }
        #endif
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
        #if os(iOS)
        passwordRejectedAt = nil
        #endif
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
        #if os(iOS)
        // Una seconda uscita mentre la prima è in corso non fa niente: il suo `defer` azzererebbe il flag della prima.
        guard !isLoggingOut else { return }
        // Da qui nessuna sincronizzazione: mentre si tolgono i calendari li ricreerebbe con i dati di chi esce.
        isLoggingOut = true
        defer { isLoggingOut = false }
        #endif
        accountEpoch += 1
        refreshMissed = false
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
        // Un salvataggio ancora in coda riscriverebbe il file appena cancellato.
        await waitForPendingSave()
        SnapshotStore.clear()
        #if os(iOS)
        NotificationLedgerStore.clear()
        LocalNotifications.removeAll()
        #endif
        timetableChoice = nil
        clearWidget()
        #if os(iOS)
        // I dati di chi esce si azzerano prima di togliere i calendari: non resta niente da riscrivere.
        snapshot = Snapshot()
        lastSyncReport = nil
        var notRemoved: [String] = []
        if removeCalendars {
            // Una sincronizzazione già partita (Apple o Google) può ancora scrivere: la si aspetta, ma non all'infinito.
            await waitForCalendarSync()
            if calendar.hasAccess, let message = await removeAppleCalendars() { notRemoved.append(message) }
            // Anche da Google, finché è ancora collegato (si scollega più sotto).
            if googleCalendar != nil {
                if let message = await removeGoogleCalendars() { notRemoved.append(message) }
            } else if GoogleCalendarSync.hasSavedCalendars() || calendarDestination == .google {
                // Google non collegato (scollegato o accesso revocato): lì possono essere rimasti dei calendari.
                notRemoved.append(Self.notRemovedGoogleNotConnected)
            }
        }
        #else
        if removeCalendars, calendar.hasAccess { try? await calendar.removeCalendars() }
        #endif
        // Google è collegato all'account che esce: chi entra dopo non deve vederne i compiti né usarne i calendari.
        stopUsingGoogle(.classroom)
        #if os(iOS)
        stopUsingGoogle(.calendar)
        defaults.removeObject(forKey: Prefs.calendarDestination)
        #endif
        defaults.removeObject(forKey: Prefs.onboardingDone)
        snapshot = Snapshot()
        isParentLogin = false
        lastSyncReport = nil
        lastError = nil
        #if os(iOS)
        calendarError = nil
        librettoError = nil
        // Calendari rimasti dove non si è riusciti a toglierli: lo dice la schermata di accesso.
        if !notRemoved.isEmpty { lastError = notRemoved.joined(separator: "\n") }
        #endif
        section = .tomorrow
        resetFocusDay()
        phase = .loggedOut
    }

    // MARK: Dati

    func refresh() async {
        guard !isDemo, phase == .ready || phase == .calendarOnboarding else { return }
        guard !isRefreshing else {
            refreshMissed = true
            return
        }
        isRefreshing = true
        refreshMissed = false
        let epoch = accountEpoch
        defer {
            isRefreshing = false
            // Nel frattempo è uscito un account ed è entrato un altro: il suo `refresh()` era uscito subito
            // per `isRefreshing`, quindi lo rifacciamo adesso (solo se qualcuno l'ha chiesto dopo l'uscita).
            if epoch != accountEpoch, refreshMissed, phase == .ready || phase == .calendarOnboarding {
                Task { await self.refresh() }
            }
        }

        let now = Date.now
        let range = CVDate.agendaRange(now: now)
        let yearStart = CVDate.schoolYearStart(containing: now)

        do {
            async let agenda = fetchAgenda(from: range.start, to: range.end)
            async let grades = client.grades()
            async let absences = client.absences()
            async let lessons = try? client.lessons(from: yearStart, to: now)
            async let notices = client.noticeboard()
            async let periods = client.periods()
            async let card = try? client.card()
            async let notes = try? client.notes()
            async let documents = try? client.documents()

            // Una richiesta fallita non butta via le altre: per quella parte resta quello che c'era.
            var next = snapshot
            var failures: [(what: String, error: any Error)] = []
            do {
                next.agenda = try await agenda.sorted { ($0.begin ?? .distantPast) < ($1.begin ?? .distantPast) }
            } catch { failures.append(("agenda", error)) }
            do {
                next.grades = try await grades.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            } catch { failures.append(("voti", error)) }
            do {
                next.absences = try await absences.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            } catch { failures.append(("assenze", error)) }
            if let lessons = await lessons { next.yearLessons = lessons }
            var noticesFailed = false
            do {
                next.notices = try await notices.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
            } catch {
                noticesFailed = true
                failures.append(("bacheca", error))
            }
            do { next.periods = try await periods } catch { failures.append(("periodi", error)) }
            #if os(iOS)
            // Password rifiutata o nessuna risposta utile: l'aggiornamento è fallito davvero.
            if let rejected = failures.first(where: { $0.error as? ClasseVivaError == .invalidCredentials }) {
                throw rejected.error
            }
            if failures.count == 5, let first = failures.first { throw first.error }
            passwordRejectedAt = nil
            #else
            if let first = failures.first { throw first.error }
            #endif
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
            // Senza la bacheca non si può dire che l'orario manchi: resta quello di prima.
            if !noticesFailed { await updateTimetable(in: &next) }
            // La data cambia solo se è arrivato tutto: così tornando nell'app si riprova subito.
            if failures.isEmpty { next.updatedAt = now }
            guard epoch == accountEpoch else { return }
            snapshot = next
            persist(next)
            #if os(iOS)
            // Al primo aggiornamento incompleto no: al successivo le parti mancanti sembrerebbero tutte novità.
            if next.updatedAt != nil { await deliverNotifications(for: next) }
            #endif
            if let first = failures.first {
                let missing = failures.map(\.what).joined(separator: ", ")
                Log.write(.app, .error, "aggiornamento parziale, mancano: \(missing)")
                lastError = "Non aggiornati: \(missing). \(first.error.localizedDescription)"
            } else {
                lastError = nil
            }
            await loadNoticeReplies()
            await refreshOfficialHours()
        } catch {
            guard epoch == accountEpoch else { return }
            Log.write(.app, .error, "aggiornamento fallito: \(error.localizedDescription)")
            lastError = error.localizedDescription
            if case ClasseVivaError.invalidCredentials = error {
                #if os(iOS)
                // Quando il server ha problemi può rifiutare anche la password giusta: uscire cancella tutti i dati,
                // quindi si esce solo se la rifiuta ancora dopo almeno 10 minuti.
                let firstRejection = passwordRejectedAt ?? now
                passwordRejectedAt = firstRejection
                if now.timeIntervalSince(firstRejection) < 10 * 60 {
                    lastError = "ClasseViva ha rifiutato l'accesso. Se hai cambiato password, esci e accedi di nuovo; altrimenti riprova più tardi."
                    return
                }
                #endif
                await logout(removeCalendars: false)
                lastError = error.localizedDescription
                return
            }
        }

        guard epoch == accountEpoch else { return }
        await refreshClassroom()
        if phase == .ready { await syncCalendar() }
    }

    /// L'agenda del registro. Su iPhone e iPad si aggiungono i compiti assegnati (`homeworks`, se la richiesta
    /// fallisce restano quelli già nello snapshot, così non spariscono dall'agenda né dal Calendario):
    /// compaiono in Oggi/Domani e in Agenda.
    private func fetchAgenda(from start: Date, to end: Date) async throws -> [AgendaEvent] {
        let events = try await client.agenda(from: start, to: end)
        #if os(iOS)
        let extra: [AgendaEvent]
        if let fetched = try? await client.homework(from: start, to: end) {
            extra = fetched
        } else {
            // Solo quelli di `homeworks` (senza classe: gli AGHW di agenda/all ce l'hanno e sono già in `events`),
            // con lo stesso filtro di `ClasseVivaClient.homework`.
            extra = snapshot.agenda.filter { event in
                event.evtCode == "AGHW" && event.classDesc == nil && (event.begin.map { $0 >= start && $0 <= end } ?? false)
            }
        }
        let known = Set(events.map(\.evtId))
        return events + extra.filter { !known.contains($0.evtId) }
        #else
        return events
        #endif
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
        gradesByDay = GradeDays.group(grades)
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

    /// Una sincronizzazione alla volta: chi la chiede mentre ce n'è una in corso aspetta la fine di quella,
    /// dopo la quale se ne fa un'altra sola (con i dati di quel momento). Su Google due insieme, al primo avvio,
    /// creerebbero due calendari uguali; con Apple fa già da fila l'actor `CalendarSyncService`.
    func syncCalendar() async {
        if let running = calendarSyncTask {
            calendarSyncAgain = true
            await running.value
            return
        }
        // Eredita il MainActor. `performCalendarSync` non lancia errori: la fila non resta mai bloccata.
        let task = Task {
            repeat {
                self.calendarSyncAgain = false
                await self.performCalendarSync()
            } while self.calendarSyncAgain
            self.calendarSyncTask = nil
        }
        calendarSyncTask = task
        await task.value
    }

    #if os(iOS)
    /// Aspetta che finiscano la sincronizzazione in corso e quelle accodate, al massimo `limit` (prima di togliere
    /// i calendari): con Google può durare minuti (centinaia di eventi, nuovi tentativi) e chi esce non deve restare
    /// bloccato. Allo scadere si va avanti: le scritture rimaste falliscono sui calendari già tolti.
    private func waitForCalendarSync(limit: Duration = .seconds(20)) async {
        let deadline = ContinuousClock.now + limit
        while calendarSyncTask != nil {
            guard ContinuousClock.now < deadline else {
                Log.write(.sync, .info, "sincronizzazione ancora in corso allo scadere dell'attesa: si va avanti")
                return
            }
            // Se chi aspetta viene annullato, `sleep` non aspetta più: si esce invece di girare a vuoto.
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
        }
    }

    /// Dopo un'attesa (permesso, preparazione degli eventi) la sincronizzazione può non servire più: uscita in corso
    /// o sincronizzazione spenta (es. "Rimuovi calendari Chalk…"). Si ricontrolla subito prima di scrivere,
    /// altrimenti ricreerebbe i calendari appena tolti.
    private var calendarSyncStillWanted: Bool {
        !isLoggingOut && defaults.bool(forKey: Prefs.calendarSyncEnabled)
    }
    #endif

    private func performCalendarSync() async {
        #if os(iOS)
        if isLoggingOut { return }
        #endif
        guard !isDemo || isAutotest, defaults.bool(forKey: Prefs.calendarSyncEnabled), !snapshot.agenda.isEmpty else { return }
        #if os(iOS)
        if calendarDestination == .google {
            await syncGoogleCalendar()
            return
        }
        #endif
        // Permesso mai chiesto (o azzerato da macOS dopo un aggiornamento dell'app): si chiede ora.
        if !calendar.hasAccess, !calendar.accessWasDenied {
            _ = await calendar.requestAccess()
        }
        guard calendar.hasAccess else {
            calendarError = calendar.accessWasDenied ? CalendarSyncError.accessDenied.localizedDescription : nil
            return
        }
        let items = await calendarItems()
        #if os(iOS)
        // Dopo le attese del permesso e della preparazione degli eventi.
        guard calendarSyncStillWanted else { return }
        #endif
        do {
            lastSyncReport = try await calendar.sync(
                items.specs,
                window: items.window,
                options: items.options,
                sourceID: defaults.string(forKey: Prefs.calendarSourceID))
            calendarError = nil
            #if os(iOS)
            lastSyncedDestination = .apple
            #endif
        } catch {
            Log.write(.sync, .error, "sync calendario fallita: \(error.localizedDescription)")
            calendarError = error.localizedDescription
        }
    }

    /// Gli eventi da scrivere, uguali per Apple e Google.
    private func calendarItems() async -> (specs: [CalendarItemSpec], window: DateInterval, options: SyncOptions) {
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
        return (specs, DateInterval(start: range.start, end: end), options)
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
        // Durante l'uscita no: `logout` ha appena annullato il prossimo aggiornamento.
        guard !isDemo, !isLoggingOut, phase == .ready else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundRefreshID)
        request.earliestBeginDate = .now.addingTimeInterval(2 * 60 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            Log.write(.app, .error, "aggiornamento in background non programmato: \(error.localizedDescription)")
        }
    }

    func backgroundRefresh() async {
        // Subito il prossimo giro: se iOS chiude l'app allo scadere, resta programmato (la richiesta sostituisce la precedente).
        if phase != .launching { scheduleBackgroundRefresh() }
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
                          tests: defaults.bool(forKey: Prefs.notifyTests),
                          hideDetails: defaults.bool(forKey: Prefs.notifyHideDetails))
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
        // Durante l'uscita no: registro e notifiche di chi esce sono già stati cancellati.
        guard !isDemo, !isLoggingOut else { return }
        let ledger = NotificationLedgerStore.load()
        let news = NotificationPlanner.news(snapshot: snapshot, ledger: ledger, prefs: notificationPrefs)
        if news.ledger != ledger { NotificationLedgerStore.save(news.ledger) }
        if !news.alerts.isEmpty { await LocalNotifications.post(news.alerts) }
        await rescheduleTestReminders()
    }

    /// Ricalcola i promemoria delle verifiche (anche quando si cambia l'interruttore nelle Impostazioni).
    func rescheduleTestReminders() async {
        guard !isDemo, !isLoggingOut, phase == .ready || phase == .calendarOnboarding else { return }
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
            classroomError = try await completeGoogleLogin(callback: callback, request: request, clientID: clientID)
            await refreshClassroom()
            await syncCalendar()
        } catch {
            classroomError = error.localizedDescription
        }
    }

    /// Toglie Classroom e i suoi compiti. Il token Google resta se lo usa il Calendario.
    func disconnectClassroom() async {
        stopUsingGoogle(.classroom)
        snapshot.classroom = []
        snapshot.classroomUpdatedAt = nil
        persist(snapshot)
        await syncCalendar()
    }

    private static let classroomExpired = "L'accesso a Classroom è scaduto o è stato revocato. Collegalo di nuovo."

    // MARK: Google: un solo accesso per Classroom e Calendario

    /// Le funzioni Google in uso adesso.
    private var googleFeaturesInUse: Set<GoogleFeature> {
        var features: Set<GoogleFeature> = []
        if classroom != nil { features.insert(.classroom) }
        if googleCalendar != nil { features.insert(.calendar) }
        return features
    }

    /// Le funzioni in uso, per il prossimo avvio: scollegandone una il token può restare (lo usa l'altra)
    /// con ancora i suoi permessi. Senza valore (versioni precedenti) valgono tutte quelle permesse dal token.
    private var savedGoogleFeatures: Set<GoogleFeature> {
        get {
            guard let raw = defaults.stringArray(forKey: Prefs.googleFeatures) else { return Set(GoogleFeature.allCases) }
            return Set(raw.compactMap(GoogleFeature.init(rawValue:)))
        }
        set { defaults.set(newValue.map(\.rawValue).sorted(), forKey: Prefs.googleFeatures) }
    }

    /// Crea i client delle funzioni in `features` permesse dal token e toglie gli altri. Sempre client nuovi:
    /// uno con una copia vecchia dei token, al rinnovo, riscriverebbe nel Portachiavi i permessi vecchi.
    private func useGoogleTokens(_ tokens: GoogleTokens, clientID: String, features: Set<GoogleFeature>) {
        if features.contains(.classroom), tokens.has(.classroom) {
            classroom = ClassroomClient(clientID: clientID, clientSecret: googleClientSecret, tokens: tokens)
            classroomEmail = tokens.email
        } else {
            classroom = nil
            classroomEmail = nil
        }
        #if os(iOS)
        if features.contains(.calendar), tokens.has(.calendar) {
            googleCalendar = GoogleCalendarClient(clientID: clientID, clientSecret: googleClientSecret, tokens: tokens)
            googleEmail = tokens.email
        } else {
            googleCalendar = nil
            googleEmail = nil
        }
        #endif
    }

    /// L'account Google delle funzioni in uso (lo stesso per tutte: il token è uno), se lo si conosce.
    /// Dalla memoria e non dal Portachiavi: conta l'account con cui le funzioni stanno lavorando adesso.
    private var googleAccountInUse: String? {
        (classroom != nil ? classroomEmail : nil) ?? (googleCalendar != nil ? googleEmail : nil)
    }

    /// Dopo un accesso a Google, da Classroom o dal Calendario. Restituisce il messaggio per l'utente,
    /// `nil` se Google ha concesso tutto quello che si è chiesto. Le regole (stesso account, funzioni già in uso
    /// da non scollegare, permessi tolti) sono in `GoogleLoginOutcome`, con i test.
    private func completeGoogleLogin(callback: URL, request: GoogleOAuth.Request, clientID: String) async throws -> String? {
        let tokens = try await GoogleOAuth.finish(callback: callback, request: request,
                                                  clientID: clientID, clientSecret: googleClientSecret)
        // Lo stato di adesso, dopo l'attesa della finestra di Google.
        let outcome = GoogleLoginOutcome.evaluate(requested: request.features, inUse: googleFeaturesInUse,
                                                  currentEmail: googleAccountInUse, tokens: tokens)
        if outcome.storesTokens {
            GoogleOAuth.store(tokens)
            savedGoogleFeatures = outcome.connect
            useGoogleTokens(tokens, clientID: clientID, features: outcome.connect)
        }
        return outcome.message
    }

    /// Smette di usare una funzione. Il token si cancella solo se non lo usa più nessuna delle due.
    private func stopUsingGoogle(_ feature: GoogleFeature) {
        switch feature {
        case .classroom:
            classroom = nil
            classroomEmail = nil
        case .calendar:
            googleCalendar = nil
            googleEmail = nil
        }
        guard !isDemo else { return } // la demo non tocca il Portachiavi
        let remaining = googleFeaturesInUse
        if remaining.isEmpty {
            GoogleOAuth.forget()
            defaults.removeObject(forKey: Prefs.googleFeatures)
        } else {
            savedGoogleFeatures = remaining
        }
    }

    /// Google ha rifiutato il rinnovo del token (`invalid_grant`: revocato, password cambiata, scaduto). Il token è uno
    /// solo, quindi è morto per tutte le funzioni: si fermano tutte e lo si cancella dal Portachiavi (un client rimasto
    /// "in uso" su un token morto bloccherebbe anche il nuovo accesso con la regola dello stesso account).
    /// `client` è quello che ha ricevuto l'errore: se nel frattempo un nuovo accesso ha già sostituito i client,
    /// l'errore riguarda il token vecchio e non si tocca niente. Se nel Portachiavi c'è un token diverso da quello
    /// del client (per esempio rinnovato da un altro client), è quello buono: i client ripartono da lì.
    /// Restituisce `true` se l'accesso è stato cancellato.
    @discardableResult
    private func googleTokenRevoked(by client: any GoogleTokenClient) async -> Bool {
        guard !isDemo, client === classroom || client === googleCalendar else { return false } // la demo non tocca il Portachiavi
        let forgotten = await client.forgetRevokedSession()
        // Durante l'attesa un nuovo accesso può aver già sostituito i client.
        guard client === classroom || client === googleCalendar else { return false }
        if !forgotten, let stored = GoogleOAuth.storedTokens(), let clientID = googleClientID {
            Log.write(.app, .info, "google: rinnovo rifiutato per un token non più in uso, si riparte da quello salvato")
            useGoogleTokens(stored, clientID: clientID, features: googleFeaturesInUse)
            return false
        }
        let hadClassroom = classroom != nil
        #if os(iOS)
        let hadCalendar = googleCalendar != nil
        #endif
        classroom = nil
        classroomEmail = nil
        googleCalendar = nil
        googleEmail = nil
        defaults.removeObject(forKey: Prefs.googleFeatures)
        Log.write(.app, .error, "google: rinnovo del token rifiutato, accesso cancellato")
        if hadClassroom { classroomError = Self.classroomExpired }
        #if os(iOS)
        if hadCalendar, calendarDestination == .google {
            lastSyncReport = nil
            calendarError = Self.googleExpired
        }
        #endif
        return true
    }

    func refreshClassroom() async {
        guard !isDemo, let classroom else { return }
        let epoch = accountEpoch
        let since = CVDate.calendar.date(byAdding: .day, value: -30, to: CVDate.calendar.startOfDay(for: .now))!
        do {
            let tasks = try await classroom.tasks(since: since)
            guard epoch == accountEpoch else { return }
            snapshot.classroom = tasks
            snapshot.classroomUpdatedAt = .now
            persist(snapshot)
            classroomError = nil
            Log.write(.app, .info, "classroom: \(tasks.count) compiti")
        } catch GoogleAuthError.revoked {
            // Rinnovo rifiutato: il token è uno solo, quindi è morto anche per il Calendario.
            await googleTokenRevoked(by: classroom)
        } catch {
            classroomError = error.localizedDescription
        }
    }

    // MARK: Google Calendar (iPhone e iPad)

    /// Dove si scrivono gli eventi: su Mac sempre il Calendario di sistema.
    var calendarDestination: CalendarDestination {
        #if os(iOS)
        return defaults.string(forKey: Prefs.calendarDestination).flatMap(CalendarDestination.init(rawValue:)) ?? .apple
        #else
        return .apple
        #endif
    }

    #if os(iOS)
    private static let googleExpired = "Accesso a Google scaduto: collegati di nuovo."

    var isGoogleCalendarConnected: Bool { googleCalendar != nil || isDemo }

    /// Primo passo dell'accesso a Google dalla scheda del Calendario (con Classroom, se lo si chiede).
    func googleLoginRequest(features: Set<GoogleFeature>) throws -> GoogleOAuth.Request {
        guard let clientID = googleClientID else { throw GoogleAuthError.missingClientID }
        return try GoogleOAuth.makeRequest(clientID: clientID, features: features)
    }

    /// Secondo passo. Nella configurazione iniziale non sincronizza: lo fa "Sincronizza e inizia".
    func finishGoogleLogin(callback: URL, request: GoogleOAuth.Request) async {
        guard !isDemo, let clientID = googleClientID else { return }
        do {
            googleError = try await completeGoogleLogin(callback: callback, request: request, clientID: clientID)
        } catch {
            googleError = error.localizedDescription
            return
        }
        await refreshClassroom()
        if phase == .ready { await syncCalendar() }
    }

    private static let googleNeeded = "Per salvare su Google Calendar collega prima il tuo account Google."
    private static let previousKept = "I calendari Chalk nel posto precedente restano: non è ancora riuscita una sincronizzazione nel nuovo."
    private static let notRemovedFromApple = "Calendari Chalk non tolti dal Calendario di sistema: "
    private static let notRemovedFromGoogle = "Calendari Chalk non tolti da Google: "
    private static let notRemovedFromGoogleExpired = notRemovedFromGoogle
        + "l'accesso a Google è scaduto o è stato revocato. Collegati di nuovo per toglierli."
    private static let notRemovedGoogleNotConnected = notRemovedFromGoogle
        + "Google non è collegato. Collegati di nuovo e riprova."

    /// Cambia il posto dove scrivere gli eventi (la vista può aver già scritto la scelta con `@AppStorage`).
    /// Prima si sincronizza nel posto nuovo. Con `removeFromPrevious` i calendari Chalk si tolgono dall'altro
    /// posto solo dopo che nel nuovo è andato tutto bene: se il posto nuovo non funziona, il vecchio resta com'è.
    func setCalendarDestination(_ destination: CalendarDestination, removeFromPrevious: Bool) async {
        // Verso Google solo con Google collegato, altrimenti gli eventi non andrebbero da nessuna parte.
        guard destination == .apple || isGoogleCalendarConnected else {
            defaults.set(CalendarDestination.apple.rawValue, forKey: Prefs.calendarDestination)
            calendarError = Self.googleNeeded
            return
        }
        defaults.set(destination.rawValue, forKey: Prefs.calendarDestination)
        lastSyncReport = nil
        calendarError = nil
        lastSyncedDestination = nil
        // Aspetta anche la sincronizzazione già in corso (forse ancora nel posto vecchio): l'ultima è nel nuovo.
        await syncCalendar()
        guard removeFromPrevious, !isDemo else { return }
        // Nel frattempo l'utente ha cambiato idea: non si toglie niente.
        guard calendarDestination == destination else { return }
        // Sincronizzazione non riuscita: il suo messaggio dice già cosa non va.
        guard calendarError == nil else { return }
        // Nessuna sincronizzazione (es. agenda ancora vuota): senza la prova che il posto nuovo funzioni non si toglie niente.
        guard lastSyncedDestination == destination else {
            calendarError = Self.previousKept
            return
        }
        switch destination {
        case .google:
            calendarError = await removeAppleCalendars()
        case .apple:
            if googleCalendar == nil {
                calendarError = Self.notRemovedGoogleNotConnected
            } else {
                calendarError = await removeGoogleCalendars()
            }
        }
    }

    /// "Rimuovi calendari Chalk…" nelle Impostazioni: li toglie dal posto in uso. Se non ci riesce lo dice
    /// in `calendarError`. Chi chiama spegne prima la sincronizzazione.
    func removeCalendarsFromCurrentDestination() async {
        guard !isDemo else { return }
        // Una sincronizzazione già partita (Apple o Google) può ancora scrivere: la si aspetta (con un limite).
        await waitForCalendarSync()
        lastSyncReport = nil
        switch calendarDestination {
        case .apple:
            calendarError = await removeAppleCalendars()
        case .google:
            guard googleCalendar != nil else {
                calendarError = Self.notRemovedGoogleNotConnected
                return
            }
            calendarError = await removeGoogleCalendars()
        }
    }

    /// Toglie i calendari Chalk dal Calendario di sistema. Restituisce il messaggio d'errore, `nil` se è andata.
    private func removeAppleCalendars() async -> String? {
        guard calendar.hasAccess else {
            // Permesso mai chiesto: lì l'app non ha mai creato calendari. Negato: non li si può toccare.
            return calendar.accessWasDenied ? Self.notRemovedFromApple + "manca il permesso di accesso al Calendario." : nil
        }
        do {
            try await calendar.removeCalendars()
            return nil
        } catch {
            Log.write(.sync, .error, "calendari di sistema non rimossi: \(error.localizedDescription)")
            return Self.notRemovedFromApple + error.localizedDescription
        }
    }

    /// Scollega Google dal Calendario. Il token resta se lo usa Classroom.
    func disconnectGoogle() async {
        stopUsingGoogle(.calendar)
        googleError = nil
        if calendarDestination == .google {
            lastSyncReport = nil
            calendarError = nil
        }
    }

    /// Scrive gli eventi nei calendari Chalk di Google. Non chiede il permesso del Calendario di sistema.
    private func syncGoogleCalendar() async {
        guard let api = googleCalendar else {
            // Mai collegato o appena scollegato; un accesso scaduto ha già il suo messaggio.
            lastSyncReport = nil
            if calendarError == nil { calendarError = GoogleAuthError.notConnected.localizedDescription }
            return
        }
        let items = await calendarItems()
        guard calendarSyncStillWanted else { return } // dopo l'attesa della preparazione degli eventi
        do {
            lastSyncReport = try await GoogleCalendarSync(api: api).sync(items.specs, window: items.window,
                                                                         options: items.options)
            calendarError = nil
            lastSyncedDestination = .google
        } catch GoogleAuthError.revoked {
            // Rinnovo del token rifiutato: vale per tutte le funzioni (anche Classroom).
            await googleTokenRevoked(by: api)
        } catch GoogleAuthError.notConnected {
            // 401 dall'API: niente nuovi tentativi finché non ci si ricollega.
            Log.write(.sync, .error, "sync Google: accesso scaduto o revocato")
            if googleCalendar === api { stopUsingGoogle(.calendar) }
            lastSyncReport = nil
            calendarError = Self.googleExpired
        } catch {
            Log.write(.sync, .error, "sync Google fallita: \(error.localizedDescription)")
            calendarError = error.localizedDescription
        }
    }

    /// Toglie da Google i due calendari Chalk (solo quelli creati dall'app). Restituisce il messaggio d'errore,
    /// `nil` se è andata o se Google non è collegato (allora l'app non può togliere niente: lo dice chi la chiama).
    private func removeGoogleCalendars() async -> String? {
        guard !isDemo, let api = googleCalendar else { return nil }
        do {
            try await GoogleCalendarSync(api: api).removeCalendars()
            return nil
        } catch GoogleAuthError.revoked {
            // Rinnovo del token rifiutato: vale per tutte le funzioni (salvo un token più recente nel Portachiavi).
            guard await googleTokenRevoked(by: api) else { return Self.notRemovedFromGoogle + "riprova." }
            return Self.notRemovedFromGoogleExpired
        } catch GoogleAuthError.notConnected {
            // 401 dall'API, come nella sincronizzazione.
            if googleCalendar === api { stopUsingGoogle(.calendar) }
            return Self.notRemovedFromGoogleExpired
        } catch {
            Log.write(.sync, .error, "calendari Google non rimossi: \(error.localizedDescription)")
            return Self.notRemovedFromGoogle + error.localizedDescription
        }
    }
    #endif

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
        let epoch = accountEpoch
        var replies = snapshot.noticeReplies
        for notice in pending {
            if let reply = try? await client.reply(to: notice) { replies[notice.pubId] = reply }
        }
        guard epoch == accountEpoch, replies != snapshot.noticeReplies else { return }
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

    /// Apre la comunicazione sul registro (risulta letta) e ne tiene testo e risposte già date.
    func open(_ notice: Notice) async throws {
        guard !isDemo else { return }
        let epoch = accountEpoch
        let content = try await client.open(notice)
        guard epoch == accountEpoch else { return }
        if let text = content.text { snapshot.noticeTexts[notice.pubId] = text }
        if notice.asksConfirmation { snapshot.noticeReplies[notice.pubId] = content.reply }
        if let index = snapshot.notices.firstIndex(where: { $0.pubId == notice.pubId }) {
            snapshot.notices[index].readStatus = true
        }
        persist(snapshot)
    }

    /// Scarica l'allegato in una cartella temporanea, con l'estensione giusta, e restituisce dove si trova.
    func download(_ attachment: Notice.Attachment, of notice: Notice) async throws -> URL {
        let data = try await client.attachment(of: notice, number: attachment.attachNum)
        try AttachmentFile.validate(data)
        let name = AttachmentFile.name(attachment.fileName, fallback: "allegato-\(notice.pubId)", data: data)
        let url = FileManager.default.temporaryDirectory.appending(path: name)
        try data.write(to: url)
        markNoticeRead(notice)
        return url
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
            // Vista chiusa durante il caricamento: l'annullamento non deve cancellare la configurazione.
            guard !Task.isCancelled else { return }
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

    /// I voti presi in un giorno.
    func grades(on day: Date) -> [Grade] {
        gradesByDay[CVDate.calendar.startOfDay(for: day)] ?? []
    }

    /// Da un voto in Agenda o in Oggi alla pagina della sua materia nei Voti.
    func openSubjectInGrades(_ subject: String) {
        pendingGradesSubject = SubjectNames.base(subject)
        section = .grades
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

    #if os(iOS)
    /// Gli eventi di un giorno mostrato più quelli dei giorni non mostrati che lo precedono (es. il weekend sul lunedì).
    func items(on day: Date, shownWeekdays: [Int]) -> [AgendaEvent] {
        SchoolDays.sourceDays(for: day, shownWeekdays: shownWeekdays, calendar: CVDate.calendar).flatMap { items(on: $0) }
    }
    #endif

    /// Gli eventi di Oggi/Domani: su iOS anche quelli dei giorni senza scuola appena prima; su Mac solo quelli del giorno.
    func focusItems(on day: Date) -> [AgendaEvent] {
        #if os(iOS)
        return items(on: day, shownWeekdays: schoolWeekdays)
        #else
        return items(on: day)
        #endif
    }

    /// "da sabato" se l'evento è di un altro giorno rispetto a quello in cui si mostra (solo iOS).
    func fromLabel(for event: AgendaEvent, on day: Date) -> String? {
        #if os(iOS)
        return event.begin.flatMap { SchoolDays.fromLabel(eventDay: $0, shownOn: day, calendar: CVDate.calendar) }
        #else
        return nil
        #endif
    }

    var studentFirstName: String {
        snapshot.card?.firstName?.localizedCapitalized
            ?? snapshot.studentName?.split(separator: " ").first.map(String.init) ?? ""
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
