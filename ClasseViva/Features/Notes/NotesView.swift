import ClasseVivaKit
import SwiftUI

extension DisciplinaryNote.Kind {
    var title: String {
        switch self {
        case .teacher: "Annotazione"
        case .disciplinary: "Nota disciplinare"
        case .warning: "Richiamo"
        case .sanction: "Sanzione disciplinare"
        }
    }

    var tint: Color {
        switch self {
        case .teacher: Palette.info
        case .warning: Palette.warning
        case .disciplinary, .sanction: Palette.negative
        }
    }
}

/// Note del registro: annotazioni dei docenti, note disciplinari, richiami e sanzioni.
struct NotesView: View {
    @Environment(AppState.self) var state
    @State var reading: Int?
    @State var error: String?

    var body: some View {
        let notes = state.snapshot.notes
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PageHeader(title: "Note")
                if notes.isEmpty {
                    ChalkEmptyState("Nessuna nota", systemImage: "checkmark.bubble")
                        .padding(.top, 40)
                } else {
                    ForEach(notes) { row($0) }
                }
            }
            .pagePadding()
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Note")
        .alert("Impossibile aprire la nota", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private func row(_ note: DisciplinaryNote) -> some View {
        let kind = note.kind
        let tint = kind?.tint ?? .secondary
        return Card(tint: note.isRead ? nil : tint, padding: 14) {
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2).fill(tint.gradient).frame(width: 4)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Pill(text: kind?.title ?? "Nota", tint: tint)
                        if let date = note.date {
                            Text(Fmt.long(date)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if !note.isRead { Circle().fill(tint).frame(width: 8, height: 8) }
                    }
                    if !note.text.isEmpty {
                        Text(note.text)
                            .font(.body)
                            .chalkSelectable()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !note.isRead {
                        // Il registro mostra la nota come letta solo dopo averla aperta: si fa solo su richiesta.
                        Button {
                            open(note)
                        } label: {
                            if reading == note.evtId {
                                ProgressView().chalkControlSize(.small)
                            } else {
                                Label(note.text.isEmpty ? "Leggi" : "Segna come letta", systemImage: "eye")
                            }
                        }
                        .buttonStyle(.bordered)
                        .chalkControlSize(.small)
                        .disabled(reading != nil)
                    }
                    if let teacher = note.teacherName {
                        Label(teacher, systemImage: "person.fill").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func open(_ note: DisciplinaryNote) {
        reading = note.evtId
        Task {
            defer { reading = nil }
            do { try await state.read(note) } catch { self.error = error.localizedDescription }
        }
    }
}

#if DEBUG && !os(Android)
#Preview {
    NavigationStack { NotesView() }.previewEnvironment(section: .notes)
}
#endif
