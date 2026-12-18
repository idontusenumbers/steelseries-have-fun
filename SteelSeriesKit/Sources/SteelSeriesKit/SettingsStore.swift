import Foundation

/// Persists the last-applied settings per physical mouse, keyed by `MouseDevice.persistenceKey`
/// (profile, PID, USB location). The mice have no command to read settings back, so this is the
/// app's only record of what is on each one.
public struct SettingsStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let prefix = "settings.v2."
    private let infoPrefix = "mouseinfo.v1."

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
        let info = SavedMouse(key: device.persistenceKey, name: device.displayName,
                              profileKey: device.profile.key, serialNumber: device.serialNumber)
        if let infoData = try? JSONEncoder().encode(info) {
            defaults.set(infoData, forKey: infoPrefix + device.persistenceKey)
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
                return SavedMouse(fromKey: key)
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

    /// For entries saved before names were stored: "<profile>-<PID>-<location>".
    init(fromKey key: String) {
        let parts = key.split(separator: "-")
        let profileKey = parts.dropLast(2).joined(separator: "-")
        let pid = parts.count >= 2 ? Int(parts[parts.count - 2], radix: 16) : nil
        let profile = DeviceProfile.catalog.first { $0.key == profileKey }
        let name = profile?.models.first { $0.productID == pid }?.name ?? profile?.name ?? key
        self.init(key: key, name: name, profileKey: profileKey, serialNumber: nil)
    }
}
