import AppKit
import Foundation
import Observation
import SteelSeriesKit

@MainActor
@Observable
final class AppModel {
    var devices: [MouseDevice] = []
    var selection: MouseDevice.ID?
    /// Edited settings per device (persistence key).
    var settings: [String: DeviceSettings] = [:]
    /// Last-applied settings per device, so the UI can show unapplied changes.
    private(set) var applied: [String: DeviceSettings] = [:]
    /// Mice with no remembered record (their values are a guess).
    private(set) var neverApplied: Set<String> = []
    /// Mice applied to since they were plugged in. Save to Mouse needs an Apply first.
    private(set) var appliedThisSession: Set<String> = []
    /// Every remembered mouse, connected or not.
    private(set) var savedMice: [SavedMouse] = []
    /// Which remembered record each connected mouse uses (for this connection).
    private(set) var recordKeys: [String: String] = [:]
    /// Connected mice that could be one of several remembered mice: the record keys to ask about.
    private(set) var pendingIdentity: [String: [String]] = [:]

    /// Remembered mice that aren't plugged in (shown greyed out).
    var disconnectedSavedMice: [SavedMouse] {
        let inUse = Set(recordKeys.values)
        return savedMice.filter { !inUse.contains($0.key) }
    }
    func hasSavedSettings(_ device: MouseDevice) -> Bool { recordKeys[device.id] != nil }
    func savedMouse(_ key: String) -> SavedMouse? { savedMice.first { $0.key == key } }
    func record(for device: MouseDevice) -> SavedMouse? { recordKeys[device.id].flatMap(savedMouse) }

    /// Sidebar/menu name: the user's name for the mouse, or its model name.
    func label(for device: MouseDevice) -> String { record(for: device)?.nickname ?? device.displayName }

    /// A Mouse-menu command for the selected mouse's panel to carry out (it owns the
    /// untested-model confirmation), then clear.
    enum MenuRequest: Equatable { case apply, save, saveToAll, reset }
    var menuRequest: MenuRequest?
    var log: [TransportLogEntry] = []
    var lastError: String?
    var isBusy = false

    /// Devices (by id) that moved or clicked in the last moment.
    private(set) var activeDevices: Set<String> = []
    private var activityClears: [String: Task<Void, Never>] = [:]
    /// Whether the activity highlight can work (Input Monitoring allowed).
    private(set) var activityAvailable = false

    /// Debug option (View › Dry Run): log the bytes instead of sending them. Off by default.
    var dryRun = UserDefaults.standard.bool(forKey: "dryRun") {
        didSet { UserDefaults.standard.set(dryRun, forKey: "dryRun") }
    }
    private let dryRunTransport = DryRunTransport()
    private let liveTransport = IOHIDTransport()
    var transport: any HIDTransport { dryRun ? dryRunTransport : liveTransport }
    private let store = SettingsStore()
    private let presetStore = PresetStore()
    var presets: [Preset] = []
    private let monitor = DeviceMonitor()
    private let activity = ActivityMonitor()

    init() {
        presets = presetStore.load()
        monitor.onChange = { [weak self] devices in self?.devicesChanged(devices) }
        monitor.start()
        devicesChanged(monitor.devices)
        activity.onActivity = { [weak self] location in self?.activityAt(location) }
        startActivityMonitor()
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.startActivityMonitor() }
        }
    }

    var selectedDevice: MouseDevice? {
        devices.first { $0.id == selection }
    }

    private func devicesChanged(_ newDevices: [MouseDevice]) {
        devices = newDevices
        let ids = Set(newDevices.map(\.id))
        appliedThisSession.formIntersection(ids)
        recordKeys = recordKeys.filter { ids.contains($0.key) }
        pendingIdentity = pendingIdentity.filter { ids.contains($0.key) }
        for id in settings.keys where !ids.contains(id) {
            settings[id] = nil
            applied[id] = nil
        }
        savedMice = store.savedMice()
        // Mice can't report their settings. The starting values are the best guess of what's on
        // the mouse, so they count as applied: the orange dot only appears after an edit.
        // Mice back on their last port are matched first, so the rest choose among what's left.
        let fresh = newDevices.filter { settings[$0.id] == nil }
        let onKnownPort = Set(savedMice.compactMap(\.lastLocationID))
        for device in fresh.sorted(by: { onKnownPort.contains($0.locationID) && !onKnownPort.contains($1.locationID) }) {
            let unmatched = newDevices.filter {
                $0.serialNumber == nil && $0.profile.key == device.profile.key && recordKeys[$0.id] == nil
                    && (settings[$0.id] == nil || pendingIdentity[$0.id] != nil || neverApplied.contains($0.id))
            }.count
            switch MouseMatcher.match(device, records: savedMice, inUse: Set(recordKeys.values),
                                      unmatchedSameModel: unmatched) {
            case .record(let key):
                use(key, for: device)
            case .ask(let keys):
                pendingIdentity[device.id] = keys
                startFresh(device)
            case .new:
                startFresh(device)
            }
        }
        if selection == nil || !devices.contains(where: { $0.id == selection }) {
            selection = devices.first?.id
        }
    }

    private func use(_ key: String, for device: MouseDevice) {
        let values = store.load(key: key) ?? .initial(for: device.profile)
        store.setLocation(device.locationID, key: key)
        recordKeys[device.id] = key
        settings[device.id] = values
        applied[device.id] = values
        neverApplied.remove(device.id)
        pendingIdentity[device.id] = nil
    }

    private func startFresh(_ device: MouseDevice) {
        let values = DeviceSettings.initial(for: device.profile)
        settings[device.id] = values
        applied[device.id] = values
        neverApplied.insert(device.id)
    }

    /// The user's answer to "Which mouse is this?": a remembered record, or nil for a new mouse.
    func identify(_ device: MouseDevice, as key: String?) {
        if let key {
            use(key, for: device)
            savedMice = store.savedMice()
            // Another connected mouse that was waiting on the same record can't be this one.
            for (id, keys) in pendingIdentity where keys.contains(key) {
                let rest = keys.filter { $0 != key }
                pendingIdentity[id] = rest.isEmpty ? nil : rest
            }
        } else {
            pendingIdentity[device.id] = nil
        }
    }

    /// Other remembered mice this one could be (for "Not this mouse?").
    func alternatives(for device: MouseDevice) -> [String] {
        guard device.serialNumber == nil else { return [] }
        let others = Set(recordKeys.filter { $0.key != device.id }.values)
        return savedMice.filter {
            $0.serialNumber == nil && $0.profileKey == device.profile.key && !others.contains($0.key)
                && $0.key != recordKeys[device.id]
        }.map(\.key)
    }

    /// Reopens "Which mouse is this?" for a mouse that was matched automatically.
    func reconsider(_ device: MouseDevice) {
        guard let current = recordKeys[device.id] else { return }
        pendingIdentity[device.id] = [current] + alternatives(for: device)
    }

    /// Names a connected mouse, remembering it (with its applied settings) if it wasn't yet.
    func rename(_ device: MouseDevice, to name: String) {
        let key = recordKeys[device.id] ?? device.storageKey ?? SavedMouse.newKey()
        if store.load(key: key) == nil, let values = applied[device.id] {
            store.save(values, key: key, for: device)
        }
        recordKeys[device.id] = key
        pendingIdentity[device.id] = nil
        neverApplied.remove(device.id)
        store.setNickname(name, key: key)
        store.setLocation(device.locationID, key: key)
        savedMice = store.savedMice()
    }

    func rename(savedKey key: String, to name: String) {
        store.setNickname(name, key: key)
        savedMice = store.savedMice()
    }

    /// Forgets a remembered mouse. Nothing is sent to any mouse.
    func forget(key: String) {
        store.remove(key: key)
        savedMice = store.savedMice()
        for (id, recordKey) in recordKeys where recordKey == key {
            recordKeys[id] = nil
            neverApplied.insert(id)
        }
        for (id, keys) in pendingIdentity where keys.contains(key) {
            let rest = keys.filter { $0 != key }
            pendingIdentity[id] = rest.isEmpty ? nil : rest
        }
    }

    func hasUnappliedChanges(_ device: MouseDevice) -> Bool {
        settings[device.id] != applied[device.id]
    }

    /// Save stores what the mouse is running, so it's only offered after an Apply with no edits since.
    func canSave(_ device: MouseDevice) -> Bool {
        appliedThisSession.contains(device.id) && !hasUnappliedChanges(device)
    }

    func resetToDefaults(_ device: MouseDevice) {
        settings[device.id] = .rivalcfgDefaults(for: device.profile)
    }

    // MARK: Activity highlight

    func startActivityMonitor() {
        activityAvailable = activity.start()
    }

    func requestInputMonitoring() {
        if !MotionCounter.hasPermission { MotionCounter.requestPermission() }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    private func activityAt(_ location: Int) {
        for device in devices where device.locationID == location {
            let id = device.id
            activeDevices.insert(id)
            activityClears[id]?.cancel()
            activityClears[id] = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                self?.activeDevices.remove(id)
            }
        }
    }

    // MARK: Untested models

    /// Untested profiles the user has agreed to send to (remembered per profile).
    func needsUntestedConfirmation(_ device: MouseDevice) -> Bool {
        !dryRun && !device.profile.isTested
            && !UserDefaults.standard.bool(forKey: "confirmedUntested." + device.profile.key)
    }

    func confirmUntested(_ device: MouseDevice) {
        UserDefaults.standard.set(true, forKey: "confirmedUntested." + device.profile.key)
    }

    // MARK: Sending

    /// Sends every setting to the mouse.
    func apply(_ device: MouseDevice) async {
        guard let current = settings[device.id] else { return }
        await run(device) {
            for command in try current.commands(for: device.profile) { try await self.send(command, to: device) }
            // Only a real send changes what is on the mouse.
            guard !self.transport.isDryRun else { return }
            self.applied[device.id] = current
            self.neverApplied.remove(device.id)
            self.appliedThisSession.insert(device.id)
            let key = self.recordKeys[device.id] ?? device.storageKey ?? SavedMouse.newKey()
            self.recordKeys[device.id] = key
            self.pendingIdentity[device.id] = nil
            self.store.save(current, key: key, for: device)
            self.savedMice = self.store.savedMice()
        }
    }

    /// Sends `source`'s current settings to each target mouse (same model only), then saves them
    /// to each one's memory. Targets take on those settings in the editor too.
    func applyAndSave(from source: MouseDevice, to targets: [MouseDevice]) async {
        guard let values = settings[source.id] else { return }
        for target in targets where target.profile.key == source.profile.key {
            settings[target.id] = values
            await apply(target)
            guard lastError == nil else { return }
            await saveToMouse(target)
            guard lastError == nil else { return }
        }
    }

    /// Writes the applied settings to the mouse's onboard memory.
    func saveToMouse(_ device: MouseDevice) async {
        guard let save = SettingEncoder.save(device.profile) else { return }
        await run(device) { try await self.send(save, to: device) }
    }

    /// Runs a setting that has no value (for example a lighting effect), right away.
    func runAction(_ spec: SettingSpec, on device: MouseDevice) async {
        await run(device) {
            try await self.send(SettingEncoder.command(for: spec, value: .action), to: device)
        }
    }

    func clearLog() { log.removeAll() }

    // MARK: Presets

    func presets(for device: MouseDevice) -> [Preset] {
        presets.filter { $0.profileKey == device.profile.key }
    }

    func savePreset(named name: String, from device: MouseDevice) {
        guard let current = settings[device.id] else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let index = presets.firstIndex(where: { $0.name == trimmed && $0.profileKey == device.profile.key }) {
            presets[index].settings = current
        } else {
            presets.append(Preset(name: trimmed, profileKey: device.profile.key, settings: current))
        }
        presetStore.save(presets)
    }

    /// Loads a preset into the editor for `device`. Press Apply to send it.
    func load(_ preset: Preset, into device: MouseDevice) {
        settings[device.id] = preset.settings
    }

    func deletePreset(_ preset: Preset) {
        presets.removeAll { $0.id == preset.id }
        presetStore.save(presets)
    }

    private func send(_ command: EncodedCommand, to device: MouseDevice) async throws {
        try await transport.send(command, to: device)
        log.append(TransportLogEntry(
            device: device.displayName,
            label: (transport.isDryRun ? "" : "SENT · ") + command.label,
            reportType: command.reportType,
            report: device.report(for: command)
        ))
    }

    private func run(_ device: MouseDevice, _ body: () async throws -> Void) async {
        isBusy = true
        defer { isBusy = false }
        do {
            lastError = nil
            try await body()
        } catch {
            lastError = String(describing: error)
        }
    }
}
