#if os(iOS)
import ClasseVivaKit
import SwiftUI
import UIKit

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
                    chalkLabel("Scarica IPA", "safari")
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

/// Il testo della diagnostica da mandare a chi segue l'app. Lo invia lo studente: niente invio automatico.
struct ReportProblemView: View {
    @Environment(AppState.self) var state
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dismiss) var dismiss
    @State var note = ""
    @State var report: DiagnosticReport?
    @State var copied = false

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
                        chalkLabel("Invia", "square.and.arrow.up")
                    }
                    Button {
                        UIPasteboard.general.string = message
                        copied = true
                    } label: {
                        chalkLabel(copied ? "Copiato" : "Copia", copied ? "checkmark" : "doc.on.doc")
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
        case .student: state.librettoConfig != nil ? "studente" : "non disponibile"
        }
    }
}
#endif
