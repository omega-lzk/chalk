import ClasseVivaKit
import SwiftUI

extension TimetableStatus {
    /// Perché non c'è l'orario (Mac e iOS).
    var message: String? {
        switch self {
        case .ok: nil
        case .noNotice: "Nessuna circolare con l'orario in bacheca"
        case .classNotFound(let code, _): "Classe \(code) non trovata nell'orario in bacheca"
        case .ambiguous(let labels): "Più classi possibili nell'orario: \(labels.joined(separator: ", "))"
        case .unreadable: "Orario in bacheca non leggibile"
        }
    }
}

#if os(iOS)
/// Elenco delle classi del PDF d'orario, per scegliere la propria quando quella del registro non si trova
/// o corrisponde a più righe. Va dentro una `NavigationStack` (foglio da Oggi) o vi si arriva da Impostazioni.
struct TimetableClassList: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    /// Prima le etichette possibili (se ambigua), poi tutte quelle del PDF.
    private var labels: [String] {
        let suggested = state.snapshot.timetableStatus?.labels ?? []
        let all = state.snapshot.timetableLabels
        var seen = Set<String>()
        return (suggested + all).filter { seen.insert($0).inserted }
    }

    var body: some View {
        List {
            if state.timetableChoice != nil {
                Section {
                    Button("Automatica") { choose(nil) }
                }
            }
            Section {
                ForEach(labels, id: \.self) { label in
                    Button {
                        choose(label)
                    } label: {
                        HStack {
                            Text(label).foregroundStyle(.primary)
                            Spacer()
                            if state.snapshot.timetable?.className == ClassCode.normalize(label) {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Scegli la classe")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if state.isLoadingTimetable { ProgressView() }
        }
        // Durante un aggiornamento la scelta verrebbe sovrascritta dal risultato in arrivo.
        .disabled(state.isLoadingTimetable || state.isRefreshing)
    }

    private func choose(_ label: String?) {
        Task {
            await state.chooseTimetableClass(label)
            dismiss()
        }
    }
}

/// Foglio aperto dalla scheda Orario di Oggi.
struct TimetableClassSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TimetableClassList()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Annulla") { dismiss() }
                    }
                }
        }
    }
}
#endif
