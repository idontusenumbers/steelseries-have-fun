import Foundation
import Testing
@testable import SteelSeriesKit

/// rivalcfg's own device tests, converted by `scripts/import-rivalcfg.py`: for each device,
/// a setting value and the exact bytes rivalcfg sends for it (report type, report ID, payload).
struct RivalcfgCase: Decodable, Sendable, CustomTestStringConvertible {
    let device: String
    /// Old-style tests: `set_<setting>` or `save`.
    let method: String?
    /// New-style spec files: a CLI option such as `--polling-rate`.
    let option: String?
    let args: [JSONValue]
    /// Old style: one report, hex.
    let expected: String?
    /// New style: the setting's report, then the save report (the CLI saves after each change).
    let packets: [String]?
    /// Set when rivalcfg's test only checks that the report starts with `expected` and has
    /// this total length (report type + report ID + padded payload).
    let total_length: Int?

    var testDescription: String {
        "\(device) \(method ?? option ?? "") \(args.map(\.keyString).joined(separator: " "))"
    }

    static let all: [RivalcfgCase] = {
        guard let url = Bundle.module.url(forResource: "rivalcfg-tests", withExtension: "json"),
              let data = try? Data(contentsOf: url)
        else { return [] }
        return (try? JSONDecoder().decode([RivalcfgCase].self, from: data)) ?? []
    }()
}

/// Cases we skip on purpose: button mapping (not supported) and queries (battery, firmware),
/// which read from the mouse.
private func isSkipped(_ c: RivalcfgCase, _ spec: SettingSpec?) -> Bool {
    if spec?.valueType == .buttons { return true }
    if let option = c.option, ["--battery-level", "--firmware-version", "--buttons", "-b"].contains(option) { return true }
    return false
}

private func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02x", $0) }.joined() }

@Suite("rivalcfg byte-for-byte tests")
struct RivalcfgTests {
    @Test("The fixture and every profile loaded")
    func loaded() {
        #expect(DeviceProfile.catalog.count == 33)
        #expect(DeviceProfile.catalog.flatMap(\.models).count == 76)
        #expect(RivalcfgCase.all.count > 800)
    }

    @Test("Bytes match rivalcfg", arguments: RivalcfgCase.all)
    func matches(_ c: RivalcfgCase) throws {
        let profile = try #require(DeviceProfile.catalog.first { $0.key == c.device }, "no profile \(c.device)")

        if c.method == "save" {
            let save = try #require(SettingEncoder.save(profile))
            #expect(hex(save.rivalcfgBytes) == c.expected)
            return
        }

        let spec: SettingSpec?
        if let method = c.method {
            spec = profile.setting(named: String(method.dropFirst(4)))
        } else {
            spec = profile.settings.first { $0.cliOptions.contains(c.option ?? "") }
        }
        if isSkipped(c, spec) { return }
        let setting = try #require(spec, "no setting for \(c.testDescription)")

        let value = try SettingValue.parse(c.args.first ?? .null, for: setting)
        let command = try SettingEncoder.command(for: setting, value: value)

        if let expected = c.expected, let total = c.total_length {
            #expect(hex(command.rivalcfgBytes).hasPrefix(expected))
            #expect(command.rivalcfgBytes.count == total)
        } else if let expected = c.expected {
            #expect(hex(command.rivalcfgBytes) == expected)
        } else if let packets = c.packets {
            #expect(hex(command.rivalcfgBytes) == packets.first)
            if packets.count > 1, let save = SettingEncoder.save(profile) {
                #expect(hex(save.rivalcfgBytes) == packets[1])
            }
        }
    }

    @Test("Rival 3 defaults are rivalcfg's")
    func rival3Defaults() {
        let d = DeviceSettings.rivalcfgDefaults(for: .rival3)
        #expect(d["sensitivity"] == .presets([DPIPreset(800), DPIPreset(1600)], active: 0))
        #expect(d["polling_rate"] == .choice("1000"))
        #expect(d["logo_color"] == .color(RGB(red: 0x80, green: 0, blue: 0x80)))
        #expect(d.brightness == 100)
    }

    @Test("Every profile's defaults encode")
    func defaultsEncode() throws {
        for profile in DeviceProfile.catalog {
            let settings = DeviceSettings.rivalcfgDefaults(for: profile)
            #expect(throws: Never.self, "\(profile.key)") { try settings.commands(for: profile) }
            #expect(DeviceSettings.initial(for: profile).values.count == settings.values.count, "\(profile.key)")
        }
    }
}

/// Bytes sent to the spare Rival 3 during the hardware tests (docs/research/hardware-tests.md).
@Suite("Rival 3, as tested on hardware")
struct Rival3HardwareTests {
    let profile = DeviceProfile.rival3

    func bytes(_ name: String, _ value: SettingValue) throws -> [UInt8] {
        try SettingEncoder.command(for: #require(profile.setting(named: name)), value: value).payload
    }

    @Test("Sensitivity, polling, logo color, save")
    func hardwareBytes() throws {
        #expect(try bytes("sensitivity", .presets([.init(800), .init(1600)], active: 0)) == [0x0B, 0x00, 0x02, 0x01, 0x12, 0x24])
        #expect(try bytes("sensitivity", .presets([.init(400), .init(1200), .init(3200)], active: 0)) == [0x0B, 0x00, 0x03, 0x01, 0x08, 0x1B, 0x49])
        #expect(try bytes("sensitivity", .presets([.init(800), .init(4000)], active: 1)) == [0x0B, 0x00, 0x02, 0x02, 0x12, 0x5C])
        #expect(try bytes("logo_color", .color(RGB(red: 255, green: 0, blue: 0))) == [0x05, 0x00, 0x04, 0xFF, 0x00, 0x00, 0x64])
        #expect(try bytes("polling_rate", .choice("500")) == [0x04, 0x00, 0x02])
        #expect(SettingEncoder.save(profile)?.payload == [0x09, 0x00])
    }

    @Test("Reports are padded to the 32-byte output report")
    func padding() throws {
        let device = MouseDevice(profile: profile, model: profile.models[1], productID: 0x184C, locationID: 1,
                                 productName: "Rival 3", versionNumber: 0x51, serialNumber: nil,
                                 registryEntryID: .max, maxOutputReportSize: 32, maxFeatureReportSize: 514)
        let command = try SettingEncoder.command(for: #require(profile.setting(named: "polling_rate")), value: .choice("1000"))
        #expect(device.report(for: command) == [0x04, 0x00, 0x01] + Array(repeating: 0, count: 29))
    }

    @Test("LED brightness replaces the last byte, on a gamma curve")
    func brightness() throws {
        #expect(DeviceSettings.brightnessByte(100) == 100)
        #expect(DeviceSettings.brightnessByte(0) == 0)
        #expect(DeviceSettings.brightnessByte(1) == 1)
        #expect(DeviceSettings.brightnessByte(50) == 22)
        var settings = DeviceSettings.initial(for: profile)
        settings["logo_color"] = .color(RGB(red: 255, green: 0, blue: 0))
        settings.brightness = 0
        let logo = try #require(try settings.commands(for: profile).first { $0.label == "Logo LED color" })
        #expect(logo.payload == [0x05, 0x00, 0x04, 0xFF, 0x00, 0x00, 0x00])
        settings.brightness = nil
        let full = try #require(try settings.commands(for: profile).first { $0.label == "Logo LED color" })
        #expect(full.payload.last == 0x64)
    }

    @Test("Starting values are GG's last configuration")
    func initialValues() throws {
        let settings = DeviceSettings.initial(for: profile)
        #expect(settings["sensitivity"] == .presets([.init(800), .init(4000)], active: 1))
        #expect(settings["polling_rate"] == .choice("1000"))
        #expect(settings["logo_color"] == .color(.off))
        #expect(try settings.commands(for: profile).map(\.label).count == 7)
    }
}
