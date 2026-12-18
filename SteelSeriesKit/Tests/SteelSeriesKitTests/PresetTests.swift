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

        var settings = MouseSettings.defaults(for: .rival3)
        settings.cpiStages = [400, 1200, 3200]
        settings.ledColors[0x04] = LEDColor(red: 255, green: 0, blue: 0)
        let presets = [Preset(name: "Gaming", modelKey: "rival_3", settings: settings)]

        let store = PresetStore(defaults: defaults)
        #expect(store.load().isEmpty)
        store.save(presets)
        #expect(store.load() == presets)
    }
}
