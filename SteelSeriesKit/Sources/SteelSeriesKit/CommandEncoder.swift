/// Pure functions that turn settings into the command payloads a mouse expects.
///
/// A payload is the report data *without* the report ID and *without* padding; the
/// transport pads it to the model's `outputReportLength`. The byte layouts match
/// rivalcfg's handlers (`multidpi_range_choice`, `choice`, `rgbcolor`, `none`).
public struct CommandEncoder: Sendable {
    public let model: MouseModel

    public init(model: MouseModel) {
        self.model = model
    }

    public enum EncodingError: Error, Equatable, CustomStringConvertible {
        case unsupported(String)
        case noStages
        case tooManyStages(given: Int, max: Int)
        case activeStageOutOfRange(Int)
        case unsupportedPollingRate(Int)
        case unknownLED(UInt8)
        case unknownEffect(String)

        public var description: String {
            switch self {
            case .unsupported(let s): "\(s) is not supported by this mouse"
            case .noStages: "At least one CPI stage is required"
            case .tooManyStages(let given, let max): "\(given) CPI stages given, the mouse supports \(max)"
            case .activeStageOutOfRange(let i): "Active stage \(i) is out of range"
            case .unsupportedPollingRate(let hz): "Polling rate \(hz) Hz is not supported"
            case .unknownLED(let a): "Unknown LED 0x\(String(a, radix: 16))"
            case .unknownEffect(let k): "Unknown effect \(k)"
            }
        }
    }

    /// CPI stages: `command, count, activeIndex, value1 … valueN`.
    /// - Parameter activeStage: zero-based index into `stages`.
    public func cpiStages(_ stages: [Int], activeStage: Int) throws(EncodingError) -> [UInt8] {
        guard let cpi = model.cpi else { throw .unsupported("CPI") }
        guard !stages.isEmpty else { throw .noStages }
        guard stages.count <= cpi.maxStages else { throw .tooManyStages(given: stages.count, max: cpi.maxStages) }
        guard stages.indices.contains(activeStage) else { throw .activeStageOutOfRange(activeStage) }
        return cpi.command
            + [UInt8(stages.count), UInt8(activeStage + cpi.firstStageIndex)]
            + stages.map { cpi.table.value(for: $0) }
    }

    public func pollingRate(_ hz: Int) throws(EncodingError) -> [UInt8] {
        guard let polling = model.pollingRate else { throw .unsupported("Polling rate") }
        guard let value = polling.values[hz] else { throw .unsupportedPollingRate(hz) }
        return polling.command + [value]
    }

    /// Color of one LED: `command, led, r, g, b, brightness`.
    public func ledColor(_ led: UInt8, color: RGBColor, brightness: UInt8) throws(EncodingError) -> [UInt8] {
        guard let lighting = model.lighting else { throw .unsupported("Lighting") }
        guard lighting.leds.contains(where: { $0.address == led }) else { throw .unknownLED(led) }
        let b = min(max(brightness, lighting.brightnessRange.lowerBound), lighting.brightnessRange.upperBound)
        return lighting.colorCommand + [led, color.red, color.green, color.blue, b]
    }

    public func lightingEffect(_ key: String) throws(EncodingError) -> [UInt8] {
        guard let lighting = model.lighting else { throw .unsupported("Lighting") }
        guard let effect = lighting.effects.first(where: { $0.key == key }) else { throw .unknownEffect(key) }
        return lighting.effectCommand + [effect.value]
    }

    public func save() throws(EncodingError) -> [UInt8] {
        guard let save = model.saveCommand else { throw .unsupported("Save") }
        return save
    }

    /// Every command needed to apply `settings`, in order.
    public func commands(for settings: MouseSettings) throws(EncodingError) -> [EncodedCommand] {
        var result: [EncodedCommand] = []
        if model.cpi != nil {
            let summary = settings.cpiStages.enumerated()
                .map { $0.offset == settings.activeStage ? "[\($0.element)]" : "\($0.element)" }
                .joined(separator: ", ")
            result.append(EncodedCommand(label: "CPI stages \(summary)",
                                         payload: try cpiStages(settings.cpiStages, activeStage: settings.activeStage)))
        }
        if model.pollingRate != nil {
            result.append(EncodedCommand(label: "Polling \(settings.pollingRateHz) Hz",
                                         payload: try pollingRate(settings.pollingRateHz)))
        }
        if let lighting = model.lighting {
            result.append(EncodedCommand(label: "Effect \(settings.effect)",
                                         payload: try lightingEffect(settings.effect)))
            for led in lighting.leds {
                let color = settings.ledColors[led.address] ?? .off
                result.append(EncodedCommand(label: "\(led.name) \(color.hex) @ \(settings.brightness)%",
                                             payload: try ledColor(led.address, color: color, brightness: settings.brightness)))
            }
        }
        return result
    }
}

/// A labelled command payload, ready for a transport.
public struct EncodedCommand: Sendable, Equatable {
    public let label: String
    public let payload: [UInt8]

    public init(label: String, payload: [UInt8]) {
        self.label = label
        self.payload = payload
    }
}

extension Array where Element == UInt8 {
    /// Uppercase hex, space-separated (`0B 00 02 02 12 5C`).
    public var hexString: String {
        map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}
