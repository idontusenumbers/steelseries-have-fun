import Foundation
import Testing
@testable import SteelSeriesKit

@Suite("Presets")
struct PresetTests {
    @Test("Presets round-trip through the store")
    func roundTrip() throws {
        let suite = "sshf.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        var settings = DeviceSettings.initial(for: .rival3)
        settings["sensitivity"] = .presets([.init(400), .init(1200), .init(3200)], active: 0)
        settings["logo_color"] = .color(RGB(red: 255, green: 0, blue: 0))
        let presets = [Preset(name: "Gaming", profileKey: "rival3", settings: settings)]

        let store = PresetStore(defaults: defaults)
        #expect(store.load().isEmpty)
        store.save(presets)
        #expect(store.load() == presets)
    }
}
