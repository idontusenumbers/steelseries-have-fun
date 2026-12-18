import Foundation

/// Persists the last-applied settings per physical mouse.
///
/// The Rival 3 protocol has no command to read settings back, so this is the app's only record
/// of what is on the mouse. Keyed by `MouseDevice.persistenceKey` (model, PID, USB location).
public struct SettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let prefix = "settings."

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load(for device: MouseDevice) -> MouseSettings? {
        guard let data = defaults.data(forKey: prefix + device.persistenceKey) else { return nil }
        return try? JSONDecoder().decode(MouseSettings.self, from: data)
    }

    public func save(_ settings: MouseSettings, for device: MouseDevice) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: prefix + device.persistenceKey)
    }
}
