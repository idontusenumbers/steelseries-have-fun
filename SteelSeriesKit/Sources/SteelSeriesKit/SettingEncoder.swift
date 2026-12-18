import Foundation

/// One report ready to send: report ID 0, then `payload`.
public struct EncodedCommand: Sendable, Equatable {
    public let label: String
    public let reportType: ReportType
    /// Command bytes plus value, zero-padded to the setting's `packet_length` if it has one.
    /// No report ID.
    public let payload: [UInt8]

    public init(label: String, reportType: ReportType = .output, payload: [UInt8]) {
        self.label = label
        self.reportType = reportType
        self.payload = payload
    }

    /// The bytes as rivalcfg's tests write them: report type, report ID 0, payload.
    public var rivalcfgBytes: [UInt8] { [UInt8(reportType.rawValue), 0] + payload }
}

/// Encodes setting values into reports. A port of rivalcfg's value handlers
/// (`rivalcfg/handlers/*.py`) and `Mouse._hid_write`.
public enum SettingEncoder {
    public static func command(for spec: SettingSpec, value: SettingValue) throws(SettingError) -> EncodedCommand {
        let data = spec.command + (try encodeValue(value, spec: spec)) + spec.commandSuffix
        return EncodedCommand(label: spec.label, reportType: spec.reportType, payload: pad(data, to: spec.packetLength))
    }

    public static func save(_ profile: DeviceProfile) -> EncodedCommand? {
        guard let save = profile.saveCommand else { return nil }
        return EncodedCommand(label: "Save to mouse memory", reportType: save.reportType,
                              payload: pad(save.command, to: save.packetLength))
    }

    static func pad(_ data: [UInt8], to length: Int?) -> [UInt8] {
        guard let length, length > data.count else { return data }
        return data + Array(repeating: 0, count: length - data.count)
    }

    // MARK: Handlers

    static func encodeValue(_ value: SettingValue, spec: SettingSpec) throws(SettingError) -> [UInt8] {
        let info = spec.info
        switch (spec.valueType, value) {
        case (.choice, .choice(let key)):
            guard let match = spec.choices.first(where: { $0.key == key }) else {
                throw .invalid("\(spec.label): must be one of \(spec.choices.map(\.key).joined(separator: ", "))")
            }
            return match.bytes
        case (.choice, .number(let n)):
            return try encodeValue(.choice(String(n)), spec: spec)

        case (.range, .number(let n)):
            return try littleEndian(processRange(info, n), length: info["range_length_byte"]?.int ?? 1)
        case (.rangeChoice, .number(let n)):
            return try littleEndian(processRangeChoice(info, n), length: info["range_length_byte"]?.int ?? 1)

        case (.multiDPIRange, .presets(let presets, let active)),
             (.multiDPIRangeChoice, .presets(let presets, let active)),
             (.multiDPIRangeChoiceXY, .presets(let presets, let active)):
            return try multiDPI(spec, presets: presets, active: active)

        case (.rgbColor, .color(let c)):
            return c.bytes
        case (.reactiveRGBColor, .reactive(let c)):
            return c.map { [1, 0] + $0.bytes } ?? [0, 0, 0, 0, 0]
        case (.reactiveRGBColor, .color(let c)):
            return [1, 0] + c.bytes

        case (.rgbGradient, .color(let c)):
            return try rgbGradient(info, gradient: Gradient(stops: [GradientStop(position: 0, color: c)]), isGradient: false)
        case (.rgbGradient, .gradient(let g)):
            return try rgbGradient(info, gradient: closed(g), isGradient: true)
        case (.rgbGradientV2, .color(let c)):
            return try rgbGradientV2(info, gradient: Gradient(stops: [GradientStop(position: 0, color: c)]))
        case (.rgbGradientV2, .gradient(let g)):
            return try rgbGradientV2(info, gradient: closed(g))

        case (.none, _):
            return []
        case (.buttons, _):
            throw .unsupported("button mapping")
        default:
            throw .invalid("\(spec.label): wrong kind of value")
        }
    }

    static func littleEndian(_ number: Int, length: Int) throws(SettingError) -> [UInt8] {
        guard number >= 0, length >= 8 || number <= (1 << (8 * length)) - 1 else { throw .invalid("integer overflow") }
        return (0..<length).map { UInt8(truncatingIfNeeded: number >> ($0 * 8)) }
    }

    /// `range.matches_value_in_range`: clamp, then snap to the nearest step (half a step goes up).
    public static func snapToRange(start: Int, stop: Int, step: Int, value: Int) -> Int {
        if value <= start { return start }
        if value >= stop { return stop }
        let delta = (value - start) % step
        if delta == 0 { return value }
        return Double(delta) < Double(step) / 2 ? value - delta : value - delta + step
    }

    static func processRange(_ info: [String: JSONValue], _ value: Int) throws(SettingError) -> Int {
        guard let i = info["input_range"]?.ints, let o = info["output_range"]?.ints, i.count == 3, o.count == 3 else {
            throw .invalid("bad range")
        }
        let inputs = Array(stride(from: i[0], through: i[1], by: i[2]))
        let outputs = Array(stride(from: o[0], through: o[1], by: o[2]))
        guard inputs.count == outputs.count else { throw .invalid("Input range and output range must have the same length") }
        let matched = snapToRange(start: i[0], stop: i[1], step: i[2], value: value)
        guard let index = inputs.firstIndex(of: matched) else { throw .invalid("value out of range") }
        return outputs[index]
    }

    /// `output_choices` as (input, output) pairs.
    static func outputChoices(_ info: [String: JSONValue]) -> [(Int, Int)] {
        (info["output_choices"]?.array ?? []).compactMap { pair in
            guard let p = pair.ints, p.count == 2 else { return nil }
            return (p[0], p[1])
        }
    }

    /// `range_choice.find_nearest_choice`: the nearest key; on a tie, the lower one.
    public static func nearestChoice(_ keys: [Int], to value: Int) -> Int? {
        var best: (key: Int, delta: Int)?
        for key in keys.sorted() where best == nil || abs(key - value) < best!.delta {
            best = (key, abs(key - value))
        }
        return best?.key
    }

    static func processRangeChoice(_ info: [String: JSONValue], _ value: Int) throws(SettingError) -> Int {
        let choices = outputChoices(info)
        guard let key = nearestChoice(choices.map(\.0), to: value),
              let output = choices.first(where: { $0.0 == key })?.1
        else { throw .invalid("no choices") }
        return output
    }

    static func multiDPI(_ spec: SettingSpec, presets: [DPIPreset], active: Int) throws(SettingError) -> [UInt8] {
        let info = spec.info
        let firstPreset = info["first_preset"]?.int ?? 0
        let maxCount = info["max_preset_count"]?.int ?? 1
        let length = info["dpi_length_byte"]?.int ?? 1
        let selected = active + firstPreset
        guard !presets.isEmpty else { throw .invalid("you must provide at least one preset") }
        guard presets.count <= maxCount else {
            throw .invalid("you provided \(presets.count) preset but the device accepts a maximum of \(maxCount) presets")
        }
        guard (firstPreset..<(presets.count + firstPreset)).contains(selected) else {
            throw .invalid("the selected preset is out of range")
        }

        var values: [UInt8] = []
        switch spec.valueType {
        case .multiDPIRange:
            for p in presets { values += try littleEndian(processRange(info, p.x), length: length) }
            let count = info["count_mode"]?.string == "flag" ? 255 >> (8 - presets.count) : presets.count
            return [UInt8(truncatingIfNeeded: count), UInt8(truncatingIfNeeded: selected)] + values
        case .multiDPIRangeChoice:
            for p in presets { values += try littleEndian(processRangeChoice(info, p.x), length: length) }
        default:
            var xs: [[UInt8]] = [], ys: [[UInt8]] = []
            for p in presets {
                xs.append(try littleEndian(processRangeChoice(info, p.x), length: length))
                ys.append(try littleEndian(processRangeChoice(info, p.y), length: length))
            }
            if info["xy_mapping"]?.string == "xyxy" {
                values = zip(xs, ys).flatMap { $0 + $1 }
            } else {
                let zero = Array(repeating: UInt8(0), count: length)
                while xs.count < maxCount { xs.append(zero); ys.append(zero) }
                values = xs.flatMap { $0 } + ys.flatMap { $0 }
            }
        }
        return [UInt8(presets.count), UInt8(truncatingIfNeeded: selected)] + values
    }

    /// `_handle_rgbgradient_dict` closes a gradient by repeating the first color at 100 %.
    static func closed(_ g: Gradient) -> Gradient {
        var g = g
        if g.stops.count < 14, let last = g.stops.last, last.position != 100, let first = g.stops.first {
            g.stops.append(GradientStop(position: 100, color: first.color))
        }
        return g
    }

    static func rgbGradient(_ info: [String: JSONValue], gradient: Gradient, isGradient: Bool) throws(SettingError) -> [UInt8] {
        guard let h = info["rgbgradient_header"], let headerLength = h["header_length"]?.int,
              let ledOffsets = h["led_id_offsets"]?.ints, let durationOffset = h["duration_offset"]?.int,
              let durationLength = h["duration_length"]?.int, let repeatOffset = h["repeat_offset"]?.int,
              let triggersOffset = h["triggers_offset"]?.int, let countOffset = h["color_count_offset"]?.int
        else { throw .invalid("bad rgbgradient header") }
        let stops = gradient.stops
        guard !stops.isEmpty else { throw .invalid("no color") }
        guard stops.count <= 14 else { throw .invalid("a maximum of 14 color stops are allowed") }
        let triggers = 0
        let repeatValue = (!isGradient || triggers != 0) ? 1 : 0
        let ledID = UInt8(truncatingIfNeeded: info["led_id"]?.int ?? 0)

        var header = Array(repeating: UInt8(0), count: headerLength)
        header[repeatOffset] = UInt8(repeatValue)
        header[triggersOffset] = UInt8(triggers)
        header[countOffset] = UInt8(stops.count)
        for offset in ledOffsets { header[offset] = ledID }
        for (i, b) in try littleEndian(gradient.duration, length: durationLength).enumerated() {
            header[durationOffset + i] = b
        }

        var body = stops[0].color.bytes
        var lastRealPosition = 0
        for stop in stops {
            let realPosition = Int(Double(stop.position) * 255 / 100)
            body += stop.color.bytes + [UInt8(truncatingIfNeeded: realPosition - lastRealPosition)]
            lastRealPosition = realPosition
        }
        return header + body
    }

    static func rgbGradientV2(_ info: [String: JSONValue], gradient: Gradient) throws(SettingError) -> [UInt8] {
        guard let h = info["rgbgradientv2_header"], let fieldLength = h["color_field_length"]?.int,
              let durationLength = h["duration_length"]?.int, let maxGradient = h["maxgradient"]?.int
        else { throw .invalid("bad rgbgradientv2 header") }
        var stops = gradient.stops
        let duration = gradient.duration
        guard !stops.isEmpty else { throw .invalid("no color") }
        let count = stops.count
        guard count <= maxGradient else { throw .invalid("a maximum of \(maxGradient) color stops are allowed") }
        let minimumDuration = Int(Double(count) * 33.3)
        guard duration >= minimumDuration else {
            throw .invalid("a duration of \(minimumDuration) or above is need for \(count) gradient")
        }
        guard duration <= 30000 else { throw .invalid("a maximum duration of 30000ms is allowed") }

        var header: [UInt8] = [UInt8(truncatingIfNeeded: info["led_id"]?.int ?? 0), 29, 1, 2, 49, 81, 255, 200, 0]
        var lastPosition = stops[0].position
        let start = stops.removeFirst().color
        var old = start.bytes.map(Int.init)
        var stage: [UInt8] = []
        for (index, stop) in stops.enumerated() {
            guard stop.position > lastPosition else {
                throw .invalid("Incorrect order for gradient or duplicate order found please check position order")
            }
            stage += [UInt8(truncatingIfNeeded: index), 0]
            let time = Int(Double(duration) / 100 * Double(stop.position - lastPosition))
            lastPosition = stop.position
            guard time != 0 else { throw .invalid("Incompatble timings set, please set different timings") }
            for (i, channel) in stop.color.bytes.map(Int.init).enumerated() {
                let ramp = Int(Double(channel - old[i]) / Double(time) * 16)
                old[i] = channel
                stage.append(UInt8(truncatingIfNeeded: ramp))
            }
            stage.append(0)
            stage += try littleEndian(time, length: 2)
        }
        header += stage
        if fieldLength > header.count { header += Array(repeating: 0, count: fieldLength - header.count) }

        var split: [UInt8] = []
        for c in start.bytes {
            split += [(c & 0x0F) << 4, c >> 4]
        }
        var suffix: [UInt8] = split
        suffix += [255, 0]
        suffix += try littleEndian(1500, length: 2)  // focal X
        suffix += try littleEndian(650, length: 2)   // focal Y
        suffix += [0, 0, 0, 0, 1, 0]
        suffix += try littleEndian(count - 1, length: 2)
        suffix += try littleEndian(duration, length: durationLength)
        return header + suffix
    }
}

extension [UInt8] {
    public var hexString: String { map { String(format: "%02X", $0) }.joined(separator: " ") }
}
