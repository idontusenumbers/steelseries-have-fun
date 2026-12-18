/// Data-driven description of a supported mouse: how to find it and how to talk to it.
///
/// To add another device, add a `MouseModel` to `MouseModel.catalog`. Command layouts follow
/// rivalcfg's device profiles (`rivalcfg/devices/*.py`).
public struct MouseModel: Sendable, Identifiable, Hashable {
    public var id: String { key }

    /// Stable key, used in persisted settings.
    public let key: String
    public let displayName: String
    public let vendorID: Int
    public let productIDs: [Int]

    /// HID usage page / usage of the interface that accepts configuration reports.
    public let settingsUsagePage: Int
    public let settingsUsage: Int
    /// Fixed output report size of the settings interface (reports are zero-padded to this).
    public let outputReportLength: Int

    public let cpi: CPICapability?
    public let pollingRate: PollingRateCapability?
    public let lighting: LightingCapability?
    /// Command that writes the current settings to the mouse's onboard memory.
    public let saveCommand: [UInt8]?

    public static func == (lhs: MouseModel, rhs: MouseModel) -> Bool { lhs.key == rhs.key }
    public func hash(into hasher: inout Hasher) { hasher.combine(key) }
}

public struct CPICapability: Sendable {
    public let command: [UInt8]
    public let table: CPITable
    public let maxStages: Int
    /// Index the device uses for the first stage (rivalcfg `first_preset`).
    public let firstStageIndex: Int
}

public struct PollingRateCapability: Sendable {
    public let command: [UInt8]
    /// Hz → byte.
    public let values: [Int: UInt8]
    public var supportedRates: [Int] { values.keys.sorted() }
}

public struct LED: Sendable, Hashable, Identifiable {
    public var id: UInt8 { address }
    public let address: UInt8
    public let name: String
}

public struct LightingEffect: Sendable, Hashable, Identifiable {
    public var id: String { key }
    public let key: String
    public let name: String
    public let value: UInt8
}

public struct LightingCapability: Sendable {
    /// `command + [led] + [r, g, b] + [brightness]`
    public let colorCommand: [UInt8]
    public let leds: [LED]
    /// Brightness byte range, inclusive (0x00–0x64 = 0–100 %).
    public let brightnessRange: ClosedRange<UInt8>
    public let effectCommand: [UInt8]
    public let effects: [LightingEffect]
}

extension MouseModel {
    /// SteelSeries Rival 3 (wired). Source: rivalcfg `rivalcfg/devices/rival3.py`.
    public static let rival3 = MouseModel(
        key: "rival_3",
        displayName: "SteelSeries Rival 3",
        vendorID: 0x1038,
        productIDs: [0x1824, 0x184C],
        settingsUsagePage: 0xFFC0,
        settingsUsage: 0x0001,
        outputReportLength: 32,
        cpi: CPICapability(
            command: [0x0B, 0x00],
            table: SensorTables.trueMoveCore,
            maxStages: 5,
            firstStageIndex: 1
        ),
        pollingRate: PollingRateCapability(
            command: [0x04, 0x00],
            values: [125: 0x04, 250: 0x03, 500: 0x02, 1000: 0x01]
        ),
        lighting: LightingCapability(
            colorCommand: [0x05, 0x00],
            leds: [
                LED(address: 0x01, name: "Strip top"),
                LED(address: 0x02, name: "Strip middle"),
                LED(address: 0x03, name: "Strip bottom"),
                LED(address: 0x04, name: "Logo"),
            ],
            brightnessRange: 0x00...0x64,
            effectCommand: [0x06, 0x00],
            effects: [
                LightingEffect(key: "steady", name: "Steady", value: 0x04),
                LightingEffect(key: "breath-slow", name: "Breathe (slow)", value: 0x03),
                LightingEffect(key: "breath", name: "Breathe", value: 0x02),
                LightingEffect(key: "breath-fast", name: "Breathe (fast)", value: 0x01),
                LightingEffect(key: "rainbow-shift", name: "Rainbow shift", value: 0x00),
                LightingEffect(key: "rainbow-breath", name: "Rainbow breathe", value: 0x05),
                LightingEffect(key: "disco", name: "Disco", value: 0x06),
            ]
        ),
        saveCommand: [0x09, 0x00]
    )

    /// Every model the app knows about.
    public static let catalog: [MouseModel] = [.rival3]

    public static func model(vendorID: Int, productID: Int) -> MouseModel? {
        catalog.first { $0.vendorID == vendorID && $0.productIDs.contains(productID) }
    }
}
