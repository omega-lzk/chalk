#if os(iOS) || os(Android)
import ClasseVivaKit
import SwiftUI

/// I voti presi in un giorno: voto, materia, tipo di prova e nota. Per l'Agenda e per Oggi.
/// Toccando una riga si apre la materia nella pagina Voti.
struct DayGradesList: View {
    @Environment(AppState.self) var state
    let grades: [Grade]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(grades) { grade in
                Button { state.openSubjectInGrades(grade.subject) } label: { row(grade).chalkTapArea() }
                    .buttonStyle(.plain)
                if grade.id != grades.last?.id { Divider().padding(.leading, 52) }
            }
        }
    }

    private func row(_ grade: Grade) -> some View {
        HStack(alignment: .top, spacing: 12) {
            GradeBadge(grade: grade, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(grade.subject)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if !grade.countsTowardAverage { Pill(text: "Non fa media", tint: Palette.info) }
                }
                if let kind = grade.componentDesc, !kind.isEmpty {
                    Text(kind.capitalizedFirst).font(.caption).foregroundStyle(.secondary)
                }
                if let notes = grade.notesForFamily, !notes.isEmpty {
                    Text(notes).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
    }
}
#endif
