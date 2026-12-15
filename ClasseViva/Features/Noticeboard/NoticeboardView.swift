import ClasseVivaKit
import SwiftUI

struct NoticeboardView: View {
    @Environment(AppState.self) private var state
    @State private var query = ""
    @State private var category: String? = nil
    @State private var onlyToConfirm = false
    #if os(iOS)
    /// Comunicazione aperta nel dettaglio e comunicazione di cui si mostrano gli allegati nel popup.
    @State private var opened: Notice?
    @State private var attachmentsOf: Notice?
    #else
    @State private var opening: Int?
    @State private var error: String?
    #endif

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
        #if os(iOS)
        .navigationDestination(item: $opened) { notice in
            NoticeDetailView(notice: notice)
        }
        .sheet(item: $attachmentsOf) { notice in
            NoticeAttachmentsSheet(notice: notice)
        }
        #else
        .alert("Operazione non riuscita", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
        #endif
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
                        #if os(iOS)
                        Spacer(minLength: 0)
                        attachmentCount(notice)
                        #endif
                    }
                    #if os(iOS)
                    Text(notice.title)
                        .font(.headline.weight(notice.isRead ? .regular : .semibold))
                    #else
                    Text(notice.title)
                        .font(.headline.weight(notice.isRead ? .regular : .semibold))
                        .textSelection(.enabled)
                    #endif
                    if notice.asksConfirmation || notice.needReply == true || notice.needFile == true {
                        NoticeActions(notice: notice)
                    }
                    #if os(macOS)
                    attachmentButtons(notice)
                    #endif
                }
                Spacer(minLength: 0)
            }
        }
        #if os(iOS)
        // Toccando la scheda si apre la comunicazione; i pulsanti dentro restano indipendenti.
        .contentShape(Rectangle())
        .onTapGesture { opened = notice }
        .accessibilityAddTraits(.isButton)
        #endif
    }

    #if os(iOS)
    /// Solo quanti sono: si aprono nel popup, toccando il numero o dalla comunicazione.
    @ViewBuilder private func attachmentCount(_ notice: Notice) -> some View {
        if let count = notice.attachments?.count, count > 0 {
            Button {
                attachmentsOf = notice
            } label: {
                Label("\(count)", systemImage: "paperclip")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel(count == 1 ? "1 allegato" : "\(count) allegati")
        }
    }
    #endif

    #if os(macOS)
    @ViewBuilder private func attachmentButtons(_ notice: Notice) -> some View {
        if let attachments = notice.attachments, !attachments.isEmpty {
            HStack(spacing: 8) {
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

    /// Scarica l'allegato in una cartella temporanea e lo apre con l'app predefinita.
    private func open(_ notice: Notice, _ attachment: Notice.Attachment) {
        guard !state.isDemo else {
            error = "Nella demo gli allegati non sono disponibili."
            return
        }
        opening = attachment.attachNum + notice.pubId * 100
        Task {
            defer { opening = nil }
            do {
                NSWorkspace.shared.open(try await state.download(attachment, of: notice))
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
    #endif
}

#if DEBUG
#Preview {
    NavigationStack { NoticeboardView() }.previewEnvironment(section: .noticeboard)
}
#endif
