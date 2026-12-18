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
    /// Mice this app has never sent settings to (their values are a guess).
    private(set) var neverApplied: Set<String> = []
    /// Mice applied to since they were plugged in. Save to Mouse needs an Apply first.
    private(set) var appliedThisSession: Set<String> = []
    /// Every mouse with remembered settings, connected or not.
    private(set) var savedMice: [SavedMouse] = []
    /// Remembered mice that aren't plugged in (shown greyed out).
    var disconnectedSavedMice: [SavedMouse] {
        let connected = Set(devices.compactMap(\.storageKey))
        return savedMice.filter { !connected.contains($0.key) }
    }
    func hasSavedSettings(_ device: MouseDevice) -> Bool {
        guard let key = device.storageKey else { return false }
        return savedMice.contains { $0.key == key }
    }

    /// Sidebar/menu name. Identical mice share it; the activity highlight tells them apart.
    func label(for device: MouseDevice) -> String { device.displayName }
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
        appliedThisSession.formIntersection(newDevices.map(\.id))
        for device in newDevices where settings[device.id] == nil {
            // Mice can't report their settings. For one the app hasn't set yet, the starting
            // values are the best guess of what's on it, so they count as applied: the orange
            // dot only appears once something is changed.
            let saved = store.load(for: device)
            let current = saved ?? .initial(for: device.profile)
            settings[device.id] = current
            applied[device.id] = current
            if saved == nil { neverApplied.insert(device.id) }
        }
        if selection == nil || !devices.contains(where: { $0.id == selection }) {
            selection = devices.first?.id
        }
        savedMice = store.savedMice()
    }

    /// Forgets the app's remembered settings for a mouse (by storage key). Nothing is sent to it.
    func forget(key: String) {
        store.remove(key: key)
        savedMice = store.savedMice()
        if let device = devices.first(where: { $0.storageKey == key }) {
            let initial = DeviceSettings.initial(for: device.profile)
            settings[device.id] = initial
            applied[device.id] = initial
            neverApplied.insert(device.id)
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
            self.store.save(current, for: device)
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
