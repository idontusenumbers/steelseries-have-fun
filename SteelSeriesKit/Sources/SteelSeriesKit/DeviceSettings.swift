import Foundation

/// The values of a mouse's settings, by setting name. Mice can't report their settings back,
/// so the app keeps the values it last applied (see `SettingsStore`).
public struct DeviceSettings: Codable, Sendable, Hashable {
    public var values: [String: SettingValue]

    public init(values: [String: SettingValue] = [:]) {
        self.values = values
    }

    public subscript(name: String) -> SettingValue? {
        get { values[name] }
        set { values[name] = newValue }
    }

    /// rivalcfg's default for every editable setting with a value.
    public static func rivalcfgDefaults(for profile: DeviceProfile) -> DeviceSettings {
        var settings = DeviceSettings()
        if profile.editableSettings.contains(where: \.hasBrightnessByte) { settings.brightness = 100 }
        for spec in profile.editableSettings where spec.valueType != .none {
            if let value = try? SettingValue.parse(spec.defaultValue, for: spec) {
                settings[spec.name] = value
            }
        }
        return settings
    }

    /// Starting values for a mouse the app hasn't configured yet. For the Rival 3 these are the
    /// values SteelSeries GG last stored (800/4000 CPI with 4000 active, 1000 Hz, lights off);
    /// for other mice, rivalcfg's defaults.
    public static func initial(for profile: DeviceProfile) -> DeviceSettings {
        var settings = rivalcfgDefaults(for: profile)
        if profile.key == "rival3" {
            settings["sensitivity"] = .presets([DPIPreset(800), DPIPreset(4000)], active: 1)
            settings["polling_rate"] = .choice("1000")
            settings["light_effect"] = .choice("steady")
            for name in ["z1_color", "z2_color", "z3_color", "logo_color"] { settings[name] = .color(.off) }
            settings.brightness = 100
        }
        return settings
    }

    /// The commands that apply these settings, in the profile's order. Action settings are
    /// left out; they are sent on their own.
    public func commands(for profile: DeviceProfile) throws(SettingError) -> [EncodedCommand] {
        var result: [EncodedCommand] = []
        for spec in profile.editableSettings where spec.valueType != .none {
            guard let value = values[spec.name] else { continue }
            var command = try SettingEncoder.command(for: spec, value: value)
            if spec.hasBrightnessByte, let brightness {
                command = EncodedCommand(label: command.label, reportType: command.reportType,
                                         payload: command.payload.dropLast() + [Self.brightnessByte(brightness)])
            }
            result.append(command)
        }
        return result
    }

    // MARK: LED brightness (Rival 3)

    /// Key under which the LED brightness is stored. It isn't a rivalcfg setting: rivalcfg always
    /// sends 100 as the last byte of the Rival 3's LED color command. Lower values were tested on
    /// hardware (2026-12-18): 25 is a little dimmer, 5 clearly dim, 0 off.
    public static let brightnessKey = "_led_brightness"

    /// Perceived brightness, 0–100 %. Nil means rivalcfg's fixed 100.
    public var brightness: Int? {
        get { if case .number(let n) = values[Self.brightnessKey] { n } else { nil } }
        set { values[Self.brightnessKey] = newValue.map { .number(min(max($0, 0), 100)) } }
    }

    /// The byte the mouse expects (0–100) for a perceived brightness: the LED's output looks
    /// much brighter than its byte value at the low end, so the slider uses a 2.2 gamma curve.
    public static func brightnessByte(_ perceived: Int) -> UInt8 {
        let p = Double(min(max(perceived, 0), 100)) / 100
        guard p > 0 else { return 0 }
        return UInt8(max(1, (pow(p, 2.2) * 100).rounded()))
    }
}
