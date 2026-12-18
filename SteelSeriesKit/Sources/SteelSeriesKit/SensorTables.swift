/// CPI → register value tables for SteelSeries sensors.
///
/// Values come from rivalcfg (`rivalcfg/devices/dpi/truemove_core.py`, WTFPL)
/// and are identical to the table in SteelSeries GG's UI bundle (module 91806).
public enum SensorTables {
    /// TrueMove Core (Rival 3): 200–8500 CPI in steps of 100.
    public static let trueMoveCore: CPITable = CPITable(
        minimum: 200,
        maximum: 8500,
        step: 100,
        values: [
            0x04, 0x06, 0x08, 0x0B, 0x0D, 0x0F, 0x12, 0x14, 0x16, 0x19, 0x1B, 0x1D,
            0x20, 0x22, 0x24, 0x27, 0x29, 0x2B, 0x2E, 0x30, 0x32, 0x34, 0x37, 0x39,
            0x3B, 0x3E, 0x40, 0x42, 0x45, 0x47, 0x49, 0x4C, 0x4E, 0x50, 0x53, 0x55,
            0x57, 0x5A, 0x5C, 0x5E, 0x61, 0x63, 0x65, 0x68, 0x6A, 0x6C, 0x6F, 0x71,
            0x73, 0x76, 0x78, 0x7A, 0x7D, 0x7F, 0x81, 0x84, 0x86, 0x88, 0x8B, 0x8D,
            0x8F, 0x92, 0x94, 0x96, 0x99, 0x9B, 0x9D, 0xA0, 0xA2, 0xA4, 0xA7, 0xA9,
            0xAB, 0xAD, 0xB0, 0xB2, 0xB4, 0xB7, 0xB9, 0xBC, 0xBE, 0xC0, 0xC3, 0xC5,
        ]
    )
}

/// A lookup table mapping CPI (in fixed steps) to the byte the sensor expects.
public struct CPITable: Sendable, Equatable {
    public let minimum: Int
    public let maximum: Int
    public let step: Int
    public let values: [UInt8]

    public init(minimum: Int, maximum: Int, step: Int, values: [UInt8]) {
        precondition((maximum - minimum) / step + 1 == values.count, "CPI table length mismatch")
        self.minimum = minimum
        self.maximum = maximum
        self.step = step
        self.values = values
    }

    /// Every CPI the table supports, ascending.
    public var supportedCPIs: [Int] { Array(stride(from: minimum, through: maximum, by: step)) }

    /// The supported CPI nearest to `cpi` (ties go to the lower value, like rivalcfg).
    public func nearestCPI(to cpi: Int) -> Int {
        let clamped = min(max(cpi, minimum), maximum)
        let offset = clamped - minimum
        let lower = offset / step
        // Round half down: strictly more than half a step goes up.
        let index = (offset - lower * step) * 2 > step ? lower + 1 : lower
        return minimum + index * step
    }

    /// The register byte for `cpi`, snapping to the nearest supported value.
    public func value(for cpi: Int) -> UInt8 {
        values[(nearestCPI(to: cpi) - minimum) / step]
    }

    /// The CPI for a register byte, if it is in the table.
    public func cpi(forValue value: UInt8) -> Int? {
        values.firstIndex(of: value).map { minimum + $0 * step }
    }
}

extension CPITable {
    /// Result of interpreting text the user typed for a CPI value.
    public struct ParsedInput: Equatable, Sendable {
        /// The supported CPI to use, or nil if the text is not a number.
        public let cpi: Int?
        /// A short explanation when the typed value was changed or rejected.
        public let note: String?
    }

    /// Parses typed text ("1,234", " 900 ") into a supported CPI: clamps to the range and snaps
    /// to the nearest step. Called on commit (Return or focus loss), never per keystroke.
    public func parse(_ text: String) -> ParsedInput {
        let digits = text.filter(\.isNumber)
        guard !digits.isEmpty, digits.count <= 6, let typed = Int(digits),
              !text.contains(where: { $0.isLetter || $0 == "-" || $0 == "." })
        else { return ParsedInput(cpi: nil, note: "Enter a whole number from \(minimum) to \(maximum)") }

        let snapped = nearestCPI(to: typed)
        if typed < minimum { return ParsedInput(cpi: snapped, note: "Raised to the minimum, \(minimum)") }
        if typed > maximum { return ParsedInput(cpi: snapped, note: "Lowered to the maximum, \(maximum)") }
        if snapped != typed { return ParsedInput(cpi: snapped, note: "Rounded to \(snapped) (steps of \(step))") }
        return ParsedInput(cpi: snapped, note: nil)
    }
}
