import Testing
@testable import SteelSeriesKit

@Suite("Typed CPI parsing")
struct CPIInputTests {
    @Test("Rival 3 table: 200–8500 in steps of 100, ties go down")
    func rival3Table() {
        #expect(table.supportedCPIs.count == 84)
        #expect(table.nearestCPI(to: 850) == 800)
        #expect(table.nearestCPI(to: 851) == 900)
        #expect(table.nearestCPI(to: 50) == 200)
        #expect(table.nearestCPI(to: 99_999) == 8500)
    }

    @Test("range tables round half a step up, like rivalcfg's range handler")
    func rangeTable() {
        let t = CPITable(minimum: 100, maximum: 12000, step: 100, tiesGoUp: true)
        #expect(t.nearestCPI(to: 150) == 200)
        #expect(t.nearestCPI(to: 149) == 100)
    }

    let table = CPITable(spec: DeviceProfile.rival3.setting(named: "sensitivity")!)!

    @Test("Valid values pass through", arguments: ["800", "1600", " 4000 ", "4,000", "8500", "200"])
    func valid(text: String) {
        let parsed = table.parse(text)
        #expect(parsed.cpi != nil)
        #expect(parsed.note == nil)
    }

    @Test("Values between steps round to the nearest 100")
    func rounding() {
        #expect(table.parse("1234") == .init(cpi: 1200, note: "Rounded to 1200 (steps of 100)"))
        #expect(table.parse("1251").cpi == 1300)
        #expect(table.parse("1250").cpi == 1200)
    }

    @Test("Out-of-range values clamp with a note")
    func clamping() {
        #expect(table.parse("50") == .init(cpi: 200, note: "Raised to the minimum, 200"))
        #expect(table.parse("12000") == .init(cpi: 8500, note: "Lowered to the maximum, 8500"))
    }

    @Test("Non-numbers are rejected", arguments: ["", "abc", "12a", "-400", "1.5", "99999999"])
    func invalid(text: String) {
        #expect(table.parse(text).cpi == nil)
    }
}
