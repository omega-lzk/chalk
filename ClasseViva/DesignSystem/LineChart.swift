import ClasseVivaKit
import SwiftUI

/// Un punto del grafico; `color` colora solo il pallino (altrimenti quello della serie).
struct ChartPoint: Identifiable {
    let id: Int
    let x: Double
    let y: Double
    var color: Color?
}

struct ChartSeries: Identifiable {
    let id: String
    var color: Color
    var lineWidth: CGFloat = 1.5
    var points: [ChartPoint]
    var showsPoints = true
    var fillsArea = false
}

/// Grafico a linee disegnato a mano (`Path`): su Android, dove non c'è `Charts` di Apple. Asse y a sinistra, soglia tratteggiata.
struct PortableLineChart: View {
    let series: [ChartSeries]
    var yDomain: ClosedRange<Double> = 0...10
    var yTicks: [Double] = [0, 2, 4, 6, 8, 10]
    var ruleY: Double? = 6

    private let leftInset: CGFloat = 24
    private let verticalInset: CGFloat = 6

    var body: some View {
        GeometryReader { geometry in
            let plotWidth = max(geometry.size.width - leftInset - 8, 1)
            let plotHeight = max(geometry.size.height - 2 * verticalInset, 1)
            let scale = ChartScale(xDomain: ChartScale.domain(of: series.flatMap { $0.points.map { $0.x } }), yDomain: yDomain,
                                   width: Double(plotWidth), height: Double(plotHeight))
            ZStack(alignment: .topLeading) {
                ForEach(yTicks, id: \.self) { tick in
                    let y = verticalInset + CGFloat(scale.y(tick))
                    Path { path in
                        path.move(to: CGPoint(x: leftInset, y: y))
                        path.addLine(to: CGPoint(x: leftInset + plotWidth, y: y))
                    }
                    .stroke(Color.gray.opacity(0.18), lineWidth: 0.5)
                    Text("\(Int(tick))").font(.caption2).foregroundStyle(.secondary)
                        .frame(width: 18, alignment: .trailing)
                        .offset(x: 0, y: y - 7)
                }
                if let ruleY {
                    let y = verticalInset + CGFloat(scale.y(ruleY))
                    Path { path in
                        path.move(to: CGPoint(x: leftInset, y: y))
                        path.addLine(to: CGPoint(x: leftInset + plotWidth, y: y))
                    }
                    .stroke(Color.gray.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
                ForEach(series) { item in
                    seriesView(item, scale: scale)
                }
            }
        }
    }

    private func position(_ point: ChartPoint, scale: ChartScale) -> CGPoint {
        CGPoint(x: leftInset + CGFloat(scale.x(point.x)), y: verticalInset + CGFloat(scale.y(point.y)))
    }

    @ViewBuilder
    private func seriesView(_ item: ChartSeries, scale: ChartScale) -> some View {
        if item.fillsArea, item.points.count >= 2 {
            Path { path in
                let first = position(item.points[0], scale: scale)
                path.move(to: CGPoint(x: first.x, y: verticalInset + CGFloat(scale.y(yDomain.lowerBound))))
                for point in item.points { path.addLine(to: position(point, scale: scale)) }
                let last = position(item.points[item.points.count - 1], scale: scale)
                path.addLine(to: CGPoint(x: last.x, y: verticalInset + CGFloat(scale.y(yDomain.lowerBound))))
                path.closeSubpath()
            }
            .fill(item.color.opacity(0.12))
        }
        if item.points.count >= 2 {
            Path { path in
                for (index, point) in item.points.enumerated() {
                    if index == 0 { path.move(to: position(point, scale: scale)) } else { path.addLine(to: position(point, scale: scale)) }
                }
            }
            .stroke(item.color, style: StrokeStyle(lineWidth: item.lineWidth, lineCap: .round, lineJoin: .round))
        }
        if item.showsPoints {
            ForEach(item.points) { point in
                let center = position(point, scale: scale)
                Circle()
                    .fill(point.color ?? item.color)
                    .frame(width: 6, height: 6)
                    .offset(x: center.x - 3, y: center.y - 3)
            }
        }
    }
}
