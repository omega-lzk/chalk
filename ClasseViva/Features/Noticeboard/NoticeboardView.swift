import ClasseVivaKit
import SwiftUI

struct NoticeboardView: View {
    @Environment(AppState.self) var state
    @State var query = ""
    @State var category: String? = nil
    @State var opening: Int?
    @State var error: String?
    @State var preview: URL?
    @State var onlyToConfirm = false
    @State var answering: Int?
    /// Circolare di cui si sta confermando l'adesione.
    @State var joining: Notice?
    @Environment(\.isCompact) var isCompact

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
                    ChalkEmptyState.search(text: query)
                        .padding(.top, 40)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(notices) { notice in row(notice) }
                    }
                }
            }
            .pagePadding()
            .chalkReadableWidth(900)
            .frame(maxWidth: .infinity)
        }
        .searchable(text: $query, prompt: "Cerca nelle comunicazioni")
        .navigationTitle("Bacheca")
        .chalkQuickLook($preview)
        .confirmationDialog("Confermi l'adesione?", isPresented: Binding(get: { joining != nil }, set: { if !$0 { joining = nil } }),
                            titleVisibility: .visible, presenting: joining) { notice in
            Button("Aderisci") { send(notice, .join) }
            Button("Annulla", role: .cancel) {}
        } message: { notice in
            Text(notice.title)
        }
        .alert("Operazione non riuscita", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .chalkGlassButton()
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
                        .chalkSelectable()
                    if notice.asksConfirmation || notice.needReply == true || notice.needFile == true {
                        actions(notice)
                    }
                    if let attachments = notice.attachments, !attachments.isEmpty {
                        ChalkAdaptiveStack(vertical: isCompact, verticalSpacing: 8, horizontalSpacing: 8) {
                            ForEach(attachments) { attachment in
                                Button {
                                    open(notice, attachment)
                                } label: {
                                    if opening == attachment.attachNum + notice.pubId * 100 {
                                        ProgressView().chalkControlSize(.small)
                                    } else {
                                        chalkLabel(attachment.fileName ?? "Allegato \(attachment.attachNum)", "doc.richtext")
                                    }
                                }
                                .buttonStyle(.bordered)
                                .chalkControlSize(.small)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    /// Presa visione con un tocco, senza conferma (è solo "ho letto"). Aderisci solo se la circolare lo chiede,
    /// con la conferma: è un impegno (uscita, corso…) e un tocco sbagliato iscrive.
    @ViewBuilder private func actions(_ notice: Notice) -> some View {
        let reply = state.snapshot.noticeReplies[notice.pubId]
        HStack(spacing: 8) {
            if notice.needSign == true {
                if reply?.replSign == true {
                    done("Presa visione confermata")
                } else {
                    actionButton(notice, "Presa visione", symbol: "checkmark.seal", prominent: true) {
                        send(notice, .sign(true))
                    }
                }
            }
            if notice.needJoin == true {
                if reply?.replJoin == true {
                    done("Adesione confermata")
                } else {
                    actionButton(notice, "Aderisci", symbol: "hand.raised", prominent: false) {
                        joining = notice
                    }
                }
            }
            if notice.needReply == true || notice.needFile == true {
                Pill(text: "Risposta dal sito ClasseViva", tint: .secondary)
            }
        }
    }

    @ViewBuilder private func actionButton(_ notice: Notice, _ title: String, symbol: String, prominent: Bool,
                                           action: @escaping () -> Void) -> some View {
        let button = Button(action: action) {
            if answering == notice.pubId {
                ProgressView().chalkControlSize(.small)
            } else {
                chalkLabel(title, symbol)
            }
        }
        .tint(Palette.warning)
        .chalkControlSize(.small)
        .disabled(answering != nil)
        if prominent { button.buttonStyle(.borderedProminent) } else { button.buttonStyle(.bordered) }
    }

    private func done(_ text: String) -> some View {
        chalkLabel(text, "checkmark.seal.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Palette.positive)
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
                try AttachmentFile.validate(data)
                let name = AttachmentFile.name(attachment.fileName, fallback: "allegato-\(notice.pubId)", data: data)
                // Su Android 9-12 la cartella temporanea non è quella dell'app: si usa la cache, condivisa con il FileProvider.
                #if os(Android)
                let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
                #else
                let folder = FileManager.default.temporaryDirectory
                #endif
                let url = folder.appending(path: name)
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

#if DEBUG && !os(Android)
#Preview {
    NavigationStack { NoticeboardView() }.previewEnvironment(section: .noticeboard)
}
#endif
