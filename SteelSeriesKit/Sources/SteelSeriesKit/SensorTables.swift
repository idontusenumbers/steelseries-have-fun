/// The CPI values a sensitivity setting accepts, for the editor: a slider range and how typed
/// values snap, matching the rivalcfg handler that encodes them.
public struct CPITable: Sendable, Equatable {
    public let minimum: Int
    public let maximum: Int
    public let step: Int
    /// Supported values, ascending.
    public let supportedCPIs: [Int]
    /// `range` rounds half a step up; `range_choice` takes the lower value on a tie.
    let tiesGoUp: Bool

    public init(minimum: Int, maximum: Int, step: Int, supported: [Int]? = nil, tiesGoUp: Bool = false) {
        self.minimum = minimum
        self.maximum = maximum
        self.step = step
        self.supportedCPIs = supported ?? Array(stride(from: minimum, through: maximum, by: step))
        self.tiesGoUp = tiesGoUp
    }

    /// The table for a sensitivity setting, or nil if the setting isn't one.
    public init?(spec: SettingSpec) {
        guard let range = spec.inputRange else { return nil }
        switch spec.valueType {
        case .range, .multiDPIRange:
            self.init(minimum: range.start, maximum: range.stop, step: range.step, tiesGoUp: true)
        case .rangeChoice, .multiDPIRangeChoice, .multiDPIRangeChoiceXY:
            let keys = SettingEncoder.outputChoices(spec.info).map(\.0).sorted()
            self.init(minimum: range.start, maximum: range.stop, step: range.step, supported: keys)
        default:
            return nil
        }
    }

    /// The supported CPI the mouse will actually use for `cpi`.
    public func nearestCPI(to cpi: Int) -> Int {
        if tiesGoUp {
            return SettingEncoder.snapToRange(start: minimum, stop: maximum, step: step, value: cpi)
        }
        return SettingEncoder.nearestChoice(supportedCPIs, to: cpi) ?? cpi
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
