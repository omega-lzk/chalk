import ClasseVivaKit
import SwiftUI

struct SettingsView: View {
    #if os(macOS)
    var body: some View {
        TabView {
            Tab("Calendario", systemImage: "calendar") { CalendarSettings() }
            Tab("Classroom", systemImage: "graduationcap") { ClassroomSettings() }
            Tab("Account", systemImage: "person.crop.circle") { AccountSettings() }
        }
        .frame(width: 500)
        .scenePadding()
    }
    #else
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            List {
                UpdateSection()
                #if os(Android)
                // Calendario, notifiche e login Google su Android arrivano con la fase 3 del piano.
                NavigationLink {
                    CalendarSettings().navigationTitle("Calendario")
                } label: {
                    chalkLabel("Calendario", "calendar")
                }
                NavigationLink {
                    NotificationSettings().navigationTitle("Notifiche")
                } label: {
                    chalkLabel("Notifiche", "bell")
                }
                NavigationLink {
                    SettingUnavailable(feature: "L'accesso con Google").navigationTitle("Classroom")
                } label: {
                    chalkLabel("Classroom", "graduationcap")
                }
                #else
                NavigationLink {
                    CalendarSettings().navigationTitle("Calendario")
                } label: {
                    chalkLabel("Calendario", "calendar")
                }
                NavigationLink {
                    NotificationSettings().navigationTitle("Notifiche")
                } label: {
                    chalkLabel("Notifiche", "bell")
                }
                NavigationLink {
                    ClassroomSettings().navigationTitle("Classroom")
                } label: {
                    chalkLabel("Classroom", "graduationcap")
                }
                #endif
                NavigationLink {
                    AccountSettings().navigationTitle("Account")
                } label: {
                    chalkLabel("Account", "person.crop.circle")
                }
                SupportSection()
            }
            .navigationTitle("Impostazioni")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fine") { dismiss() }
                }
            }
        }
    }
    #endif
}

/// Due pulsanti ai lati su Mac; su iOS righe separate, perché in un Form
/// una riga con due pulsanti li attiverebbe entrambi.
struct ButtonRow<Leading: View, Trailing: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        #if os(macOS)
        HStack {
            leading
            Spacer()
            trailing
        }
        #else
        leading
        trailing
        #endif
    }
}

struct CalendarSettings: View {
    @Environment(AppState.self) var state
    @AppStorage(Prefs.calendarSyncEnabled) var enabled = true
    @AppStorage(Prefs.includeHomework) var includeHomework = true
    @AppStorage(Prefs.homeworkReminderHour) var homeworkHour = 18
    @AppStorage(Prefs.eventReminderMinutes) var eventMinutes = 60
    @AppStorage(Prefs.calendarSourceID) var sourceID = ""
    @State var sources: [CalendarSourceOption] = []
    @State var confirmRemove = false
    @Environment(\.openURL) var openURL
    #if os(iOS)
    @AppStorage(Prefs.calendarDestination) var destination: CalendarDestination = .apple
    /// Google scelto ma non ancora collegato: si mostra la scheda di accesso, il cambio vero si fa dopo.
    @State var wantsGoogle = false
    /// Il posto scelto, in attesa della risposta a "Togliere i calendari Chalk dal posto precedente?".
    @State var pendingDestination: CalendarDestination?
    #endif

    #if os(macOS)
    private static let privacySettingsURL = "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
    #elseif os(Android)
    private static let privacySettingsURL = UIApplication.openSettingsURLString
    #else
    private static let privacySettingsURL = "app-settings:" // UIApplication.openSettingsURLString
    #endif

    /// Gli eventi vanno su Google Calendar (mai su Mac).
    private var usesGoogle: Bool {
        #if os(iOS)
        destination == .google
        #else
        false
        #endif
    }

    /// Si può sincronizzare nel posto in uso: permesso del Calendario di sistema oppure Google collegato.
    private var canSync: Bool {
        #if os(iOS)
        usesGoogle ? state.isGoogleCalendarConnected : state.calendar.hasAccess
        #else
        state.calendar.hasAccess
        #endif
    }

    private var isAndroid: Bool {
        #if os(Android)
        true
        #else
        false
        #endif
    }

    private func grantAccess() async {
        if await state.calendar.requestAccess() {
            sources = await state.calendar.availableSources()
            await state.syncCalendar()
        } else if let url = URL(string: Self.privacySettingsURL) {
            openURL(url)
        }
    }

    var body: some View {
        Form {
            Section {
                Toggle("Sincronizza l'agenda con Calendario", isOn: $enabled)
                if enabled && !usesGoogle && !state.calendar.hasAccess {
                    #if os(Android)
                    chalkLabel("Accesso al Calendario non concesso", "exclamationmark.triangle.fill")
                        .foregroundStyle(Palette.warning)
                    Button("Concedi accesso") { Task { await grantAccess() } }
                    #else
                    HStack {
                        chalkLabel("Accesso al Calendario non concesso", "exclamationmark.triangle.fill")
                            .foregroundStyle(Palette.warning)
                        Spacer()
                        Button("Concedi…") {
                            Task {
                                if await state.calendar.requestAccess() {
                                    sources = await state.calendar.availableSources()
                                    await state.syncCalendar()
                                } else if let url = URL(string: Self.privacySettingsURL) {
                                    openURL(url)
                                }
                            }
                        }
                    }
                    #endif
                }
            } footer: {
                #if os(iOS)
                // Anche l'errore dopo una sincronizzazione riuscita (es. calendari non tolti dal posto precedente).
                VStack(alignment: .leading, spacing: 4) {
                    if let report = state.lastSyncReport {
                        Text("Ultima sincronizzazione \(report.date.formatted(.relative(presentation: .named).locale(Fmt.locale))): \(report.summary.lowercased()).")
                    }
                    if let error = state.calendarError {
                        Text(error).foregroundStyle(Palette.warning)
                    }
                }
                #else
                if let report = state.lastSyncReport {
                    Text("Ultima sincronizzazione \(report.date.formatted(.relative(presentation: .named).locale(Fmt.locale))): \(report.summary.lowercased()).")
                } else if let error = state.calendarError {
                    Text(error).foregroundStyle(Palette.warning)
                }
                #endif
            }

            #if os(iOS)
            destinationSection
            #endif

            Section("Contenuto") {
                Toggle("Compiti di Classroom nel calendario “Chalk – Compiti”", isOn: $includeHomework)
                Picker("Avviso compiti", selection: $homeworkHour) {
                    Text("Nessuno").tag(-1)
                    ForEach([14, 16, 17, 18, 19, 20, 21], id: \.self) { Text("Il giorno prima alle \($0):00").tag($0) }
                }
                .disabled(!includeHomework)
                Picker("Avviso eventi con orario", selection: $eventMinutes) {
                    Text("Nessuno").tag(-1)
                    Text("15 minuti prima").tag(15)
                    Text("1 ora prima").tag(60)
                    Text("Il giorno prima").tag(24 * 60)
                }
            }
            .disabled(!enabled)

            Section(usesGoogle || isAndroid ? "Calendari" : "Account calendario") {
                // Con Google l'account è nella sezione "Dove salvare".
                #if !os(Android) // su Android i calendari sono locali al telefono: non c'è nessun account da scegliere
                if !usesGoogle {
                    Picker("Crea i calendari in", selection: $sourceID) {
                        Text("Automatico (iCloud se disponibile)").tag("")
                        ForEach(sources) { Text($0.title).tag($0.id) }
                    }
                    Text("Vale per i calendari nuovi. Per spostarli, rimuovili e sincronizza di nuovo.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                #endif
                ButtonRow {
                    Button("Sincronizza ora") { Task { await state.syncCalendar() } }
                } trailing: {
                    Button("Rimuovi calendari Chalk…", role: .destructive) { confirmRemove = true }
                }
            }
            .disabled(!enabled || !canSync)
        }
        .chalkGroupedForm()
        .task { if state.calendar.hasAccess { sources = await state.calendar.availableSources() } }
        .onChange(of: enabled) { if enabled { Task { await state.syncCalendar() } } }
        .onChange(of: includeHomework) { Task { await state.syncCalendar() } }
        .onChange(of: homeworkHour) { Task { await state.syncCalendar() } }
        .onChange(of: eventMinutes) { Task { await state.syncCalendar() } }
        .confirmationDialog("Rimuovere i calendari Chalk?", isPresented: $confirmRemove) {
            Button("Rimuovi", role: .destructive) {
                #if os(iOS)
                // Dal posto in uso: Calendario di sistema o Google.
                Task { await state.removeCalendarsFromCurrentDestination() }
                #else
                Task { try? await state.calendar.removeCalendars() }
                #endif
                enabled = false
                state.lastSyncReport = nil
            }
        } message: {
            Text("I due calendari e i loro eventi verranno eliminati da tutti i dispositivi. I dati su ClasseViva non vengono toccati.")
        }
        #if os(iOS)
        .confirmationDialog("Togliere i calendari Chalk dal posto precedente?",
                            isPresented: Binding(get: { pendingDestination != nil },
                                                 set: { if !$0 { pendingDestination = nil } }),
                            titleVisibility: .visible,
                            presenting: pendingDestination) { choice in
            Button("Togli", role: .destructive) {
                Task { await state.setCalendarDestination(choice, removeFromPrevious: true) }
            }
            Button("Lascia") {
                Task { await state.setCalendarDestination(choice, removeFromPrevious: false) }
            }
        }
        #endif
    }

    #if os(iOS)
    /// Calendario di sistema o Google Calendar; con Google, l'account (o la scheda di accesso).
    @ViewBuilder private var destinationSection: some View {
        Section("Dove salvare") {
            Picker("Dove salvare", selection: Binding<CalendarDestination>(get: { wantsGoogle ? .google : destination },
                                                                           set: { choose($0) })) {
                Text("Calendario di sistema").tag(CalendarDestination.apple)
                Text("Google Calendar").tag(CalendarDestination.google)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if state.isGoogleCalendarConnected {
                LabeledContent("Account Google", value: state.googleEmail ?? "Collegato")
                if let error = state.googleError {
                    Text(error).foregroundStyle(Palette.warning)
                }
                Button("Scollega Google", role: .destructive) { Task { await state.disconnectGoogle() } }
            } else if destination == .google || wantsGoogle {
                GoogleCalendarLoginCard(features: [.calendar]) { googleConnected() }
                    .listRowInsets(EdgeInsets())
            }
        }
    }

    private func choose(_ choice: CalendarDestination) {
        guard choice != destination else {
            wantsGoogle = false
            return
        }
        if choice == .google, !state.isGoogleCalendarConnected {
            // Prima l'accesso con la scheda qui sotto; il cambio si fa dopo, in `googleConnected()`.
            wantsGoogle = true
            return
        }
        wantsGoogle = false
        switchDestination(to: choice)
    }

    /// Si chiede se togliere i calendari dal posto precedente solo se lì l'app può averne scritti.
    private func switchDestination(to choice: CalendarDestination) {
        let previousMayHaveCalendars = destination == .apple ? state.calendar.hasAccess : state.isGoogleCalendarConnected
        if enabled, previousMayHaveCalendars {
            pendingDestination = choice
        } else {
            Task { await state.setCalendarDestination(choice, removeFromPrevious: false) }
        }
    }

    private func googleConnected() {
        guard wantsGoogle else { return }
        wantsGoogle = false
        switchDestination(to: .google)
    }
    #endif
}

#if os(iOS) || os(Android)
struct NotificationSettings: View {
    @Environment(AppState.self) var state
    @AppStorage(Prefs.notifyGrades) var grades = true
    @AppStorage(Prefs.notifyNotes) var notes = true
    @AppStorage(Prefs.notifyNotices) var notices = true
    @AppStorage(Prefs.notifyTests) var tests = true
    @State var denied = false
    @Environment(\.openURL) var openURL

    var body: some View {
        Form {
            if denied {
                Section {
                    HStack {
                        chalkLabel("Notifiche disattivate in Impostazioni", "exclamationmark.triangle.fill")
                            .foregroundStyle(Palette.warning)
                        Spacer()
                        Button("Apri") {
                            #if os(Android)
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            #else
                            if let url = URL(string: "app-settings:") { openURL(url) } // UIApplication.openSettingsURLString
                            #endif
                        }
                    }
                }
            }
            Section {
                Toggle("Nuovi voti", isOn: $grades)
                Toggle("Nuove note", isOn: $notes)
                Toggle("Nuove circolari", isOn: $notices)
                Toggle("Verifiche del giorno dopo", isOn: $tests)
            }
        }
        .chalkGroupedForm()
        .task { denied = await LocalNotifications.isDenied() }
        .onChange(of: tests) { Task { await state.rescheduleTestReminders() } }
    }
}
#endif

struct ClassroomSettings: View {
    @Environment(AppState.self) var state
    @AppStorage(Prefs.googleClientID) var clientID = ""
    @AppStorage(Prefs.googleClientSecret) var clientSecret = ""

    /// Client ID e secret non si cambiano mentre un accesso Google è in uso: il token è uno solo,
    /// per Classroom e (su iPhone e iPad) per il Calendario.
    private var clientLocked: Bool {
        #if os(iOS)
        state.isClassroomConnected || state.isGoogleCalendarConnected
        #else
        state.isClassroomConnected
        #endif
    }

    var body: some View {
        Form {
            if state.isClassroomConnected {
                Section {
                    LabeledContent("Account", value: state.classroomEmail ?? "Collegato")
                    LabeledContent("Compiti trovati", value: "\(state.snapshot.classroom.count)")
                    if let updated = state.snapshot.classroomUpdatedAt {
                        LabeledContent("Ultimo aggiornamento",
                                       value: updated.formatted(.relative(presentation: .named).locale(Fmt.locale)))
                    }
                    if let error = state.classroomError {
                        Text(error).foregroundStyle(Palette.warning)
                    }
                }
                Section {
                    ButtonRow {
                        Button("Aggiorna ora") { Task { await state.refreshClassroom(); await state.syncCalendar() } }
                    } trailing: {
                        Button("Scollega Classroom", role: .destructive) { Task { await state.disconnectClassroom() } }
                    }
                }
            } else {
                Section {
                    #if os(iOS)
                    if state.isGoogleCalendarConnected {
                        // Il Calendario usa già Google: Classroom si collega con lo stesso accesso e lo stesso
                        // Client ID, che qui non si può cambiare (in `ClassroomSetupCard` sì).
                        GoogleCalendarLoginCard(features: [.classroom])
                            .listRowInsets(EdgeInsets())
                    } else {
                        ClassroomSetupCard()
                            .listRowInsets(EdgeInsets())
                    }
                    #else
                    ClassroomSetupCard()
                        .listRowInsets(EdgeInsets())
                    #endif
                }
            }
            Section("Client ID") {
                TextField("Client ID", text: $clientID)
                    .font(.body.monospaced())
                    .plainTextEntry()
                    .disabled(clientLocked)
                SecureField("Client secret (solo se non è di tipo iOS)", text: $clientSecret)
                    .font(.body.monospaced())
                    .disabled(clientLocked)
            }
        }
        .chalkGroupedForm()
    }
}

struct AccountSettings: View {
    @Environment(AppState.self) var state
    @State var opensAtLogin = false
    @State var confirmLogout = false

    #if os(iOS)
    /// Classe dell'orario da scegliere (non trovata o ambigua) o già scelta a mano, con le classi del PDF note.
    private var canChooseTimetableClass: Bool {
        guard !state.snapshot.timetableLabels.isEmpty || state.snapshot.timetableStatus?.needsChoice == true else {
            return false
        }
        return state.snapshot.timetableStatus?.needsChoice == true || state.timetableChoice != nil
    }
    #endif

    var body: some View {
        @Bindable var state = state
        Form {
            Section {
                LabeledContent("Studente", value: state.snapshot.studentName ?? "—")
                if let school = state.snapshot.card?.schoolDescription, !school.isEmpty {
                    LabeledContent("Scuola", value: school)
                }
                if let updated = state.snapshot.updatedAt {
                    LabeledContent("Ultimo aggiornamento", value: updated.formatted(Fmt.date.day().month().hour().minute()))
                }
            }
            Section {
                // Prima si sceglie se ci si avvale della religione; chi non se ne avvale dice cosa fa in quelle ore.
                Picker("Religione", selection: Binding(
                    get: { state.ircChoice.isNonAdherent },
                    set: { state.ircChoice = $0 ? (state.ircChoice == .attends ? .alternative : state.ircChoice) : .attends }
                )) {
                    Text("Aderente").tag(false)
                    Text("Non aderente").tag(true)
                }
                if state.ircChoice.isNonAdherent {
                    Picker("Durante l'ora", selection: $state.ircChoice) {
                        Text("Resto a scuola").tag(IRCChoice.alternative)
                        Text("Esco da scuola").tag(IRCChoice.leaves)
                    }
                }
                Toggle("Ore di sostegno in Agenda", isOn: $state.showSupportLessons)
            }
            #if os(iOS)
            if canChooseTimetableClass {
                Section("Orario") {
                    LabeledContent("Classe", value: state.snapshot.timetable?.className ?? "—")
                    if let message = state.snapshot.timetableStatus?.message {
                        Text(message).foregroundStyle(Palette.warning)
                    }
                    NavigationLink("Scegli la classe") { TimetableClassList() }
                }
            }
            #endif
            Section {
                #if os(macOS)
                Toggle("Apri al login", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { state.opensAtLogin = opensAtLogin }
                Text("Chiudendo la finestra l'app resta attiva e aggiorna il Calendario ogni 30 minuti.")
                    .font(.caption).foregroundStyle(.secondary)
                #endif
            }
            Section {
                Button("Esci…", role: .destructive) { confirmLogout = true }
                    .disabled(state.phase != .ready)
            }
        }
        .chalkGroupedForm()
        #if os(macOS)
        .onAppear { opensAtLogin = state.opensAtLogin }
        #endif
        .confirmationDialog("Uscire da Chalk?", isPresented: $confirmLogout) {
            Button("Esci e rimuovi i calendari", role: .destructive) { Task { await state.logout(removeCalendars: true) } }
            Button("Esci e mantieni i calendari") { Task { await state.logout(removeCalendars: false) } }
        } message: {
            Text("Le credenziali verranno cancellate dal Portachiavi.")
        }
    }
}

#if DEBUG && !os(Android)
#Preview {
    SettingsView().previewEnvironment()
}
#endif

#if os(Android)
/// Segnaposto per le impostazioni che su Android non ci sono ancora.
struct SettingUnavailable: View {
    let feature: String

    var body: some View {
        ChalkEmptyState("\(feature): non ancora disponibile", systemImage: "questionmark.circle")
    }
}
#endif
