import ClasseVivaKit
import QuickLook
import SwiftUI

struct NoticeboardView: View {
    @Environment(AppState.self) private var state
    @State private var query = ""
    @State private var category: String? = nil
    @State private var opening: Int?
    @State private var error: String?
    @State private var preview: URL?
    @State private var onlyToConfirm = false
    @State private var confirming: (notice: Notice, answer: ClasseVivaClient.NoticeAnswer)?
    @State private var answering: Int?
    @Environment(\.isCompact) private var isCompact

    private var categories: [String] {
        Array(Set(state.snapshot.notices.compactMap { $0.cntCategory?.capitalizedFirst })).sorted()
    }

    private var notices: [Notice] {
        state.snapshot.notices.filter { notice in
            (!onlyToConfirm || state.needsConfirmation(notice))
                && (category == nil || notice.cntCategory?.capitalizedFirst == category)
                && (query.isEmpty || notice.title.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: "Bacheca")

                let toConfirm = state.noticesToConfirm.count
                if categories.count > 1 || toConfirm > 0 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            chip("Tutte", selected: category == nil && !onlyToConfirm) { category = nil; onlyToConfirm = false }
                            if toConfirm > 0 || onlyToConfirm {
                                chip("Da confermare (\(toConfirm))", selected: onlyToConfirm) { onlyToConfirm.toggle() }
                            }
                            ForEach(categories, id: \.self) { c in
                                chip(c, selected: category == c) { category = c }
                            }
                        }
                    }
                    .scrollIndicators(.never)
                }

                if notices.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .padding(.top, 40)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(notices) { notice in row(notice) }
                    }
                }
            }
            .pagePadding()
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .searchable(text: $query, prompt: "Cerca nelle comunicazioni")
        .navigationTitle("Bacheca")
        .quickLookPreview($preview)
        .confirmationDialog(confirmTitle, isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
                            titleVisibility: .visible, presenting: confirming) { request in
            Button(confirmButton(request.answer)) { send(request.notice, request.answer) }
            Button("Annulla", role: .cancel) {}
        } message: { request in
            Text(request.notice.title)
        }
        .alert("Operazione non riuscita", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.glass)
            .tint(selected ? .accentColor : nil)
            .fontWeight(selected ? .semibold : .regular)
    }

    private func row(_ notice: Notice) -> some View {
        Card(padding: 14) {
            HStack(alignment: .top, spacing: 14) {
                Circle()
                    .fill(state.needsConfirmation(notice) ? Palette.warning : notice.isRead ? Color.clear : Color.accentColor)
                    .frame(width: 8, height: 8)
                    .padding(.top, 6)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        if let category = notice.cntCategory { Pill(text: category.capitalizedFirst, tint: .accentColor) }
                        if let date = notice.date {
                            Text(Fmt.long(date)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Text(notice.title)
                        .font(.headline.weight(notice.isRead ? .regular : .semibold))
                        .textSelection(.enabled)
                    if notice.asksConfirmation || notice.needReply == true || notice.needFile == true {
                        actions(notice)
                    }
                    if let attachments = notice.attachments, !attachments.isEmpty {
                        let layout = isCompact ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                               : AnyLayout(HStackLayout(spacing: 8))
                        layout {
                            ForEach(attachments) { attachment in
                                Button {
                                    open(notice, attachment)
                                } label: {
                                    if opening == attachment.attachNum + notice.pubId * 100 {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Label(attachment.fileName ?? "Allegato \(attachment.attachNum)", systemImage: "doc.richtext")
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    /// Presa visione e adesione: un pulsante finché non sono date, poi la conferma in verde.
    @ViewBuilder private func actions(_ notice: Notice) -> some View {
        let reply = state.snapshot.noticeReplies[notice.pubId]
        HStack(spacing: 8) {
            if notice.needSign == true {
                if reply?.replSign == true {
                    done("Presa visione confermata")
                } else {
                    actionButton(notice, "Conferma presa visione", symbol: "checkmark.seal", answer: .sign(true))
                }
            }
            if notice.needJoin == true {
                if reply?.replJoin == true {
                    done("Adesione confermata")
                } else {
                    actionButton(notice, "Aderisci", symbol: "hand.raised", answer: .join)
                }
            }
            if notice.needReply == true || notice.needFile == true {
                Pill(text: "Risposta dal sito ClasseViva", tint: .secondary)
            }
        }
    }

    private func done(_ text: String) -> some View {
        Label(text, systemImage: "checkmark.seal.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Palette.positive)
    }

    private func actionButton(_ notice: Notice, _ title: String, symbol: String,
                              answer: ClasseVivaClient.NoticeAnswer) -> some View {
        Button {
            confirming = (notice, answer)
        } label: {
            if answering == notice.pubId {
                ProgressView().controlSize(.small)
            } else {
                Label(title, systemImage: symbol)
            }
        }
        .buttonStyle(.borderedProminent)
        .tint(Palette.warning)
        .controlSize(.small)
        .disabled(answering != nil)
    }

    private var confirmTitle: String {
        switch confirming?.answer {
        case .join?: "Confermi l'adesione?"
        default: "Confermi la presa visione?"
        }
    }

    private func confirmButton(_ answer: ClasseVivaClient.NoticeAnswer) -> String {
        switch answer {
        case .join: "Aderisci"
        case .sign: "Conferma presa visione"
        }
    }

    private func send(_ notice: Notice, _ answer: ClasseVivaClient.NoticeAnswer) {
        answering = notice.pubId
        Task {
            defer { answering = nil }
            do {
                try await state.answer(notice, with: answer)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    /// Scarica l'allegato in una cartella temporanea e lo apre con l'app predefinita (su iOS in anteprima).
    private func open(_ notice: Notice, _ attachment: Notice.Attachment) {
        guard !state.isDemo else {
            error = "Nella demo gli allegati non sono disponibili."
            return
        }
        opening = attachment.attachNum + notice.pubId * 100
        Task {
            defer { opening = nil }
            do {
                let data = try await state.client.attachment(of: notice, number: attachment.attachNum)
                let name = attachment.fileName?.replacingOccurrences(of: "/", with: "-") ?? "allegato-\(notice.pubId).pdf"
                let url = FileManager.default.temporaryDirectory.appending(path: name)
                try data.write(to: url)
                state.markNoticeRead(notice)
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

#if DEBUG
#Preview {
    NavigationStack { NoticeboardView() }.previewEnvironment(section: .noticeboard)
}
#endif
