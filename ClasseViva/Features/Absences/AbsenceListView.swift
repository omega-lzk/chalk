#if os(iOS)
import ClasseVivaKit
import SwiftUI

/// L'elenco di un tipo di evento (assenze, ritardi o uscite), giustificati e no, con lo stato di ognuno
/// e il tasto Giustifica per quelli mancanti. Si apre toccando il riquadro in Assenze.
struct AbsenceListView: View {
    let kinds: [Absence.Kind]
    let title: String
    @Environment(AppState.self) private var state
    @State private var justifying: Absence?

    var body: some View {
        let items = state.snapshot.absences.filter { kinds.contains($0.kind) }
        ScrollView {
            if items.isEmpty {
                ContentUnavailableView("Nessun evento", systemImage: "hand.thumbsup")
                    .padding(.top, 40)
            } else {
                Card(padding: 6) {
                    VStack(spacing: 0) {
                        ForEach(items) { absence in
                            AbsenceRow(absence: absence) { justifying = $0 }
                            if absence.id != items.last?.id { Divider().padding(.leading, 60) }
                        }
                    }
                }
                .pagePadding()
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $justifying) { absence in
            JustifySheet(absence: absence)
        }
    }
}
#endif
