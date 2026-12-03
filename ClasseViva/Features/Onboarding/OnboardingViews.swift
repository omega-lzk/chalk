import ClasseVivaKit
import SwiftUI

/// Sfondo sfumato animato condiviso dalle schermate di benvenuto.
struct OnboardingBackground: View {
    var body: some View {
        #if os(Android)
        // Su Android, per ora, un gradiente fisso al posto della maglia animata.
        LinearGradient(colors: [Color(red: 0.25, green: 0.30, blue: 0.85), Color(red: 0.55, green: 0.45, blue: 0.95), Color(red: 0.95, green: 0.50, blue: 0.60)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .ignoresSafeArea()
        #else
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let t = Float(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60))
            let wobble = 0.08 * sin(t * 0.35)
            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [0.5 + wobble, 0.5 - wobble], [1, 0.5],
                    [0, 1], [0.5, 1], [1, 1]
                ],
                colors: [
                    Color(red: 0.25, green: 0.30, blue: 0.85), Color(red: 0.45, green: 0.35, blue: 0.95), Color(red: 0.95, green: 0.50, blue: 0.35),
                    Color(red: 0.20, green: 0.50, blue: 0.90), Color(red: 0.55, green: 0.45, blue: 0.95), Color(red: 0.98, green: 0.60, blue: 0.40),
                    Color(red: 0.15, green: 0.60, blue: 0.75), Color(red: 0.35, green: 0.40, blue: 0.85), Color(red: 0.85, green: 0.40, blue: 0.55)
                ])
        }
        .ignoresSafeArea()
        #endif
    }
}

struct LoginView: View {
    @Environment(AppState.self) var state
    @State var uid = ""
    @State var password = ""
    @State var isLoading = false
    @State var error: String?
    @FocusState var focused: Field?

    enum Field { case uid, password }

    #if os(macOS)
    private static let tagline = "Il registro, finalmente a casa sul Mac."
    private static let keychainNote = "Le credenziali restano nel Portachiavi di questo Mac."
    #else
    private static let tagline = "Il registro, finalmente a portata di mano."
    private static let keychainNote = "Le credenziali restano nel Portachiavi di questo dispositivo."
    #endif

    var body: some View {
        ZStack {
            OnboardingBackground()

            VStack(spacing: 28) {
                VStack(spacing: 10) {
                    chalkIcon("graduationcap.fill")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 84, height: 84)
                        .chalkGlass(cornerRadius: 24, tint: .white.opacity(0.15))
                    Text("Chalk")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(Self.tagline)
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.85))
                }

                VStack(spacing: 12) {
                    TextField("Codice utente o email", text: $uid)
                        .textContentType(.username)
                        .plainTextEntry()
                        .focused($focused, equals: .uid)
                        .onSubmit { focused = .password }
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                        .focused($focused, equals: .password)
                        .onSubmit(submit)

                    if let error {
                        chalkLabel(error, "exclamationmark.circle.fill")
                            .font(.callout)
                            .foregroundStyle(Palette.negative)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(.opacity)
                    }

                    Button(action: submit) {
                        Group {
                            if isLoading { ProgressView().chalkControlSize(.small) } else { Text("Accedi") }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .chalkProminentButton()
                    .chalkControlSize(.large)
                    .chalkDefaultAction()
                    .disabled(uid.isEmpty || password.isEmpty || isLoading)
                }
                .textFieldStyle(.roundedBorder)
                .chalkControlSize(.large)
                .padding(24)
                .frame(maxWidth: 360)
                .chalkGlass(cornerRadius: 28)

                chalkLabel(Self.keychainNote, "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.8))
                #if os(Android)
                Button("Prova con dati di esempio") {
                    state.wantsDemo = true
                }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                #endif
            }
            .animation(.smooth, value: error)
            .padding(.horizontal, 20)
        }
        .onAppear {
            focused = .uid
            error = state.lastError
        }
    }

    private func submit() {
        guard !uid.isEmpty, !password.isEmpty, !isLoading else { return }
        isLoading = true
        error = nil
        Task {
            do {
                try await state.login(uid: uid, password: password)
            } catch {
                self.error = error.localizedDescription
            }
            isLoading = false
        }
    }
}

struct CalendarOnboardingView: View {
    @Environment(AppState.self) var state
    @State var sources: [CalendarSourceOption] = []
    @State var granted = false
    @State var denied = false
    @AppStorage(Prefs.calendarSourceID) var sourceID = ""
    @AppStorage(Prefs.includeHomework) var includeHomework = true
    /// Domanda sulla religione: solo se non è già stata fatta (`ReligionQuestion`). Non si può saltare:
    /// finché non c'è una risposta i pulsanti per proseguire restano spenti.
    @State var asksLeavesReligion = false
    @State var leavesReligion: Bool?
    private var mustAnswerReligion: Bool { asksLeavesReligion && leavesReligion == nil }
    #if os(iOS)
    @AppStorage(Prefs.calendarDestination) var destination: CalendarDestination = .apple
    #endif

    private var headline: String {
        #if os(iOS)
        if destination == .google { return "Porta agenda e compiti in Google Calendar." }
        #endif
        return "Porta agenda e compiti nell'app Calendario:\nli vedrai su iPhone, Mac e Apple Watch."
    }

    var body: some View {
        ZStack {
            OnboardingBackground()

            // Scorrevole: su un iPhone piccolo il riquadro supera lo schermo e i pulsanti finirebbero fuori.
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 24) {
                        VStack(spacing: 10) {
                            chalkIcon("calendar.badge.plus")
                                .font(.system(size: 40, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 84, height: 84)
                                .chalkGlass(cornerRadius: 24, tint: .white.opacity(0.15))
                            Text(state.studentFirstName.isEmpty ? "Benvenuto!" : "Ciao \(state.studentFirstName)!")
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text(headline)
                                .multilineTextAlignment(.center)
                                .font(.title3)
                                .foregroundStyle(.white.opacity(0.85))
                        }

                        VStack(alignment: .leading, spacing: 16) {
                            if asksLeavesReligion {
                                Text("Esci da scuola durante l'ora di religione?").font(.headline)
                                Picker("Esci da scuola durante l'ora di religione?", selection: $leavesReligion) {
                                    Text("Sì").tag(Bool?.some(true))
                                    Text("No").tag(Bool?.some(false))
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                                .onChange(of: leavesReligion) { _, answer in
                                    if let answer {
                                        state.ircChoice = answer ? .leaves : .attends
                                        ReligionQuestion.markAsked()
                                    }
                                }
                                Divider()
                            }
                            #if os(iOS)
                            Picker("Dove salvare gli eventi", selection: $destination) {
                                Text("Calendario di sistema").tag(CalendarDestination.apple)
                                Text("Google Calendar").tag(CalendarDestination.google)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            #endif
                            FeatureRow(symbol: "calendar", tint: Palette.event,
                                       title: "Chalk – Agenda", detail: "Verifiche, compiti assegnati e annotazioni, con la materia")
                            FeatureRow(symbol: "book.closed.fill", tint: Palette.homework,
                                       title: "Chalk – Compiti", detail: "Le consegne di Google Classroom, con avviso la sera prima")

                            Divider()

                            #if os(iOS)
                            if destination == .google {
                                googleSetup
                            } else {
                                systemCalendarSetup
                            }
                            #else
                            systemCalendarSetup
                            #endif

                            Button("Non ora") {
                                Task { await state.finishCalendarOnboarding(enableSync: false) }
                            }
                            .buttonStyle(.borderless)
                            .frame(maxWidth: .infinity)
                            .disabled(mustAnswerReligion)
                        }
                        .padding(24)
                        .frame(maxWidth: 420)
                        .chalkGlass(cornerRadius: 28)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 32)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
                .chalkBounceBasedOnSize()
            }
        }
        .onAppear {
            asksLeavesReligion = ReligionQuestion.needsAsking()
            granted = state.calendar.hasAccess
            denied = state.calendar.accessWasDenied
            if granted { Task { sources = await state.calendar.availableSources() } }
        }
    }

    /// Calendario di sistema: permesso, account e "Sincronizza e inizia" (com'era prima di Google Calendar).
    @ViewBuilder private var systemCalendarSetup: some View {
        if granted {
            Toggle("Includi i compiti di Classroom", isOn: $includeHomework)
            if sources.count > 1 {
                Picker("Account", selection: $sourceID) {
                    Text("Automatico").tag("")
                    ForEach(sources) { Text($0.title).tag($0.id) }
                }
            }
            startButton
        } else {
            if denied {
                Text(CalendarSyncError.accessDenied.localizedDescription)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Button {
                Task {
                    granted = await state.calendar.requestAccess()
                    denied = !granted
                    if granted { sources = await state.calendar.availableSources() }
                }
            } label: {
                Text("Consenti accesso al Calendario").frame(maxWidth: .infinity)
            }
            .chalkProminentButton()
            .chalkControlSize(.large)
            .chalkDefaultAction()
            .disabled(mustAnswerReligion)
        }
    }

    private var startButton: some View {
        Button {
            Task { await state.finishCalendarOnboarding(enableSync: true) }
        } label: {
            Text("Sincronizza e inizia").frame(maxWidth: .infinity)
        }
        .chalkProminentButton()
        .chalkControlSize(.large)
        .chalkDefaultAction()
        .disabled(mustAnswerReligion)
    }

    #if os(iOS)
    /// Google Calendar: niente permesso del Calendario di sistema. Prima si sceglie se includere i compiti
    /// (l'accesso chiede anche Classroom), poi l'accesso a Google, poi "Sincronizza e inizia".
    /// Come "Consenti accesso al Calendario", l'accesso a Google resta spento finché manca la risposta sulla religione.
    @ViewBuilder private var googleSetup: some View {
        Toggle("Includi i compiti di Classroom", isOn: $includeHomework)
        GoogleCalendarLoginCard(features: includeHomework ? [.calendar, .classroom] : [.calendar])
            .disabled(mustAnswerReligion)
        if state.isGoogleCalendarConnected {
            startButton
        }
    }
    #endif
}

struct FeatureRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            chalkIcon(symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(tint.gradient, in: .rect(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}
