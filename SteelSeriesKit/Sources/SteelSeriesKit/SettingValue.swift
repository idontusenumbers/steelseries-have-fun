import Foundation

public struct RGB: Codable, Sendable, Hashable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static let off = RGB(red: 0, green: 0, blue: 0)
    public var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }
    public var bytes: [UInt8] { [red, green, blue] }

    /// rivalcfg's named colors (`color_helpers.NAMED_COLORS`).
    static let named: [String: RGB] = [
        "white": .init(red: 255, green: 255, blue: 255), "silver": .init(red: 192, green: 192, blue: 192),
        "gray": .init(red: 128, green: 128, blue: 128), "black": .init(red: 0, green: 0, blue: 0),
        "red": .init(red: 255, green: 0, blue: 0), "maroon": .init(red: 128, green: 0, blue: 0),
        "yellow": .init(red: 255, green: 255, blue: 0), "olive": .init(red: 128, green: 128, blue: 0),
        "lime": .init(red: 0, green: 255, blue: 0), "green": .init(red: 0, green: 128, blue: 0),
        "aqua": .init(red: 0, green: 255, blue: 255), "teal": .init(red: 0, green: 128, blue: 128),
        "blue": .init(red: 0, green: 0, blue: 255), "navy": .init(red: 0, green: 0, blue: 128),
        "fuchsia": .init(red: 255, green: 0, blue: 255), "purple": .init(red: 128, green: 0, blue: 128),
    ]

    /// Parses `red`, `#ff0000`, `ff0000`, `#f00` or `f00`.
    public init?(parsing text: String) {
        if let named = Self.named[text.lowercased()] { self = named; return }
        var hex = text.hasPrefix("#") ? String(text.dropFirst()) : text
        guard hex.count == 3 || hex.count == 6, hex.allSatisfy(\.isHexDigit) else { return nil }
        if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
        guard let v = UInt32(hex, radix: 16) else { return nil }
        self.init(red: UInt8(v >> 16 & 0xFF), green: UInt8(v >> 8 & 0xFF), blue: UInt8(v & 0xFF))
    }
}

public struct GradientStop: Codable, Sendable, Hashable {
    /// 0–100 %.
    public var position: Int
    public var color: RGB
    public init(position: Int, color: RGB) {
        self.position = position
        self.color = color
    }
}

public struct Gradient: Codable, Sendable, Hashable {
    /// Milliseconds for one cycle.
    public var duration: Int
    public var stops: [GradientStop]
    public init(duration: Int = 1000, stops: [GradientStop]) {
        self.duration = duration
        self.stops = stops
    }
}

/// A sensitivity preset. `x == y` unless the mouse supports separate X/Y values.
public struct DPIPreset: Codable, Sendable, Hashable {
    public var x: Int
    public var y: Int
    public init(_ x: Int, _ y: Int? = nil) {
        self.x = x
        self.y = y ?? x
    }
}

/// The value of one setting.
public enum SettingValue: Codable, Sendable, Hashable {
    /// A `choice` key, as text (`"1000"`, `"steady"`).
    case choice(String)
    /// `range` / `range_choice`.
    case number(Int)
    /// Multi-preset sensitivity. `active` is zero-based.
    case presets([DPIPreset], active: Int)
    /// `rgbcolor`, or a solid color for the gradient settings.
    case color(RGB)
    /// `reactive_rgbcolor`; nil is off.
    case reactive(RGB?)
    case gradient(Gradient)
    /// Settings with no value (`none`): sending them runs an action.
    case action
}

public enum SettingError: Error, Equatable, CustomStringConvertible {
    case unsupported(String)
    case invalid(String)

    public var description: String {
        switch self {
        case .unsupported(let s): "Not supported: \(s)"
        case .invalid(let s): s
        }
    }
}

// MARK: - Parsing rivalcfg-style input (CLI strings, profile defaults, test arguments)

extension SettingValue {
    public static func parse(_ input: JSONValue, for spec: SettingSpec) throws(SettingError) -> SettingValue {
        switch spec.valueType {
        case .choice:
            return .choice(input.keyString)
        case .range, .rangeChoice:
            guard let n = input.int ?? input.string.flatMap({ Int($0.trimmingCharacters(in: .whitespaces)) }) else {
                throw .invalid("\(spec.label): not a number")
            }
            return .number(n)
        case .multiDPIRange, .multiDPIRangeChoice, .multiDPIRangeChoiceXY:
            return .presets(try parsePresets(input, xy: spec.valueType == .multiDPIRangeChoiceXY), active: 0)
        case .rgbColor:
            return .color(try parseColor(input))
        case .reactiveRGBColor:
            if input == .null { return .reactive(nil) }
            if let s = input.string, ["off", "disable"].contains(s.lowercased()) { return .reactive(nil) }
            return .reactive(try parseColor(input))
        case .rgbGradient, .rgbGradientV2:
            if let object = input.object { return .gradient(try parseGradient(object)) }
            if let s = input.string, s.contains("(") { return .gradient(try parseGradientString(s)) }
            return .color(try parseColor(input))
        case .none:
            return .action
        case .buttons:
            throw .unsupported("button mapping")
        }
    }

    static func parsePresets(_ input: JSONValue, xy: Bool) throws(SettingError) -> [DPIPreset] {
        if let n = input.int { return [DPIPreset(n)] }
        if let items = input.array { return items.compactMap(\.int).map { DPIPreset($0) } }
        guard let s = input.string else { throw .invalid("not a sensitivity list") }
        var result: [DPIPreset] = []
        for item in s.replacingOccurrences(of: " ", with: "").split(separator: ",") {
            let parts = item.split(separator: ":").map { Int($0) }
            guard !parts.isEmpty, parts.count <= 2, parts.allSatisfy({ $0 != nil }) else {
                throw .invalid("invalid sensitivity '\(item)'")
            }
            result.append(DPIPreset(parts[0]!, parts.count == 2 ? parts[1]! : nil))
        }
        return result
    }

    static func parseColor(_ input: JSONValue) throws(SettingError) -> RGB {
        if let c = input.ints, c.count == 3, c.allSatisfy({ (0...255).contains($0) }) {
            return RGB(red: UInt8(c[0]), green: UInt8(c[1]), blue: UInt8(c[2]))
        }
        guard let s = input.string, let rgb = RGB(parsing: s) else { throw .invalid("not a valid color") }
        return rgb
    }

    static func parseGradient(_ object: [String: JSONValue]) throws(SettingError) -> Gradient {
        var stops: [GradientStop] = []
        for stop in object["colors"]?.array ?? [] {
            stops.append(GradientStop(position: stop["pos"]?.int ?? 0, color: try parseColor(stop["color"] ?? .null)))
        }
        return Gradient(duration: object["duration"]?.int ?? 1000, stops: stops)
    }

    /// `rgbgradient(duration=1000; colors=0%: #ff0000, 33%: #00ff00, 66%: #0000ff)`
    static func parseGradientString(_ s: String) throws(SettingError) -> Gradient {
        guard let open = s.firstIndex(of: "("), let close = s.lastIndex(of: ")"),
              s[..<open].trimmingCharacters(in: .whitespaces) == "rgbgradient"
        else { throw .invalid("invalid rgbgradient expression") }
        var duration = 1000
        var stops: [GradientStop] = []
        for param in s[s.index(after: open)..<close].split(separator: ";") {
            let kv = param.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard kv.count == 2 else { continue }
            switch kv[0] {
            case "duration":
                guard let d = Int(kv[1]) else { throw .invalid("invalid duration") }
                duration = d
            case "colors":
                let text = kv[1].replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "%", with: "")
                for item in text.split(separator: ",") {
                    let pc = item.split(separator: ":")
                    guard pc.count == 2, let pos = Int(pc[0]), (0...100).contains(pos),
                          let color = RGB(parsing: String(pc[1]))
                    else { throw .invalid("invalid color stop '\(item)'") }
                    stops.append(GradientStop(position: pos, color: color))
                }
            default:
                throw .invalid("unknown parameter '\(kv[0])'")
            }
        }
        guard !stops.isEmpty else { throw .invalid("a gradient needs at least one color") }
        return Gradient(duration: duration, stops: stops)
    }
}
