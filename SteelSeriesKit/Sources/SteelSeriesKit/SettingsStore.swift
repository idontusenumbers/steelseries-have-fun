import Foundation

/// Persists the last-applied settings per physical mouse, keyed by its serial number
/// (`MouseDevice.storageKey`). Mice without a serial number are not stored. The mice have no
/// command to read settings back, so this is the app's only record of what is on each one.
public struct SettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let prefix = "settings.v3."
    private let infoPrefix = "mouseinfo.v2."
    /// Earlier versions keyed records by model, product ID and USB port; those are dropped.
    private static let oldPrefixes = ["settings.v1.", "settings.v2.", "mouseinfo.v1."]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        for key in defaults.dictionaryRepresentation().keys
        where Self.oldPrefixes.contains(where: { key.hasPrefix($0) }) {
            defaults.removeObject(forKey: key)
        }
    }

    public func load(for device: MouseDevice) -> DeviceSettings? {
        guard let key = device.storageKey,
              let data = defaults.data(forKey: prefix + key) else { return nil }
        return try? JSONDecoder().decode(DeviceSettings.self, from: data)
    }

    public func save(_ settings: DeviceSettings, for device: MouseDevice) {
        guard let key = device.storageKey,
              let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: prefix + key)
        let info = SavedMouse(key: key, name: device.displayName,
                              profileKey: device.profile.key, serialNumber: device.serialNumber)
        if let infoData = try? JSONEncoder().encode(info) {
            defaults.set(infoData, forKey: infoPrefix + key)
        }
    }

    /// Every mouse with remembered settings, plugged in or not.
    public func savedMice() -> [SavedMouse] {
        defaults.dictionaryRepresentation().keys
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
            .map { key in
                if let data = defaults.data(forKey: infoPrefix + key),
                   let info = try? JSONDecoder().decode(SavedMouse.self, from: data) {
                    return info
                }
                return SavedMouse(key: key, name: "Unknown mouse", profileKey: "", serialNumber: nil)
            }
            .sorted { ($0.name, $0.key) < ($1.name, $1.key) }
    }

    /// Forgets a mouse's remembered settings.
    public func remove(key: String) {
        defaults.removeObject(forKey: prefix + key)
        defaults.removeObject(forKey: infoPrefix + key)
    }
}

/// A mouse the app remembers settings for (shown greyed out in the sidebar when unplugged).
public struct SavedMouse: Codable, Hashable, Identifiable, Sendable {
    public var id: String { key }
    public let key: String
    public let name: String
    public let profileKey: String
    public let serialNumber: String?

    public init(key: String, name: String, profileKey: String, serialNumber: String?) {
        self.key = key
        self.name = name
        self.profileKey = profileKey
        self.serialNumber = serialNumber
    }
}
