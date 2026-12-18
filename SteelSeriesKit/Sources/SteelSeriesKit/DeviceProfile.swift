import Foundation

/// A mouse family and how to talk to it, converted from a rivalcfg device profile
/// (https://github.com/flozz/rivalcfg, `rivalcfg/devices/*.py`) by `scripts/import-rivalcfg.py`.
public struct DeviceProfile: Sendable, Hashable, Identifiable {
    /// rivalcfg's module name, e.g. `rival3`.
    public let key: String
    public let name: String
    public let models: [Model]
    /// In rivalcfg's order, which is also the order commands are sent in.
    public let settings: [SettingSpec]
    public let saveCommand: CommandSpec?

    public var id: String { key }

    /// Only these profiles have been tried on real hardware with this app.
    /// Models confirmed working on real hardware (Resources/tested-models.json: profile key → note).
    /// Reports from users ("This Mouse Works") are added there by pull request.
    public static let testedKeys: Set<String> = {
        guard let url = Bundle.module.url(forResource: "tested-models", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let notes = try? JSONDecoder().decode([String: String].self, from: data) else { return ["rival3"] }
        return Set(notes.keys)
    }()
    public var isTested: Bool { Self.testedKeys.contains(key) }

    public struct Model: Sendable, Hashable {
        public let name: String
        public let vendorID: Int
        public let productID: Int
        /// USB interface number of the settings interface.
        public let interfaceNumber: Int
    }

    public func setting(named name: String) -> SettingSpec? { settings.first { $0.name == name } }

    /// Settings the app can edit (button mapping is not supported).
    public var editableSettings: [SettingSpec] { settings.filter { $0.valueType != .buttons } }
}

public enum ReportType: Int, Sendable, Codable, Hashable {
    case output = 2
    case feature = 3
}

/// A fixed command, such as Save.
public struct CommandSpec: Sendable, Hashable {
    public let reportType: ReportType
    public let command: [UInt8]
    public let packetLength: Int?
}

/// One setting of a profile, e.g. `sensitivity` or `logo_color`.
public struct SettingSpec: Sendable, Hashable, Identifiable {
    public enum ValueType: String, Sendable, Hashable {
        case choice
        case range
        case rangeChoice = "range_choice"
        case multiDPIRange = "multidpi_range"
        case multiDPIRangeChoice = "multidpi_range_choice"
        case multiDPIRangeChoiceXY = "multidpi_range_choice_xy"
        case none
        case rgbColor = "rgbcolor"
        case reactiveRGBColor = "reactive_rgbcolor"
        case rgbGradient = "rgbgradient"
        case rgbGradientV2 = "rgbgradientv2"
        case buttons
    }

    public let name: String
    public let label: String
    public let description: String
    public let valueType: ValueType
    public let reportType: ReportType
    public let command: [UInt8]
    public let commandSuffix: [UInt8]
    public let packetLength: Int?
    /// rivalcfg's command-line option names, e.g. `["-s", "--sensitivity"]`.
    public let cliOptions: [String]
    public let defaultValue: JSONValue
    /// Every field of the rivalcfg setting, for the handler-specific ones.
    public let info: [String: JSONValue]

    public var id: String { name }

    /// `choices` as ordered (key, bytes) pairs, sorted like rivalcfg lists them:
    /// text keys first in their original order, then numbers ascending.
    public var choices: [(key: String, bytes: [UInt8])] {
        guard let pairs = info["choices"]?.array else { return [] }
        let items: [(key: JSONValue, bytes: [UInt8])] = pairs.compactMap { pair in
            guard let p = pair.array, p.count == 2 else { return nil }
            let bytes: [UInt8] = p[1].array.map { $0.compactMap { $0.int.map(UInt8.init(truncatingIfNeeded:)) } }
                ?? [UInt8(truncatingIfNeeded: p[1].int ?? 0)]
            return (p[0], bytes)
        }
        let texts = items.filter { $0.key.int == nil }
        let numbers = items.filter { $0.key.int != nil }.sorted { $0.key.int! < $1.key.int! }
        return (texts + numbers).map { ($0.key.keyString, $0.bytes) }
    }

    /// `[start, stop, step]`.
    public var inputRange: (start: Int, stop: Int, step: Int)? {
        guard let r = info["input_range"]?.ints, r.count == 3 else { return nil }
        return (r[0], r[1], r[2])
    }

    /// For the multi-DPI handlers.
    public var maxPresetCount: Int { info["max_preset_count"]?.int ?? 1 }

    /// LED colors whose command ends in a brightness byte (the Rival 3's `05 00 <led> R G B 64`).
    public var hasBrightnessByte: Bool { valueType == .rgbColor && commandSuffix == [100] }

    /// True for settings that hold sensitivity values (single or presets).
    public var isSensitivity: Bool {
        [.multiDPIRange, .multiDPIRangeChoice, .multiDPIRangeChoiceXY].contains(valueType)
            || name.hasPrefix("sensitivity")
    }
}

// MARK: - Catalog

extension DeviceProfile {
    /// Every rivalcfg profile, loaded from the bundled JSON.
    public static let catalog: [DeviceProfile] = {
        guard let url = Bundle.module.url(forResource: "rivalcfg-devices", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([JSONValue].self, from: data)
        else { return [] }
        return raw.compactMap(DeviceProfile.init(json:))
    }()

    public static let rival3 = catalog.first { $0.key == "rival3" }!

    /// The profile and model for a USB vendor/product ID.
    public static func lookup(vendorID: Int, productID: Int) -> (profile: DeviceProfile, model: Model)? {
        for profile in catalog {
            if let model = profile.models.first(where: { $0.vendorID == vendorID && $0.productID == productID }) {
                return (profile, model)
            }
        }
        return nil
    }

    public static var vendorIDs: Set<Int> { Set(catalog.flatMap { $0.models.map(\.vendorID) }) }

    init?(json: JSONValue) {
        guard let key = json["key"]?.string, let name = json["name"]?.string,
              let models = json["models"]?.array, let settings = json["settings"]?.array
        else { return nil }
        self.key = key
        self.name = name
        self.models = models.compactMap { m in
            guard let name = m["name"]?.string, let vid = m["vendor_id"]?.int, let pid = m["product_id"]?.int
            else { return nil }
            return Model(name: name, vendorID: vid, productID: pid, interfaceNumber: m["endpoint"]?.int ?? 0)
        }
        self.settings = settings.compactMap(SettingSpec.init(json:))
        self.saveCommand = json["save_command"].flatMap(CommandSpec.init(json:))
    }
}

extension CommandSpec {
    init?(json: JSONValue) {
        guard let command = json["command"]?.ints else { return nil }
        self.reportType = ReportType(rawValue: json["report_type"]?.int ?? 2) ?? .output
        self.command = command.map { UInt8(truncatingIfNeeded: $0) }
        self.packetLength = json["packet_length"]?.int
    }
}

extension SettingSpec {
    init?(json: JSONValue) {
        guard let info = json.object, let name = info["name"]?.string, let command = info["command"]?.ints
        else { return nil }
        self.name = name
        self.label = info["label"]?.string ?? name
        self.description = info["description"]?.string ?? ""
        self.valueType = info["value_type"]?.string.flatMap(ValueType.init(rawValue:)) ?? .none
        self.reportType = ReportType(rawValue: info["report_type"]?.int ?? 2) ?? .output
        self.command = command.map { UInt8(truncatingIfNeeded: $0) }
        self.commandSuffix = (info["command_suffix"]?.ints ?? []).map { UInt8(truncatingIfNeeded: $0) }
        self.packetLength = info["packet_length"]?.int
        self.cliOptions = info["cli"]?.array?.compactMap(\.string) ?? []
        self.defaultValue = info["default"] ?? .null
        self.info = info
    }
}
