import Foundation

/// A named set of settings that can be loaded onto any mouse with the same profile.
public struct Preset: Codable, Sendable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var profileKey: String
    public var settings: DeviceSettings

    public init(id: UUID = UUID(), name: String, profileKey: String, settings: DeviceSettings) {
        self.id = id
        self.name = name
        self.profileKey = profileKey
        self.settings = settings
    }
}

/// Stores presets in UserDefaults as JSON.
public struct PresetStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key = "presets.v2"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> [Preset] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Preset].self, from: data)) ?? []
    }

    public func save(_ presets: [Preset]) {
        guard let data = try? JSONEncoder().encode(presets) else { return }
        defaults.set(data, forKey: key)
    }
}
