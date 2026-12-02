import SwiftUI

/// Schermata di prova della fase 0 (docs/superpowers/plans/2026-12-02-android.md, task 3): una carta, una pillola,
/// un anello dei voti, un grafico a linee disegnato a mano e una barra di avanzamento, nei colori di Chalk, tema scuro.
struct ProbeView: View {
    private let indigo = Color(red: 0.53, green: 0.60, blue: 1.0)
    private let green = Color(red: 0.36, green: 0.85, blue: 0.52)
    private let red = Color(red: 1.0, green: 0.47, blue: 0.56)
    private let surface = Color(red: 0.11, green: 0.11, blue: 0.12)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Chalk").font(.largeTitle.bold()).foregroundStyle(Color.white)
                card
                HStack(spacing: 16) {
                    ring(value: 0.75, label: "7,5", tint: green)
                    ring(value: 0.55, label: "5,5", tint: Color(red: 1.0, green: 0.8, blue: 0.27))
                    ring(value: 0.40, label: "4", tint: red)
                }
                chart
                ProgressView(value: 0.4).tint(indigo)
            }
            .padding(20)
        }
        .background(Color.black)
        .preferredColorScheme(.dark)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Scienze motorie").font(.subheadline.weight(.semibold)).foregroundStyle(green)
                Spacer()
                Text("10:00").font(.caption).foregroundStyle(Color.gray)
            }
            pill("Verifica", tint: red)
            Text("Verifica teorica scritta: la resistenza, formula fct, muscoli addominali")
                .font(.body)
                .foregroundStyle(Color.white)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(surface))
    }

    private func pill(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(tint.opacity(0.13)))
    }

    private func ring(value: Double, label: String, tint: Color) -> some View {
        ZStack {
            Circle().stroke(tint.opacity(0.2), lineWidth: 8)
            Circle()
                .trim(from: 0, to: value)
                .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(label).font(.title3.bold()).foregroundStyle(tint)
        }
        .frame(width: 84, height: 84)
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
        .background(RoundedRectangle(cornerRadius: 20).fill(surface))
    }
}
