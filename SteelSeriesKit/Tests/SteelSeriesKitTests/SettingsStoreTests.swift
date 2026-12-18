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

    private func record(_ key: String, serial: String? = nil, profile: String = "rival3",
                        applied: TimeInterval = 0, port: Int? = nil) -> SavedMouse {
        SavedMouse(key: key, name: "SteelSeries Rival 3", profileKey: profile, serialNumber: serial,
                   lastApplied: Date(timeIntervalSince1970: applied), lastLocationID: port)
    }

    @Test func lastPortPicksBetweenIdenticalMice() {
        let records = [record("mouse-a", port: 0x100), record("mouse-b", port: 0x200)]
        #expect(MouseMatcher.match(device(location: 0x200), records: records, inUse: [],
                                   unmatchedSameModel: 2) == .record("mouse-b"))
        // On a port neither was last on: ask.
        #expect(MouseMatcher.match(device(location: 0x300), records: records, inUse: [],
                                   unmatchedSameModel: 2) == .ask(["mouse-a", "mouse-b"]))
        // The other mouse took its record: the one left is this one.
        #expect(MouseMatcher.match(device(location: 0x300), records: records, inUse: ["mouse-a"],
                                   unmatchedSameModel: 1) == .record("mouse-b"))
    }

    @Test func storeKeepsLastPort() throws {
        let defaults = try #require(UserDefaults(suiteName: "sshf-test-\(UUID().uuidString)"))
        let store = SettingsStore(defaults: defaults)
        store.save(.initial(for: .rival3), key: "mouse-a", for: device(location: 0x100))
        #expect(store.savedMice().first?.lastLocationID == 0x100)
        store.setNickname("Daily", key: "mouse-a")
        store.setLocation(0x200, key: "mouse-a")
        #expect(store.savedMice().first?.lastLocationID == 0x200)
        #expect(store.savedMice().first?.nickname == "Daily")
    }

    @Test func storesNamesAndForgets() throws {
        let defaults = try #require(UserDefaults(suiteName: "sshf-test-\(UUID().uuidString)"))
        defaults.set(Data(), forKey: "settings.v2.rival3-184C-03124440")
        let store = SettingsStore(defaults: defaults)
        #expect(defaults.object(forKey: "settings.v2.rival3-184C-03124440") == nil)  // old port keys dropped
        #expect(store.savedMice().isEmpty)

        let mouse = device(location: 0x0312_4440)
        let key = SavedMouse.newKey()
        store.save(.initial(for: .rival3), key: key, for: mouse)
        store.setNickname("Spare", key: key)
        store.save(.rivalcfgDefaults(for: .rival3), key: key, for: mouse)  // keeps the name
        let saved = try #require(store.savedMice().first)
        #expect(saved.label == "Spare")
        #expect(saved.profileKey == "rival3" && saved.serialNumber == nil)
        #expect(store.load(key: key) == .rivalcfgDefaults(for: .rival3))

        store.remove(key: key)
        #expect(store.savedMice().isEmpty)
    }

    @Test func singleMouseFollowsToAnyPort() {
        let records = [record("mouse-a")]
        #expect(MouseMatcher.match(device(location: 0x0110_0000), records: records, inUse: [],
                                   unmatchedSameModel: 1) == .record("mouse-a"))
    }

    @Test func asksWhenAmbiguous() {
        // Two remembered, one plugged in: ask, most recently applied first.
        let records = [record("mouse-a", applied: 1), record("mouse-b", applied: 2)]
        #expect(MouseMatcher.match(device(location: 1), records: records, inUse: [],
                                   unmatchedSameModel: 1) == .ask(["mouse-b", "mouse-a"]))
        // One remembered, two identical plugged in: ask.
        #expect(MouseMatcher.match(device(location: 1), records: [record("mouse-a")], inUse: [],
                                   unmatchedSameModel: 2) == .ask(["mouse-a"]))
        // Records already taken by another connected mouse aren't offered.
        #expect(MouseMatcher.match(device(location: 1), records: records, inUse: ["mouse-b"],
                                   unmatchedSameModel: 2) == .ask(["mouse-a"]))
    }

    @Test func newWhenNothingFits() {
        let records = [record("mouse-a", profile: "rival100"), record("serial-X", serial: "X")]
        #expect(MouseMatcher.match(device(location: 1), records: records, inUse: [],
                                   unmatchedSameModel: 1) == .new)
        #expect(MouseMatcher.match(device(location: 1), records: [record("mouse-a")], inUse: ["mouse-a"],
                                   unmatchedSameModel: 2) == .new)
    }

    @Test func serialMiceUseTheirOwnRecord() {
        let records = [record("mouse-a"), record("serial-ABC", serial: "ABC")]
        #expect(MouseMatcher.match(device(location: 5, serial: "ABC"), records: records, inUse: [],
                                   unmatchedSameModel: 0) == .record("serial-ABC"))
        #expect(MouseMatcher.match(device(location: 5, serial: "XYZ"), records: records, inUse: [],
                                   unmatchedSameModel: 0) == .new)
    }
}
