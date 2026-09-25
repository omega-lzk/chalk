import AuthenticationServices
import ClasseVivaKit
import SwiftUI

/// Compiti da Google Classroom: scadenze, stato della consegna, link al compito.
struct HomeworkView: View {
    @Environment(AppState.self) private var state
    @State private var scope: Scope = .upcoming

    enum Scope: String, CaseIterable { case upcoming = "Da consegnare", done = "Consegnati", all = "Tutti" }

    private let cal = CVDate.calendar

    private var groups: [(day: Date?, items: [ClassroomTask])] {
        let today = cal.startOfDay(for: .now)
        let filtered = state.snapshot.classroom.filter { task in
            switch scope {
            case .upcoming: !state.isDone(task) && (task.dueDay.map { $0 >= today } ?? true)
            case .done: state.isDone(task)
            case .all: true
            }
        }
        let grouped = Dictionary(grouping: filtered, by: \.dueDay)
        let days = grouped.keys.sorted { a, b in
            switch (a, b) {
            case let (a?, b?): scope == .done ? a > b : a < b
            case (nil, _): false
            case (_, nil): true
            }
        }
        return days.map { ($0, grouped[$0]!) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: "Compiti", subtitle: subtitle) {
                    if state.isClassroomConnected {
                        Picker("Mostra", selection: $scope) {
                            ForEach(Scope.allCases, id: \.self) { Text($0.rawValue) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                    }
                }

                if !state.isClassroomConnected {
                    ClassroomSetupCard()
                } else {
                    if let error = state.classroomError {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                    if scope == .upcoming, !state.missingTasks.isEmpty {
                        section(title: "Scaduti, non consegnati", tint: Palette.test, items: state.missingTasks, showDate: true)
                    }
                    if groups.isEmpty {
                        ContentUnavailableView(
                            scope == .done ? "Nessun compito consegnato" : "Tutto consegnato",
                            systemImage: scope == .done ? "tray" : "checkmark.seal",
                            description: Text(scope == .done ? "I compiti consegnati su Classroom compariranno qui."
                                                             : "Nessuna consegna in arrivo su Classroom."))
                            .padding(.top, 40)
                    }
                    ForEach(groups, id: \.day) { group in
                        section(title: group.day.map(dayTitle) ?? "Senza scadenza", tint: nil, items: group.items, showDate: false)
                    }
                }
            }
            .pagePadding()
            .frame(maxWidth: 860, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Compiti")
    }

    private func section(title: String, tint: Color?, items: [ClassroomTask], showDate: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(tint ?? .primary)
            Card(tint: tint, padding: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(items) { task in
                        ClassroomTaskRow(task: task, showDate: showDate)
                        if task.id != items.last?.id { Divider() }
                    }
                }
            }
        }
    }

    private var subtitle: String {
        guard state.isClassroomConnected else { return "Da Google Classroom" }
        let pending = state.snapshot.classroom.filter { !state.isDone($0) && !$0.isMissing }.count
        let account = state.classroomEmail.map { " · \($0)" } ?? ""
        return (pending == 0 ? "Niente da consegnare" : "\(pending) da consegnare") + account
    }

    private func dayTitle(_ day: Date) -> String {
        let relative = Fmt.relativeDay(day)
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: day).day ?? 0
        if cal.isDateInToday(day) || cal.isDateInTomorrow(day) || cal.isDateInYesterday(day) { return relative }
        return relative + (n > 0 ? " · tra \(n) giorni" : "")
    }
}

/// Collegamento a Google Classroom: Client ID + accesso con Google.
struct ClassroomSetupCard: View {
    @Environment(AppState.self) private var state
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @AppStorage(Prefs.googleClientID) private var clientID = ""
    @AppStorage(Prefs.googleClientSecret) private var clientSecret = ""
    @State private var isConnecting = false
    @State private var error: String?
    @State private var showGuide = false
    @Environment(\.isCompact) private var isCompact

    var body: some View {
        Card(tint: Palette.homework) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Image(systemName: "graduationcap.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Palette.homework.gradient, in: .rect(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Collega Google Classroom").font(.title3.weight(.semibold))
                        Text("Compiti, scadenze e stato di consegna, anche nel calendario “ClasseViva – Compiti”.")
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Client ID di Google").font(.subheadline.weight(.medium))
                    TextField("123456789-abc….apps.googleusercontent.com", text: $clientID)
                        .textFieldStyle(.roundedBorder)
                        .font(.body.monospaced())
                        .plainTextEntry()
                    SecureField("Client secret (solo se Google lo chiede)", text: $clientSecret)
                        .textFieldStyle(.roundedBorder)
                        .font(.body.monospaced())
                    DisclosureGroup("Come ottenerlo (5 minuti, una volta sola)", isExpanded: $showGuide) {
                        VStack(alignment: .leading, spacing: 6) {
                            step(1, "Apri console.cloud.google.com con un tuo account Google e crea un progetto.")
                            step(2, "In “API e servizi › Libreria” attiva **Google Classroom API**.")
                            step(3, "In “Schermata consenso OAuth” scegli *Esterno*, compila nome ed email, poi premi **Pubblica app** (non serve la verifica): in modalità “Test” Google scollega l'accesso ogni 7 giorni.")
                            step(4, "In “Credenziali › Crea credenziali › ID client OAuth” scegli tipo **iOS** e come Bundle ID scrivi `local.classeviva.mac`. Se usi un ID client di tipo *App desktop*, incolla anche il suo client secret.")
                            step(5, "Copia l'ID client qui sopra e premi **Accedi con Google**.")
                            Link("Apri Google Cloud Console", destination: URL(string: "https://console.cloud.google.com/apis/credentials")!)
                                .padding(.top, 4)
                        }
                        .padding(.top, 8)
                    }
                    .font(.callout)
                }

                if let message = error ?? state.classroomError {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }

                let layout = isCompact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                                       : AnyLayout(HStackLayout())
                layout {
                    Button {
                        Task { await connect() }
                    } label: {
                        if isConnecting { ProgressView().controlSize(.small) } else { Text("Accedi con Google") }
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(clientID.trimmingCharacters(in: .whitespaces).isEmpty || isConnecting)
                    if !isCompact { Spacer() }
                    Text("Accesso in sola lettura. I token restano nel Portachiavi.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(n)").font(.caption.weight(.bold)).foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(Palette.homework, in: .circle)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func connect() async {
        error = nil
        isConnecting = true
        defer { isConnecting = false }
        do {
            let request = try state.classroomRequest()
            let callback = try await webAuthenticationSession.authenticate(
                using: request.url,
                callbackURLScheme: request.callbackScheme,
                preferredBrowserSession: .shared)
            await state.finishClassroomLogin(callback: callback, request: request)
        } catch let authError as ASWebAuthenticationSessionError where authError.code == .canceledLogin {
            // L'utente ha chiuso la finestra: niente da segnalare.
        } catch {
            self.error = error.localizedDescription
        }
    }
}
