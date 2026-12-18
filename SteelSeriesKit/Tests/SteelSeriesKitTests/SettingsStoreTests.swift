import Foundation
import Testing
@testable import SteelSeriesKit

@Suite("Remembered mice")
struct SettingsStoreTests {
    private func device(location: Int, serial: String? = nil) -> MouseDevice {
        MouseDevice(profile: .rival3, model: DeviceProfile.rival3.models[0], productID: 0x184C,
                    locationID: location, productName: "SteelSeries Rival 3", versionNumber: 0x51,
                    serialNumber: serial, registryEntryID: 1)
    }

    @Test func remembersOnlyMiceWithSerialNumbers() throws {
        let defaults = try #require(UserDefaults(suiteName: "sshf-test-\(UUID().uuidString)"))
        defaults.set(Data(), forKey: "settings.v2.rival3-184C-03124440")
        let store = SettingsStore(defaults: defaults)
        #expect(defaults.object(forKey: "settings.v2.rival3-184C-03124440") == nil)  // old port keys dropped
        #expect(store.savedMice().isEmpty)

        let withSerial = device(location: 0x0312_4440, serial: "ABC")
        let noSerial = device(location: 0x0312_3120)
        store.save(.initial(for: .rival3), for: withSerial)
        store.save(.initial(for: .rival3), for: noSerial)
        #expect(store.savedMice().map(\.key) == ["serial-ABC"])
        #expect(store.load(for: noSerial) == nil)
        // The same serial on another port is the same mouse.
        #expect(store.load(for: device(location: 0x0110_0000, serial: "ABC")) != nil)

        store.remove(key: "serial-ABC")
        #expect(store.savedMice().isEmpty)
    }
}
