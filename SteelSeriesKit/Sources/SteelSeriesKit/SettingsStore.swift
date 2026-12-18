import Foundation

/// Persists the last-applied settings per remembered mouse. The mice have no command to read
/// settings back, so this is the app's only record of what is on each one.
///
/// - A mouse with a serial number has one record, keyed by the serial ("serial-<serial>").
/// - Mice without one (like the Rival 3) can't be told apart between connections, so their
///   records are per model ("mouse-<uuid>", tagged with the model) and optionally named by the
///   user. Each record also notes the USB port the mouse was last on, as a hint: `MouseMatcher`
///   uses it to pick between identical mice. The port and product ID are never used as keys.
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

    public func load(key: String) -> DeviceSettings? {
        guard let data = defaults.data(forKey: prefix + key) else { return nil }
        return try? JSONDecoder().decode(DeviceSettings.self, from: data)
    }

    /// Saves settings under `key`, keeping the record's existing nickname.
    public func save(_ settings: DeviceSettings, key: String, for device: MouseDevice) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: prefix + key)
        let existing = info(key: key)
        write(SavedMouse(key: key, name: device.displayName, nickname: existing?.nickname,
                         profileKey: device.profile.key, serialNumber: device.serialNumber,
                         lastApplied: Date(), lastLocationID: device.locationID))
    }

    /// Notes the port a remembered mouse is on now.
    public func setLocation(_ locationID: Int, key: String) {
        guard let current = info(key: key), current.lastLocationID != locationID else { return }
        write(current.with(nickname: current.nickname, lastLocationID: locationID))
    }

    /// Names (or, with nil, unnames) a remembered mouse.
    public func setNickname(_ nickname: String?, key: String) {
        guard let current = info(key: key) else { return }
        let trimmed = nickname?.trimmingCharacters(in: .whitespacesAndNewlines)
        write(current.with(nickname: trimmed?.isEmpty == false ? trimmed : nil,
                           lastLocationID: current.lastLocationID))
    }

    /// Every remembered mouse, plugged in or not.
    public func savedMice() -> [SavedMouse] {
        defaults.dictionaryRepresentation().keys
            .filter { $0.hasPrefix(prefix) }
            .map { String($0.dropFirst(prefix.count)) }
            .map { info(key: $0) ?? SavedMouse(key: $0, name: "Unknown mouse", nickname: nil,
                                                profileKey: "", serialNumber: nil, lastApplied: nil) }
            .sorted { ($0.label, $0.key) < ($1.label, $1.key) }
    }

    /// Forgets a mouse's remembered settings.
    public func remove(key: String) {
        defaults.removeObject(forKey: prefix + key)
        defaults.removeObject(forKey: infoPrefix + key)
    }

    private func info(key: String) -> SavedMouse? {
        guard let data = defaults.data(forKey: infoPrefix + key) else { return nil }
        return try? JSONDecoder().decode(SavedMouse.self, from: data)
    }

    private func write(_ info: SavedMouse) {
        if let data = try? JSONEncoder().encode(info) { defaults.set(data, forKey: infoPrefix + info.key) }
    }
}

/// A mouse the app remembers settings for.
public struct SavedMouse: Codable, Hashable, Identifiable, Sendable {
    public var id: String { key }
    public let key: String
    /// The model's name.
    public let name: String
    /// A name the user gave this mouse, like "Daily".
    public let nickname: String?
    public let profileKey: String
    public let serialNumber: String?
    public let lastApplied: Date?
    /// USB port it was last on: a hint for telling identical mice apart, never a key.
    public let lastLocationID: Int?

    public var label: String { nickname ?? name }

    public init(key: String, name: String, nickname: String? = nil, profileKey: String,
                serialNumber: String?, lastApplied: Date? = nil, lastLocationID: Int? = nil) {
        self.key = key
        self.name = name
        self.nickname = nickname
        self.profileKey = profileKey
        self.serialNumber = serialNumber
        self.lastApplied = lastApplied
        self.lastLocationID = lastLocationID
    }

    func with(nickname: String?, lastLocationID: Int?) -> SavedMouse {
        SavedMouse(key: key, name: name, nickname: nickname, profileKey: profileKey,
                   serialNumber: serialNumber, lastApplied: lastApplied, lastLocationID: lastLocationID)
    }

    /// Key for a new record of a mouse without a serial number.
    public static func newKey() -> String { "mouse-" + UUID().uuidString }
}

/// Decides which remembered record a newly connected mouse uses.
public enum MouseMatcher {
    public enum Result: Equatable, Sendable {
        /// Use this record.
        case record(String)
        /// It could be any of these; ask the user.
        case ask([String])
        /// No record fits; start fresh.
        case new
    }

    /// - Parameters:
    ///   - records: every remembered mouse.
    ///   - inUse: record keys already matched to other connected mice.
    ///   - unmatchedSameModel: connected mice of this model without a serial number that aren't
    ///     matched to a record yet, this one included.
    public static func match(_ device: MouseDevice, records: [SavedMouse], inUse: Set<String>,
                             unmatchedSameModel: Int) -> Result {
        if let key = device.storageKey {
            return records.contains { $0.key == key } ? .record(key) : .new
        }
        let candidates = records
            .filter { $0.serialNumber == nil && $0.profileKey == device.profile.key && !inUse.contains($0.key) }
            .sorted { ($0.lastApplied ?? .distantPast) > ($1.lastApplied ?? .distantPast) }
        if candidates.isEmpty { return .new }
        // Back on the port it was last on: most likely the same mouse.
        let samePort = candidates.filter { $0.lastLocationID == device.locationID }
        if samePort.count == 1 { return .record(samePort[0].key) }
        // One remembered mouse of this model and only one plugged in: it's that one, on any port.
        if candidates.count == 1 && unmatchedSameModel == 1 { return .record(candidates[0].key) }
        return .ask(candidates.map(\.key))
    }
}
