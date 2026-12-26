import ClasseVivaKit
import SwiftUI

/// Pagelle e documenti dello scrutinio: quelli scaricabili si aprono nell'app, gli esiti pubblicati
/// sul sito si aprono nel browser.
struct DocumentsView: View {
    @Environment(AppState.self) var state
    @Environment(\.openURL) var openURL
    @State var opening: String?
    @State var preview: URL?
    @State var error: String?

    var body: some View {
        let documents = state.snapshot.documents
        let reports = state.snapshot.schoolReports
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PageHeader(title: "Pagelle")
                if documents.isEmpty && reports.isEmpty {
                    ChalkEmptyState("Nessuna pagella", systemImage: "doc.text",
                                           description: Text("Compariranno qui dopo gli scrutini."))
                        .padding(.top, 40)
                }
                ForEach(documents) { document in
                    row(title: document.title, symbol: "doc.richtext.fill", busy: opening == document.hash) {
                        open(document)
                    }
                }
                ForEach(reports) { report in
                    row(title: report.title, symbol: "safari.fill", busy: false) {
                        if let url = report.url { openURL(url) }
                    }
                    .disabled(report.url == nil)
                }
            }
            .pagePadding()
            .chalkReadableWidth(900)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Pagelle")
        .chalkQuickLook($preview)
        .alert("Impossibile aprire il documento", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private func row(title: String, symbol: String, busy: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Card(padding: 14) {
                HStack(spacing: 14) {
                    chalkIcon(symbol)
                        .font(.title2)
                        .foregroundStyle(Palette.event)
                        .frame(width: 32)
                    Text(title).font(.headline).foregroundStyle(.primary).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    if busy {
                        ProgressView().chalkControlSize(.small)
                    } else {
                        chalkIcon("chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Palette.tertiary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func open(_ document: SchoolDocument) {
        guard !state.isDemo else {
            error = "Nella demo i documenti non sono disponibili."
            return
        }
        opening = document.hash
        Task {
            defer { opening = nil }
            do {
                let data = try await state.client.file(of: document)
                try AttachmentFile.validate(data)
                let name = AttachmentFile.name(document.title, fallback: "documento", data: data)
                // Su Android 9-12 la cartella temporanea non è quella dell'app: si usa la cache, condivisa con il FileProvider.
                #if os(Android)
                let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
                #else
                let folder = FileManager.default.temporaryDirectory
                #endif
                let url = folder.appending(path: name)
                try data.write(to: url)
                #if os(macOS)
                NSWorkspace.shared.open(url)
                #else
                preview = url
                #endif
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

#if DEBUG && !os(Android)
#Preview {
    NavigationStack { DocumentsView() }.previewEnvironment(section: .documents)
}
#endif
