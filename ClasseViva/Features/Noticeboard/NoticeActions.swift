import ClasseVivaKit
import SwiftUI

/// Presa visione con un tocco, senza conferma (è solo "ho letto"). Aderisci solo se la circolare lo chiede,
/// con la conferma: è un impegno (uscita, corso…) e un tocco sbagliato iscrive.
struct NoticeActions: View {
    let notice: Notice
    @Environment(AppState.self) private var state
    @State private var answering = false
    /// Circolare di cui si sta confermando l'adesione.
    @State private var joining: Notice?
    @State private var error: String?

    var body: some View {
        let reply = state.snapshot.noticeReplies[notice.pubId]
        HStack(spacing: 8) {
            if notice.needSign == true {
                if reply?.replSign == true {
                    done("Presa visione confermata")
                } else {
                    actionButton("Presa visione", symbol: "checkmark.seal", prominent: true) {
                        send(.sign(true))
                    }
                }
            }
            if notice.needJoin == true {
                if reply?.replJoin == true {
                    done("Adesione confermata")
                } else {
                    actionButton("Aderisci", symbol: "hand.raised", prominent: false) {
                        joining = notice
                    }
                }
            }
            if notice.needReply == true || notice.needFile == true {
                Pill(text: "Risposta dal sito ClasseViva", tint: .secondary)
            }
        }
        .confirmationDialog("Confermi l'adesione?", isPresented: Binding(get: { joining != nil }, set: { if !$0 { joining = nil } }),
                            titleVisibility: .visible, presenting: joining) { notice in
            Button("Aderisci") { send(.join) }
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

    @ViewBuilder private func actionButton(_ title: String, symbol: String, prominent: Bool,
                                           action: @escaping () -> Void) -> some View {
        let button = Button(action: action) {
            if answering {
                ProgressView().controlSize(.small)
            } else {
                Label(title, systemImage: symbol)
            }
        }
        .tint(Palette.warning)
        .controlSize(.small)
        .disabled(answering)
        if prominent { button.buttonStyle(.borderedProminent) } else { button.buttonStyle(.bordered) }
    }

    private func done(_ text: String) -> some View {
        Label(text, systemImage: "checkmark.seal.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Palette.positive)
    }

    private func send(_ answer: ClasseVivaClient.NoticeAnswer) {
        answering = true
        Task {
            defer { answering = false }
            do {
                try await state.answer(notice, with: answer)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
