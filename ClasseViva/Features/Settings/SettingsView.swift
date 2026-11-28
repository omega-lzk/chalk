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
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                UpdateSection()
                NavigationLink {
                    CalendarSettings().navigationTitle("Calendario")
                } label: {
                    Label("Calendario", systemImage: "calendar")
                }
                NavigationLink {
                    NotificationSettings().navigationTitle("Notifiche")
                } label: {
                    Label("Notifiche", systemImage: "bell")
                }
                NavigationLink {
                    ClassroomSettings().navigationTitle("Classroom")
                } label: {
                    Label("Classroom", systemImage: "graduationcap")
                }
                NavigationLink {
                    AccountSettings().navigationTitle("Account")
                } label: {
                    Label("Account", systemImage: "person.crop.circle")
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
private struct ButtonRow<Leading: View, Trailing: View>: View {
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

private struct CalendarSettings: View {
    @Environment(AppState.self) private var state
    @AppStorage(Prefs.calendarSyncEnabled) private var enabled = true
    @AppStorage(Prefs.includeHomework) private var includeHomework = true
    @AppStorage(Prefs.homeworkReminderHour) private var homeworkHour = 18
    @AppStorage(Prefs.eventReminderMinutes) private var eventMinutes = 60
    @AppStorage(Prefs.calendarSourceID) private var sourceID = ""
    @State private var sources: [CalendarSourceOption] = []
    @State private var confirmRemove = false
    @Environment(\.openURL) private var openURL

    #if os(macOS)
    private static let privacySettingsURL = "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
    #else
    private static let privacySettingsURL = "app-settings:" // UIApplication.openSettingsURLString
    #endif

    var body: some View {
        Form {
            Section {
                Toggle("Sincronizza l'agenda con Calendario", isOn: $enabled)
                if enabled && !state.calendar.hasAccess {
                    HStack {
                        Label("Accesso al Calendario non concesso", systemImage: "exclamationmark.triangle.fill")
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
                }
            } footer: {
                if let report = state.lastSyncReport {
                    Text("Ultima sincronizzazione \(report.date.formatted(.relative(presentation: .named).locale(Fmt.locale))): \(report.summary.lowercased()).")
                } else if let error = state.calendarError {
                    Text(error).foregroundStyle(Palette.warning)
                }
            }

            Section("Contenuto") {
                Toggle("Compiti di Classroom nel calendario “ClasseViva – Compiti”", isOn: $includeHomework)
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

            Section("Account calendario") {
                Picker("Crea i calendari in", selection: $sourceID) {
                    Text("Automatico (iCloud se disponibile)").tag("")
                    ForEach(sources) { Text($0.title).tag($0.id) }
                }
                Text("Vale per i calendari nuovi. Per spostarli, rimuovili e sincronizza di nuovo.")
                    .font(.caption).foregroundStyle(.secondary)
                ButtonRow {
                    Button("Sincronizza ora") { Task { await state.syncCalendar() } }
                } trailing: {
                    Button("Rimuovi calendari ClasseViva…", role: .destructive) { confirmRemove = true }
                }
            }
            .disabled(!enabled || !state.calendar.hasAccess)
        }
        .formStyle(.grouped)
        .task { if state.calendar.hasAccess { sources = await state.calendar.availableSources() } }
        .onChange(of: enabled) { if enabled { Task { await state.syncCalendar() } } }
        .onChange(of: includeHomework) { Task { await state.syncCalendar() } }
        .onChange(of: homeworkHour) { Task { await state.syncCalendar() } }
        .onChange(of: eventMinutes) { Task { await state.syncCalendar() } }
        .confirmationDialog("Rimuovere i calendari ClasseViva?", isPresented: $confirmRemove) {
            Button("Rimuovi", role: .destructive) {
                Task { try? await state.calendar.removeCalendars() }
                enabled = false
                state.lastSyncReport = nil
            }
        } message: {
            Text("I due calendari e i loro eventi verranno eliminati da tutti i dispositivi. I dati su ClasseViva non vengono toccati.")
        }
    }
}

#if os(iOS)
private struct NotificationSettings: View {
    @Environment(AppState.self) private var state
    @AppStorage(Prefs.notifyGrades) private var grades = true
    @AppStorage(Prefs.notifyNotes) private var notes = true
    @AppStorage(Prefs.notifyNotices) private var notices = true
    @AppStorage(Prefs.notifyTests) private var tests = true
    @State private var denied = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            if denied {
                Section {
                    HStack {
                        Label("Notifiche disattivate in Impostazioni", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Palette.warning)
                        Spacer()
                        Button("Apri") {
                            if let url = URL(string: "app-settings:") { openURL(url) } // UIApplication.openSettingsURLString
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
        .formStyle(.grouped)
        .task { denied = await LocalNotifications.isDenied() }
        .onChange(of: tests) { Task { await state.rescheduleTestReminders() } }
    }
}
#endif

private struct ClassroomSettings: View {
    @Environment(AppState.self) private var state
    @AppStorage(Prefs.googleClientID) private var clientID = ""
    @AppStorage(Prefs.googleClientSecret) private var clientSecret = ""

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
                    ClassroomSetupCard()
                        .listRowInsets(EdgeInsets())
                }
            }
            Section("Client ID") {
                TextField("Client ID", text: $clientID)
                    .font(.body.monospaced())
                    .plainTextEntry()
                    .disabled(state.isClassroomConnected)
                SecureField("Client secret (solo se non è di tipo iOS)", text: $clientSecret)
                    .font(.body.monospaced())
                    .disabled(state.isClassroomConnected)
            }
        }
        .formStyle(.grouped)
    }
}

private struct AccountSettings: View {
    @Environment(AppState.self) private var state
    @State private var opensAtLogin = false
    @State private var confirmLogout = false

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
                #if os(iOS)
                AnnualHoursRows()
                #endif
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
                #else
                Text("L'app si aggiorna quando la apri e, in background, quando iOS lo consente (di solito ogni qualche ora). Serve “Aggiornamento app in background” attivo.")
                    .font(.caption).foregroundStyle(.secondary)
                #endif
            }
            Section {
                Button("Esci…", role: .destructive) { confirmLogout = true }
                    .disabled(state.phase != .ready)
            }
        }
        .formStyle(.grouped)
        #if os(macOS)
        .onAppear { opensAtLogin = state.opensAtLogin }
        #endif
        .confirmationDialog("Uscire da ClasseViva?", isPresented: $confirmLogout) {
            Button("Esci e rimuovi i calendari", role: .destructive) { Task { await state.logout(removeCalendars: true) } }
            Button("Esci e mantieni i calendari") { Task { await state.logout(removeCalendars: false) } }
        } message: {
            Text("Le credenziali verranno cancellate dal Portachiavi.")
        }
    }
}

#if DEBUG
#Preview {
    SettingsView().previewEnvironment()
}
#endif

#if os(iOS)
/// Monte ore: automatico (dall'orario; "~" se indovinato) oppure scritto a mano.
private struct AnnualHoursRows: View {
    @Environment(AppState.self) private var state
    @State private var text = ""

    var body: some View {
        let automatic = state.automaticAnnualHours
        let automaticTotal = automatic.total(leavingReligion: state.ircChoice == .leaves)
        Picker("Monte ore", selection: Binding(
            get: { state.customAnnualHours != nil },
            set: { custom in
                state.customAnnualHours = custom ? automaticTotal : nil
                text = custom ? String(automaticTotal) : ""
            }
        )) {
            Text("Automatico (\(automatic.isGuess ? "~" : "")\(automaticTotal) h)").tag(false)
            Text("Personalizzato").tag(true)
        }
        if state.customAnnualHours != nil {
            TextField("Ore annue", text: $text)
                .keyboardType(.numberPad)
                .onAppear { text = state.customAnnualHours.map(String.init) ?? "" }
                .onChange(of: text) { _, newValue in
                    if let hours = Int(newValue.filter(\.isNumber)), AnnualHours.validManualTotal.contains(hours) {
                        state.customAnnualHours = hours
                    }
                }
        }
    }
}
#endif
