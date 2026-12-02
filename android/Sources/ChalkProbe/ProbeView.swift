import ClasseVivaKit
import SwiftUI

/// Schermata di prova della fase 0: carta, intestazione, pillola e anelli sono i componenti veri del DesignSystem
/// dell'app (condiviso con un link simbolico); il grafico è disegnato a mano con `Path`.
struct ProbeView: View {
    @State var state = AppState(demo: true)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Chalk").font(.largeTitle.bold()).foregroundStyle(Color.white)
                Text("Demo: \(state.snapshot.studentName ?? "—") · \(state.snapshot.grades.count) voti · \(state.snapshot.agenda.count) eventi")
                    .font(.footnote).foregroundStyle(Color.gray)
                Card {
                    VStack(alignment: .leading, spacing: 8) {
                        CardHeader(title: "Scienze motorie", symbol: "figure.run", tint: Palette.positive, trailing: "10:00")
                        Pill(text: "Verifica", tint: Palette.test)
                        Text("Verifica teorica scritta: la resistenza, formula fct, muscoli addominali")
                            .font(.body)
                    }
                }
                HStack(spacing: 16) {
                    GradeRing(average: 7.5, size: 84)
                    GradeRing(average: 5.5, size: 84)
                    GradeRing(average: 4, size: 84)
                }
                chart
                ProgressView(value: 0.4).tint(Palette.event)
            }
            .padding(20)
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
        .task { state.loadDemo() }
    }

    private var chart: some View {
        let points: [(Double, Double)] = [(0, 0.55), (0.2, 0.7), (0.4, 0.6), (0.6, 0.8), (0.8, 0.72), (1, 0.9)]
        return Path { path in
            for (index, point) in points.enumerated() {
                let position = CGPoint(x: point.0 * 300, y: (1 - point.1) * 120)
                if index == 0 { path.move(to: position) } else { path.addLine(to: position) }
            }
        }
        .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        .frame(width: 300, height: 120)
        .padding(14)
    }
}
