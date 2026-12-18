import Foundation

/// Persists the last-applied settings per physical mouse, keyed by `MouseDevice.persistenceKey`
/// (profile, PID, USB location). The mice have no command to read settings back, so this is the
/// app's only record of what is on each one.
public struct SettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let prefix = "settings.v2."

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load(for device: MouseDevice) -> DeviceSettings? {
        guard let data = defaults.data(forKey: prefix + device.persistenceKey) else { return nil }
        return try? JSONDecoder().decode(DeviceSettings.self, from: data)
    }

    public func save(_ settings: DeviceSettings, for device: MouseDevice) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: prefix + device.persistenceKey)
    }
}
