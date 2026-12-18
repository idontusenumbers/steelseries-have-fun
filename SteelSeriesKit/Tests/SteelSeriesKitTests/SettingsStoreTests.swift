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

    @Test func listsAndForgets() throws {
        let defaults = try #require(UserDefaults(suiteName: "sshf-test-\(UUID().uuidString)"))
        let store = SettingsStore(defaults: defaults)
        #expect(store.savedMice().isEmpty)
        store.save(.initial(for: .rival3), for: device(location: 0x0312_4440, serial: "ABC"))
        store.save(.initial(for: .rival3), for: device(location: 0x0312_3120))
        let saved = store.savedMice()
        #expect(saved.count == 2)
        #expect(saved.allSatisfy { $0.name == "SteelSeries Rival 3" && $0.profileKey == "rival3" })
        #expect(saved.contains { $0.serialNumber == "ABC" })
        store.remove(key: device(location: 0x0312_3120).persistenceKey)
        #expect(store.savedMice().map(\.key) == [device(location: 0x0312_4440).persistenceKey])
    }

    @Test func oldEntriesGetANameFromTheirKey() {
        let saved = SavedMouse(fromKey: "rival3-184C-03124440")
        #expect(saved.profileKey == "rival3")
        #expect(saved.name.contains("Rival 3"))
    }
}
