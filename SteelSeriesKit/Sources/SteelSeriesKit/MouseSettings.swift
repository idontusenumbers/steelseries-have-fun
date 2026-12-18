import Foundation

public struct RGBColor: Codable, Sendable, Hashable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static let off = RGBColor(red: 0, green: 0, blue: 0)

    public var hex: String { String(format: "#%02X%02X%02X", red, green, blue) }
}

/// The user-editable settings for one mouse. The mouse has no read-back command, so the
/// app persists the last values it applied (see `SettingsStore`).
public struct MouseSettings: Codable, Sendable, Equatable {
    public var cpiStages: [Int]
    /// Zero-based index into `cpiStages`.
    public var activeStage: Int
    public var pollingRateHz: Int
    /// LED address → color. Missing LEDs are off.
    public var ledColors: [UInt8: RGBColor]
    /// 0–100 %.
    public var brightness: UInt8
    /// `LightingEffect.key`.
    public var effect: String

    public init(cpiStages: [Int], activeStage: Int, pollingRateHz: Int,
                ledColors: [UInt8: RGBColor], brightness: UInt8, effect: String) {
        self.cpiStages = cpiStages
        self.activeStage = activeStage
        self.pollingRateHz = pollingRateHz
        self.ledColors = ledColors
        self.brightness = brightness
        self.effect = effect
    }

    /// Starting values, taken from the last configuration SteelSeries GG stored for Charlie's
    /// Rival 3: 800 / 4000 CPI with 4000 active, 1000 Hz, lighting off.
    public static func defaults(for model: MouseModel) -> MouseSettings {
        let leds = model.lighting?.leds ?? []
        return MouseSettings(
            cpiStages: [800, 4000],
            activeStage: 1,
            pollingRateHz: 1000,
            ledColors: Dictionary(uniqueKeysWithValues: leds.map { ($0.address, RGBColor.off) }),
            brightness: 100,
            effect: "steady"
        )
    }
}
