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
        }
        return settings
    }

    /// The commands that apply these settings, in the profile's order. Action settings are
    /// left out; they are sent on their own.
    public func commands(for profile: DeviceProfile) throws(SettingError) -> [EncodedCommand] {
        var result: [EncodedCommand] = []
        for spec in profile.editableSettings where spec.valueType != .none {
            guard let value = values[spec.name] else { continue }
            result.append(try SettingEncoder.command(for: spec, value: value))
        }
        return result
    }
}
