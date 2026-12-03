#if os(iOS) || os(Android)
import ClasseVivaKit
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// In cima alle Impostazioni, solo se c'è una versione nuova.
struct UpdateSection: View {
    @Environment(UpdateModel.self) var updates: UpdateModel?

    var body: some View {
        if let updates, let update = updates.available {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    chalkLabel("Versione \(update.version) (\(update.build)) disponibile", "arrow.down.circle.fill")
                        .foregroundStyle(Palette.warning)
                    if let notes = update.notes {
                        Text(notes)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Link(destination: update.downloadURL) {
                    #if os(Android)
                    chalkLabel("Scarica APK", "safari")
                    #else
                    chalkLabel("Scarica IPA", "safari")
                    #endif
                }
                Button("Ignora questa versione") { updates.ignoreAvailable() }
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// "Segnala un problema", con la versione dell'app sotto.
struct SupportSection: View {
    @State var showReport = false

    var body: some View {
        Section {
            Button { showReport = true } label: {
                chalkLabel("Segnala un problema", "ladybug")
            }
            .sheet(isPresented: $showReport) {
                ReportProblemView()
            }
        } footer: {
            Text(UpdateModel.versionText)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
    }
}

/// L'ingranaggio delle Impostazioni, con il pallino quando c'è una versione nuova.
struct SettingsLabel: View {
    @Environment(UpdateModel.self) var updates: UpdateModel?

    var body: some View {
        Label {
            Text("Impostazioni")
        } icon: {
            chalkIcon("gearshape")
                .overlay(alignment: .topTrailing) {
                    if updates?.available != nil {
                        Circle()
                            .fill(Palette.warning)
                            .frame(width: 8, height: 8)
                            .offset(x: 3, y: -3)
                    }
                }
        }
    }
}

/// La segnalazione di un problema: nessun server, la manda lo studente da GitHub. Il modulo "Bug report" si apre già compilato
/// con la nota e la diagnostica (versione, dispositivo, stato, ultime righe del registro, già ripulite da dati personali).
struct ReportProblemView: View {
    @Environment(AppState.self) var state
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dismiss) var dismiss
    @Environment(\.openURL) var openURL
    @State var note = ""
    @State var report: DiagnosticReport?
    @State var copied = false

    private var message: String { report?.text(note: note) ?? note }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Cosa è successo?", text: $note, axis: .vertical)
                        #if os(Android)
                        .lineLimit(8)
                        #else
                        .lineLimit(3...8)
                        #endif
                } footer: {
                    Text("Non scrivere password, voti o nomi. Si apre GitHub: lì puoi rivedere tutto prima di inviare.")
                }
                Section {
                    Button { openIssue() } label: {
                        chalkLabel("Apri su GitHub", "arrow.up.right.square")
                    }
                    Button {
                        Clipboard.copy(message)
                        copied = true
                    } label: {
                        chalkLabel(copied ? "Copiato" : "Copia il testo", copied ? "checkmark" : "doc.on.doc")
                    }
                }
                .disabled(report == nil)
                Section {
                    if let report {
                        Text(report.text())
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .chalkSelectable()
                    } else {
                        ProgressView()
                    }
                }
            }
            .navigationTitle("Segnala un problema")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") { dismiss() }
                }
            }
            .onChange(of: note) { _, _ in copied = false }
            .task { report = await makeReport() }
        }
    }

    /// Apre il modulo di GitHub già compilato; se il registro non entra nell'indirizzo, lo copia negli appunti.
    private func openIssue() {
        guard let report else { return }
        let draft = report.issueDraft(note: note)
        if !draft.includesFullReport {
            Clipboard.copy(report.text(note: note))
            copied = true
        }
        openURL(draft.url)
    }

    private func makeReport() async -> DiagnosticReport {
        let device = deviceInfo()
        let status = DiagnosticReport.Status(
            snapshot: state.snapshot,
            loggedIn: state.phase == .ready || state.phase == .calendarOnboarding,
            libretto: librettoDescription,
            calendarAuthorized: state.calendar.hasAccess)
        let lines = await DiagnosticLog.shared.lines(last: DiagnosticReport.maxLogLines)
        return DiagnosticReport(app: .init(info: Bundle.main.infoDictionary), device: device, status: status, logLines: lines)
    }

    private func deviceInfo() -> DiagnosticReport.DeviceInfo {
        let language = Locale.preferredLanguages.first ?? Locale.current.identifier
        let theme = colorScheme == .dark ? "scuro" : "chiaro"
        #if os(Android)
        return DiagnosticReport.DeviceInfo(
            model: DiagnosticReport.DeviceInfo.modelIdentifier(),
            system: ProcessInfo.processInfo.operatingSystemVersionString.contains(where: \.isNumber)
                ? "Android \(ProcessInfo.processInfo.operatingSystemVersionString)" : "Android",
            kind: "Android", language: language, theme: theme)
        #else
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        return DiagnosticReport.DeviceInfo(
            model: DiagnosticReport.DeviceInfo.modelIdentifier(),
            system: "\(isPad ? "iPadOS" : "iOS") \(DiagnosticReport.DeviceInfo.systemVersion())",
            kind: isPad ? "iPad" : "iPhone", language: language, theme: theme)
        #endif
    }

    private var librettoDescription: String {
        switch state.librettoAccess {
        case .cie: "CIE"
        case .parent: "genitore"
        case .student: state.librettoConfig != nil ? "studente" : "non disponibile"
        }
    }
}
#endif
