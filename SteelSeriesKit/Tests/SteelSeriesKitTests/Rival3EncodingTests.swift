import Testing
@testable import SteelSeriesKit

/// Expected bytes come from rivalcfg's own test suite (`test/devices/old_specs/test_rival3.py`),
/// minus its two-byte `report_type, report_id` prefix (`02 00`).
@Suite("Rival 3 command encoding")
struct Rival3EncodingTests {
    let encoder = CommandEncoder(model: .rival3)

    @Test("CPI stages match rivalcfg", arguments: [
        ([200], 0, [0x0B, 0x00, 0x01, 0x01, 0x04]),
        ([200, 400], 0, [0x0B, 0x00, 0x02, 0x01, 0x04, 0x08]),
        ([200, 400, 800, 1600], 0, [0x0B, 0x00, 0x04, 0x01, 0x04, 0x08, 0x12, 0x24]),
        // Charlie's GG config: 800 / 4000, second stage active (GG stores 18 / 92, level_active 2).
        ([800, 4000], 1, [0x0B, 0x00, 0x02, 0x02, 0x12, 0x5C]),
        ([200, 2000, 4800, 7200, 8500], 4, [0x0B, 0x00, 0x05, 0x05, 0x04, 0x2E, 0x6F, 0xA7, 0xC5]),
    ] as [([Int], Int, [UInt8])])
    func cpi(stages: [Int], active: Int, expected: [UInt8]) throws {
        #expect(try encoder.cpiStages(stages, activeStage: active) == expected)
    }

    @Test("CPI snaps to the nearest supported value, ties go down")
    func cpiSnapping() throws {
        let table = SensorTables.trueMoveCore
        #expect(table.nearestCPI(to: 849) == 800)
        #expect(table.nearestCPI(to: 850) == 800)
        #expect(table.nearestCPI(to: 851) == 900)
        #expect(table.nearestCPI(to: 50) == 200)
        #expect(table.nearestCPI(to: 99_999) == 8500)
        #expect(table.cpi(forValue: 0x5C) == 4000)
        #expect(table.supportedCPIs.count == 84)
    }

    @Test("CPI validation")
    func cpiValidation() {
        #expect(throws: CommandEncoder.EncodingError.noStages) { try encoder.cpiStages([], activeStage: 0) }
        #expect(throws: CommandEncoder.EncodingError.tooManyStages(given: 6, max: 5)) {
            try encoder.cpiStages([200, 300, 400, 500, 600, 700], activeStage: 0)
        }
        #expect(throws: CommandEncoder.EncodingError.activeStageOutOfRange(2)) {
            try encoder.cpiStages([200, 400], activeStage: 2)
        }
    }

    @Test("Polling rate matches rivalcfg", arguments: [
        (125, [0x04, 0x00, 0x04]),
        (250, [0x04, 0x00, 0x03]),
        (500, [0x04, 0x00, 0x02]),
        (1000, [0x04, 0x00, 0x01]),
    ] as [(Int, [UInt8])])
    func polling(hz: Int, expected: [UInt8]) throws {
        #expect(try encoder.pollingRate(hz) == expected)
    }

    @Test("Unsupported polling rate throws")
    func pollingInvalid() {
        #expect(throws: CommandEncoder.EncodingError.unsupportedPollingRate(333)) { try encoder.pollingRate(333) }
    }

    @Test("LED colors match rivalcfg", arguments: [
        (UInt8(0x01), LEDColor(red: 0xAB, green: 0xCD, blue: 0xEF), [0x05, 0x00, 0x01, 0xAB, 0xCD, 0xEF, 0x64]),
        (UInt8(0x02), LEDColor(red: 0xFF, green: 0, blue: 0), [0x05, 0x00, 0x02, 0xFF, 0x00, 0x00, 0x64]),
        (UInt8(0x03), LEDColor(red: 0xAB, green: 0xCD, blue: 0xEF), [0x05, 0x00, 0x03, 0xAB, 0xCD, 0xEF, 0x64]),
        (UInt8(0x04), LEDColor(red: 0xFF, green: 0, blue: 0), [0x05, 0x00, 0x04, 0xFF, 0x00, 0x00, 0x64]),
    ] as [(UInt8, LEDColor, [UInt8])])
    func ledColor(led: UInt8, color: LEDColor, expected: [UInt8]) throws {
        #expect(try encoder.ledColor(led, color: color, brightness: 100) == expected)
    }

    @Test("Brightness is clamped to 0–100")
    func brightness() throws {
        #expect(try encoder.ledColor(0x04, color: .off, brightness: 50).last == 0x32)
        #expect(try encoder.ledColor(0x04, color: .off, brightness: 255).last == 0x64)
    }

    @Test("Lighting effects match rivalcfg", arguments: [
        ("rainbow-shift", UInt8(0x00)),
        ("breath-fast", 0x01),
        ("breath", 0x02),
        ("breath-slow", 0x03),
        ("steady", 0x04),
        ("rainbow-breath", 0x05),
        ("disco", 0x06),
    ])
    func effect(key: String, value: UInt8) throws {
        #expect(try encoder.lightingEffect(key) == [0x06, 0x00, value])
    }

    @Test("Save matches rivalcfg")
    func save() throws {
        #expect(try encoder.save() == [0x09, 0x00])
    }

    @Test("Full settings produce CPI, polling, effect and one color per LED")
    func fullSettings() throws {
        let commands = try encoder.commands(for: .defaults(for: .rival3))
        #expect(commands.map(\.payload) == [
            [0x0B, 0x00, 0x02, 0x02, 0x12, 0x5C],
            [0x04, 0x00, 0x01],
            [0x06, 0x00, 0x04],
            [0x05, 0x00, 0x01, 0x00, 0x00, 0x00, 0x64],
            [0x05, 0x00, 0x02, 0x00, 0x00, 0x00, 0x64],
            [0x05, 0x00, 0x03, 0x00, 0x00, 0x00, 0x64],
            [0x05, 0x00, 0x04, 0x00, 0x00, 0x00, 0x64],
        ])
    }

    @Test("Both Rival 3 product IDs resolve to the same model")
    func modelLookup() {
        #expect(MouseModel.model(vendorID: 0x1038, productID: 0x1824) == .rival3)
        #expect(MouseModel.model(vendorID: 0x1038, productID: 0x184C) == .rival3)
        #expect(MouseModel.model(vendorID: 0x1038, productID: 0x1830) == nil)
    }
}

@Suite("Dry-run transport")
struct DryRunTransportTests {
    let device = MouseDevice(model: .rival3, productID: 0x184C, locationID: 0x0312_3120,
                             productName: "SteelSeries Rival 3", versionNumber: 0x51,
                             serialNumber: nil, registryEntryID: 1)

    @Test("Pads to 32 bytes and logs")
    func padsAndLogs() async throws {
        let transport = DryRunTransport()
        try await transport.send(EncodedCommand(label: "Save", payload: [0x09, 0x00]), to: device)
        let log = await transport.log
        #expect(log.count == 1)
        #expect(log[0].report.count == 32)
        #expect(Array(log[0].report.prefix(2)) == [0x09, 0x00])
        #expect(log[0].report.dropFirst(2).allSatisfy { $0 == 0 })
        #expect(transport.isDryRun)
    }

    @Test("Persistence key uses model, PID and location")
    func persistenceKey() {
        #expect(device.persistenceKey == "rival_3-184C-03123120")
        #expect(device.firmwareDescription == "0.51")
    }
}
