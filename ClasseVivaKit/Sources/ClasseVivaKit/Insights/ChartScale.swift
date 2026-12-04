import Foundation

/// Dal dominio dei dati alle coordinate dell'area del grafico (origine in alto a sinistra, y verso il basso).
/// Serve ai grafici disegnati a mano su Android, dove non c'è `Charts` di Apple.
public struct ChartScale: Sendable {
    public let xDomain: ClosedRange<Double>
    public let yDomain: ClosedRange<Double>
    public let width: Double
    public let height: Double

    public init(xDomain: ClosedRange<Double>, yDomain: ClosedRange<Double>, width: Double, height: Double) {
        self.xDomain = xDomain
        self.yDomain = yDomain
        self.width = width
        self.height = height
    }

    /// Un dominio con un solo valore mette il punto al centro.
    public func x(_ value: Double) -> Double {
        let span = xDomain.upperBound - xDomain.lowerBound
        return span == 0 ? width / 2 : (value - xDomain.lowerBound) / span * width
    }

    /// Il valore più alto sta in cima (y = 0).
    public func y(_ value: Double) -> Double {
        let span = yDomain.upperBound - yDomain.lowerBound
        return span == 0 ? height / 2 : (1 - (value - yDomain.lowerBound) / span) * height
    }

    /// Minimo e massimo; `0...1` se non ci sono valori.
    public static func domain(of values: [Double]) -> ClosedRange<Double> {
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        return low...high
    }
}
