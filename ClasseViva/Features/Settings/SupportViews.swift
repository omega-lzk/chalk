#if os(iOS)
import ClasseVivaKit
import SwiftUI
import UIKit

/// In cima alle Impostazioni, solo se c'è una versione nuova.
struct UpdateSection: View {
    @Environment(UpdateModel.self) private var updates: UpdateModel?

    var body: some View {
        if let updates, let update = updates.available {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Versione \(update.version) (\(update.build)) disponibile", systemImage: "arrow.down.circle.fill")
                        .foregroundStyle(Palette.warning)
                    if let notes = update.notes {
                        Text(notes)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Link(destination: update.downloadURL) {
                    Label("Scarica IPA", systemImage: "safari")
                }
                Button("Ignora questa versione") { updates.ignoreAvailable() }
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// "Segnala un problema", con la versione dell'app sotto.
struct SupportSection: View {
    @State private var showReport = false

    var body: some View {
        Section {
            Button { showReport = true } label: {
                Label("Segnala un problema", systemImage: "ladybug")
            }
        } footer: {
            Text(UpdateModel.versionText)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
        .sheet(isPresented: $showReport) {
            ReportProblemView()
        }
    }
}

/// L'ingranaggio delle Impostazioni, con il pallino quando c'è una versione nuova.
struct SettingsLabel: View {
    @Environment(UpdateModel.self) private var updates: UpdateModel?

    var body: some View {
        Label {
            Text("Impostazioni")
        } icon: {
            Image(systemName: "gearshape")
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

/// Il testo della diagnostica da mandare a chi segue l'app. Lo invia lo studente: niente invio automatico.
struct ReportProblemView: View {
    @Environment(AppState.self) private var state
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var report: DiagnosticReport?
    @State private var copied = false

    private var message: String { report?.text(note: note) ?? note }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Cosa è successo?", text: $note, axis: .vertical)
                        .lineLimit(3...8)
                }
                Section {
                    ShareLink(item: message) {
                        Label("Invia", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        UIPasteboard.general.string = message
                        copied = true
                    } label: {
                        Label(copied ? "Copiato" : "Copia", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                }
                .disabled(report == nil)
                Section {
                    if let report {
                        Text(report.text())
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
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
            .onChange(of: note) { copied = false }
            .task { report = await makeReport() }
        }
    }

    private func makeReport() async -> DiagnosticReport {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let device = DiagnosticReport.DeviceInfo(
            model: DiagnosticReport.DeviceInfo.modelIdentifier(),
            system: "\(isPad ? "iPadOS" : "iOS") \(DiagnosticReport.DeviceInfo.systemVersion())",
            kind: isPad ? "iPad" : "iPhone",
            language: Locale.preferredLanguages.first ?? Locale.current.identifier,
            theme: colorScheme == .dark ? "scuro" : "chiaro")
        let status = DiagnosticReport.Status(
            snapshot: state.snapshot,
            loggedIn: state.phase == .ready || state.phase == .calendarOnboarding,
            libretto: librettoDescription,
            calendarAuthorized: state.calendar.hasAccess)
        let lines = await DiagnosticLog.shared.lines(last: DiagnosticReport.maxLogLines)
        return DiagnosticReport(app: .init(info: Bundle.main.infoDictionary), device: device, status: status, logLines: lines)
    }

    private var librettoDescription: String {
        switch state.librettoAccess {
        case .cie: "CIE"
        case .parent: "genitore"
        // Si carica solo aprendo Agenda o Assenze: finché non ci si passa non è un guasto.
        case .student:
            if state.librettoConfig != nil { "studente" }
            else if state.librettoError != nil { "non disponibile" }
            else { "non ancora caricato" }
        }
    }
}
#endif
