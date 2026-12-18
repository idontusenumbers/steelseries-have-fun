import Foundation
import SteelSeriesKit

// Command-line tool for testing. Without --live nothing is sent: reports are only printed.
//
//   sshf list                                  connected mice
//   sshf models                                every supported model (from rivalcfg)
//   sshf settings --location <hex>             the settings a connected mouse has
//   sshf set <setting> <value> --location <hex> [--active <n>] [--live] [--unpadded]
//        values as rivalcfg takes them: 800,1600 / 1000 / steady / #ff0000 / off / rgbgradient(...)
//   sshf save --location <hex> [--live]
//   sshf show                                  what the app has recorded for each connected mouse
//   sshf remember --location <hex> <setting>=<value> ...   record values already on a mouse
//        (writes only the app's own settings, never the mouse)

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

func value(after flag: String, in args: [String]) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}

func describe(_ d: MouseDevice) -> String {
    let tested = d.profile.isTested ? "" : "  [untested]"
    return "\(d.displayName)  PID \(String(format: "0x%04X", d.productID))  location \(d.locationDescription)  firmware \(d.firmwareDescription)  profile \(d.profile.key)  report sizes out \(d.maxOutputReportSize) / feature \(d.maxFeatureReportSize)\(tested)"
}

/// Re-enumerates and returns the supported mouse at `--location`, or exits.
func targetDevice(_ args: [String]) -> MouseDevice {
    guard let locationText = value(after: "--location", in: args),
          let location = Int(locationText.replacingOccurrences(of: "0x", with: ""), radix: 16)
    else { fail("--location <hex> is required") }
    let devices = DeviceMonitor.connectedDevices()
    devices.forEach { print("found: \(describe($0))") }
    let matches = devices.filter { $0.locationID == location }
    guard matches.count == 1 else {
        fail("expected one supported mouse at \(String(format: "0x%08X", location)), found \(matches.count); nothing sent")
    }
    return matches[0]
}

func sendOrPrint(_ command: EncodedCommand, to device: MouseDevice, args: [String]) {
    let report = args.contains("--unpadded") ? command.payload : device.report(for: command)
    let kind = command.reportType == .feature ? "feature" : "output"
    print("\(command.label): \(kind) report (\(report.count) bytes, report ID 0): \(report.hexString)")
    guard args.contains("--live") else {
        print("dry run: not sent (add --live to send)")
        return
    }
    do {
        try IOHIDTransport.sendReport(report, type: command.reportType, to: device)
        print("sent: IOHIDDeviceSetReport returned kIOReturnSuccess (0x00000000)")
    } catch {
        fail("\(error)")
    }
}

func parse(_ text: String, for spec: SettingSpec, active: Int?) -> SettingValue {
    let json: JSONValue = Int(text).map(JSONValue.int) ?? .string(text)
    do {
        var value = try SettingValue.parse(json, for: spec)
        if case .presets(let presets, _) = value, let active { value = .presets(presets, active: active - 1) }
        return value
    } catch {
        fail("\(spec.name): \(error)")
    }
}

let appDefaults = UserDefaults(suiteName: "net.idontusenumbers.SteelSeriesHaveFun")
let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "list":
    let devices = DeviceMonitor.connectedDevices()
    if devices.isEmpty { print("No supported mice connected.") }
    devices.forEach { print(describe($0)) }

case "models":
    for profile in DeviceProfile.catalog {
        print("\(profile.key)\(profile.isTested ? "" : "  [untested]")")
        for m in profile.models { print(String(format: "    %04X:%04X  interface %d  %@", m.vendorID, m.productID, m.interfaceNumber, m.name)) }
    }

case "settings":
    let device = targetDevice(args)
    for spec in device.profile.settings {
        print("\(spec.name)  (\(spec.valueType.rawValue))  \(spec.label)  default: \(spec.defaultValue.keyString)")
    }

case "set":
    guard args.count >= 3 else { fail("usage: sshf set <setting> <value> --location <hex> [--active n] [--live]") }
    let device = targetDevice(args)
    guard let spec = device.profile.setting(named: args[1]) else { fail("\(device.profile.key) has no setting '\(args[1])'") }
    let settingValue = parse(args[2], for: spec, active: value(after: "--active", in: args).flatMap(Int.init))
    do {
        var command = try SettingEncoder.command(for: spec, value: settingValue)
        // Experiment: replace a one-byte suffix (the Rival 3's LED brightness, normally 0x64 = 100).
        if let text = value(after: "--brightness", in: args), let b = UInt8(text), b <= 100,
           spec.commandSuffix.count == 1, command.payload.last == spec.commandSuffix[0] {
            command = EncodedCommand(label: command.label + " at brightness \(b)", reportType: command.reportType,
                                     payload: command.payload.dropLast() + [b])
        }
        sendOrPrint(command, to: device, args: args)
    } catch { fail("\(error)") }

case "save":
    let device = targetDevice(args)
    guard let save = SettingEncoder.save(device.profile) else { fail("\(device.profile.key) has no save command") }
    sendOrPrint(save, to: device, args: args)

case "read-feature":
    // Read-only: asks the mouse for its feature report and prints it. Sends no settings.
    let device = targetDevice(args)
    do {
        let bytes = try IOHIDTransport.readFeatureReport(from: device)
        print("feature report, \(bytes.count) bytes:")
        for start in stride(from: 0, to: bytes.count, by: 32) {
            print(String(format: "%04X  ", start) + Array(bytes[start..<min(start + 32, bytes.count)]).hexString)
        }
    } catch { fail("\(error)") }

case "show":
    guard let appDefaults else { fail("no defaults") }
    for device in DeviceMonitor.connectedDevices() {
        let saved = SettingsStore(defaults: appDefaults).load(for: device)
        print("\(device.storageKey ?? "\(device.id) (no serial number, not stored)"): \(saved.map { "\($0.values)" } ?? "nothing recorded")")
    }

case "remember":
    guard let appDefaults else { fail("no defaults") }
    let device = targetDevice(args)
    var settings = SettingsStore(defaults: appDefaults).load(for: device) ?? .initial(for: device.profile)
    for pair in args.dropFirst() where pair.contains("=") && !pair.hasPrefix("-") {
        let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
        guard let spec = device.profile.setting(named: parts[0]) else { fail("no setting '\(parts[0])'") }
        settings[spec.name] = parse(parts[1], for: spec, active: value(after: "--active", in: args).flatMap(Int.init))
    }
    do { _ = try settings.commands(for: device.profile) } catch { fail("invalid settings: \(error)") }
    SettingsStore(defaults: appDefaults).save(settings, for: device)
    guard let key = device.storageKey else { fail("This mouse has no serial number, so its settings can't be remembered.") }
    print("remembered for \(key): \(settings.values)")

default:
    print("usage: sshf list | models | settings | set | save | show | remember  (see the comment at the top of main.swift)")
}
