import Testing
@testable import ClasseVivaKit

@Suite("Scala dei grafici")
struct ChartScaleTests {
    @Test func mapsDomainEdgesToTheEdgesOfThePlot() {
        let scale = ChartScale(xDomain: 100...200, yDomain: 0...10, width: 300, height: 100)
        #expect(scale.x(100) == 0)
        #expect(scale.x(200) == 300)
        #expect(scale.y(10) == 0)
        #expect(scale.y(0) == 100)
    }

    @Test func sixOnAZeroToTenScaleSitsAtFortyPercentFromTheTop() {
        let scale = ChartScale(xDomain: 0...1, yDomain: 0...10, width: 100, height: 100)
        #expect(abs(scale.y(6) - 40) < 1e-9)
    }

    @Test func aSinglePointDomainIsCentered() {
        let scale = ChartScale(xDomain: 50...50, yDomain: 0...10, width: 200, height: 100)
        #expect(scale.x(50) == 100)
    }

    @Test func domainOfPicksMinAndMaxAndPadsAnEmptyList() {
        #expect(ChartScale.domain(of: [3, 9, 5]) == 3...9)
        #expect(ChartScale.domain(of: []) == 0...1)
    }
}
