import ClasseVivaKit
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("Calendario", systemImage: "calendar") { CalendarSettings() }
            Tab("Classroom", systemImage: "graduationcap") { ClassroomSettings() }
            Tab("Account", systemImage: "person.crop.circle") { AccountSettings() }
        }
        .frame(width: 500)
        .scenePadding()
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

    var body: some View {
        Form {
            Section {
                Toggle("Sincronizza l'agenda con Calendario", isOn: $enabled)
                if enabled && !state.calendar.hasAccess {
                    HStack {
                        Label("Accesso al Calendario non concesso", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("Concedi…") {
                            Task {
                                if await state.calendar.requestAccess() {
                                    sources = state.calendar.availableSources()
                                    await state.syncCalendar()
                                } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                        }
                    }
                }
            } footer: {
                if let report = state.lastSyncReport {
                    Text("Ultima sincronizzazione \(report.date.formatted(.relative(presentation: .named).locale(Fmt.locale))): \(report.summary.lowercased()).")
                } else if let error = state.calendarError {
                    Text(error).foregroundStyle(.orange)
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
                HStack {
                    Button("Sincronizza ora") { Task { await state.syncCalendar() } }
                    Spacer()
                    Button("Rimuovi calendari ClasseViva…", role: .destructive) { confirmRemove = true }
                }
            }
            .disabled(!enabled || !state.calendar.hasAccess)
        }
        .formStyle(.grouped)
        .onAppear { if state.calendar.hasAccess { sources = state.calendar.availableSources() } }
        .onChange(of: enabled) { if enabled { Task { await state.syncCalendar() } } }
        .onChange(of: includeHomework) { Task { await state.syncCalendar() } }
        .onChange(of: homeworkHour) { Task { await state.syncCalendar() } }
        .onChange(of: eventMinutes) { Task { await state.syncCalendar() } }
        .confirmationDialog("Rimuovere i calendari ClasseViva?", isPresented: $confirmRemove) {
            Button("Rimuovi", role: .destructive) {
                try? state.calendar.removeCalendars()
                enabled = false
                state.lastSyncReport = nil
            }
        } message: {
            Text("I due calendari e i loro eventi verranno eliminati da tutti i dispositivi. I dati su ClasseViva non vengono toccati.")
        }
    }
}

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
                        Text(error).foregroundStyle(.orange)
                    }
                }
                Section {
                    HStack {
                        Button("Aggiorna ora") { Task { await state.refreshClassroom(); await state.syncCalendar() } }
                        Spacer()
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

    var body: some View {
        Form {
            Section {
                LabeledContent("Studente", value: state.snapshot.studentName ?? "—")
                if let school = state.snapshot.card?.schoolDescription, !school.isEmpty {
                    LabeledContent("Scuola", value: school)
                }
                if let updated = state.snapshot.updatedAt {
                    LabeledContent("Ultimo aggiornamento", value: updated.formatted(.dateTime.day().month().hour().minute().locale(Fmt.locale)))
                }
            }
            Section {
                Toggle("Apri al login", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { state.opensAtLogin = opensAtLogin }
                Text("Chiudendo la finestra l'app resta attiva e aggiorna il Calendario ogni 30 minuti.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Button("Esci…", role: .destructive) { confirmLogout = true }
                    .disabled(state.phase != .ready)
            }
        }
        .formStyle(.grouped)
        .onAppear { opensAtLogin = state.opensAtLogin }
        .confirmationDialog("Uscire da ClasseViva?", isPresented: $confirmLogout) {
            Button("Esci e rimuovi i calendari", role: .destructive) { Task { await state.logout(removeCalendars: true) } }
            Button("Esci e mantieni i calendari") { Task { await state.logout(removeCalendars: false) } }
        } message: {
            Text("Le credenziali verranno cancellate dal Portachiavi.")
        }
    }
}
