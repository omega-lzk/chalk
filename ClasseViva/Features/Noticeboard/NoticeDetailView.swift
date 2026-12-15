#if os(iOS)
import ClasseVivaKit
import SwiftUI

/// Una comunicazione aperta: testo completo, conferme e il tasto per gli allegati (che si aprono nel popup).
/// Aprirla la segna come letta sul registro, come dal sito.
struct NoticeDetailView: View {
    let notice: Notice
    @Environment(AppState.self) private var state
    @State private var loading = false
    @State private var error: String?
    @State private var showsAttachments = false

    /// La versione aggiornata (letta, risposte) se nel frattempo è cambiata.
    private var current: Notice {
        state.snapshot.notices.first { $0.pubId == notice.pubId } ?? notice
    }

    var body: some View {
        let notice = current
        let attachments = notice.attachments ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    if let category = notice.cntCategory { Pill(text: category.capitalizedFirst, tint: .accentColor) }
                    if let date = notice.date {
                        Text(Fmt.long(date)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(notice.title)
                    .font(.title3.weight(.semibold))
                    .textSelection(.enabled)
                if notice.asksConfirmation || notice.needReply == true || notice.needFile == true {
                    NoticeActions(notice: notice)
                }
                if !attachments.isEmpty {
                    Button {
                        showsAttachments = true
                    } label: {
                        Label(attachments.count == 1 ? "1 allegato" : "\(attachments.count) allegati", systemImage: "paperclip")
                    }
                    .buttonStyle(.glass)
                }
                content(notice)
            }
            .pagePadding()
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Comunicazione")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsAttachments) {
            NoticeAttachmentsSheet(notice: notice)
        }
        .task { await load() }
    }

    @ViewBuilder private func content(_ notice: Notice) -> some View {
        if let text = state.snapshot.noticeTexts[notice.pubId], text != notice.title {
            Card(padding: 16) {
                Text(text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        } else if loading {
            ProgressView().frame(maxWidth: .infinity).padding(.top, 20)
        } else if let error {
            Label(error, systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else if state.isDemo {
            Text("Nella demo il testo non è disponibile.").foregroundStyle(.secondary)
        } else if notice.attachments?.isEmpty == false {
            Text("Il contenuto è negli allegati.").foregroundStyle(.secondary)
        } else {
            Text("La comunicazione non ha altro testo.").foregroundStyle(.secondary)
        }
    }

    private func load() async {
        guard !state.isDemo else { return }
        loading = state.snapshot.noticeTexts[notice.pubId] == nil
        defer { loading = false }
        do {
            try await state.open(notice)
            error = nil
        } catch {
            // Senza rete resta il testo già salvato, se c'è.
            if state.snapshot.noticeTexts[notice.pubId] == nil { self.error = error.localizedDescription }
        }
    }
}
#endif
