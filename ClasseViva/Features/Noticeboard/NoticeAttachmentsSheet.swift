#if os(iOS)
import ClasseVivaKit
import QuickLook
import SwiftUI

/// Il popup con gli allegati di una comunicazione: toccandone uno si scarica e si apre in anteprima.
struct NoticeAttachmentsSheet: View {
    let notice: Notice
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var opening: Int?
    @State private var preview: URL?
    @State private var error: String?

    var body: some View {
        let attachments = notice.attachments ?? []
        NavigationStack {
            List(attachments) { attachment in
                Button {
                    open(attachment)
                } label: {
                    HStack(spacing: 12) {
                        Label(attachment.fileName ?? "Allegato \(attachment.attachNum)", systemImage: "doc.richtext")
                            .foregroundStyle(.primary)
                        Spacer(minLength: 8)
                        if opening == attachment.attachNum {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.down.circle").foregroundStyle(.secondary)
                        }
                    }
                }
                .disabled(opening != nil)
            }
            .navigationTitle(attachments.count == 1 ? "Allegato" : "Allegati")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .quickLookPreview($preview)
        .alert("Operazione non riuscita", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private func open(_ attachment: Notice.Attachment) {
        guard !state.isDemo else {
            error = "Nella demo gli allegati non sono disponibili."
            return
        }
        opening = attachment.attachNum
        Task {
            defer { opening = nil }
            do {
                preview = try await state.download(attachment, of: notice)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
#endif
