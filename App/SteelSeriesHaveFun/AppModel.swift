import Foundation
import Observation
import SteelSeriesKit

@MainActor
@Observable
final class AppModel {
    var devices: [MouseDevice] = []
    var selection: MouseDevice.ID?
    /// Edited settings per device (persistence key).
    var settings: [String: MouseSettings] = [:]
    /// Last-applied settings per device, so the UI can show unapplied changes.
    private(set) var applied: [String: MouseSettings] = [:]
    var log: [TransportLogEntry] = []
    var lastError: String?
    var isBusy = false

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

    init() {
        presets = presetStore.load()
        monitor.onChange = { [weak self] devices in self?.devicesChanged(devices) }
        monitor.start()
        devicesChanged(monitor.devices)
    }

    var selectedDevice: MouseDevice? {
        devices.first { $0.id == selection }
    }

    private func devicesChanged(_ newDevices: [MouseDevice]) {
        devices = newDevices
        for device in newDevices where settings[device.id] == nil {
            let saved = store.load(for: device)
            settings[device.id] = saved ?? .defaults(for: device.model)
            if let saved { applied[device.id] = saved }
        }
        if selection == nil || !devices.contains(where: { $0.id == selection }) {
            selection = devices.first?.id
        }
    }

    func hasUnappliedChanges(_ device: MouseDevice) -> Bool {
        settings[device.id] != applied[device.id]
    }

    func resetToDefaults(_ device: MouseDevice) {
        settings[device.id] = .defaults(for: device.model)
    }

    /// Sends every setting to the mouse (through the dry-run transport for now).
    func apply(_ device: MouseDevice) async {
        guard let current = settings[device.id] else { return }
        await run(device) {
            let commands = try CommandEncoder(model: device.model).commands(for: current)
            for command in commands { try await self.send(command, to: device) }
            // Only a real send changes what is on the mouse.
            guard !self.transport.isDryRun else { return }
            self.applied[device.id] = current
            self.store.save(current, for: device)
        }
    }

    /// Writes the applied settings to the mouse's onboard memory.
    func saveToMouse(_ device: MouseDevice) async {
        await run(device) {
            let payload = try CommandEncoder(model: device.model).save()
            try await self.send(EncodedCommand(label: "Save to onboard memory", payload: payload), to: device)
        }
    }

    func clearLog() { log.removeAll() }

    // MARK: Presets

    func presets(for device: MouseDevice) -> [Preset] {
        presets.filter { $0.modelKey == device.model.key }
    }

    func savePreset(named name: String, from device: MouseDevice) {
        guard let current = settings[device.id] else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let index = presets.firstIndex(where: { $0.name == trimmed && $0.modelKey == device.model.key }) {
            presets[index].settings = current
        } else {
            presets.append(Preset(name: trimmed, modelKey: device.model.key, settings: current))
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
            report: paddedReport(command.payload, length: device.model.outputReportLength)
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
