import Testing
@testable import SteelSeriesKit

@Suite("CPI meter math")
struct MeasuredCPITests {
    @Test("Counts over one inch are the CPI")
    func oneInch() {
        #expect(measuredCPI(counts: 800, millimetres: 25.4) == 800)
    }

    @Test("Metric distances convert to inches", arguments: [
        (1600.0, 50.8, 800.0),
        (1575.0, 25.0, 1600.2),
        (12_600.0, 100.0, 3200.4),
    ])
    func metric(counts: Double, mm: Double, expected: Double) {
        #expect(abs(measuredCPI(counts: counts, millimetres: mm) - expected) < 0.01)
    }

    @Test("Zero distance gives zero instead of dividing by zero")
    func zeroDistance() {
        #expect(measuredCPI(counts: 100, millimetres: 0) == 0)
    }
}
