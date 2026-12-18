import Foundation
import SteelSeriesKit

// Small command-line tool for hardware tests.
//
//   sshf list
//   sshf cpi <cpi,cpi,...> --active <1-based> --location <hex> [--live] [--unpadded]
//
// Without --live nothing is sent: the report is only printed.

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}

func value(after flag: String, in args: [String]) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}

func describe(_ d: MouseDevice) -> String {
    "\(d.displayName)  PID \(String(format: "0x%04X", d.productID))  location \(d.locationDescription)  firmware \(d.firmwareDescription)  registry \(d.registryEntryID)"
}

/// Re-enumerates and returns the single supported mouse at `--location`, or exits.
func targetDevice(_ args: [String]) -> MouseDevice {
    guard let locationText = value(after: "--location", in: args),
          let location = Int(locationText.replacingOccurrences(of: "0x", with: ""), radix: 16)
    else { fail("--location <hex> is required") }
    let devices = DeviceMonitor.connectedDevices()
    devices.forEach { print("found: \(describe($0))") }
    guard devices.count == 1 else { fail("expected exactly one supported mouse, found \(devices.count); nothing sent") }
    guard devices[0].locationID == location else {
        fail("mouse is at \(devices[0].locationDescription), expected \(String(format: "0x%08X", location)); nothing sent")
    }
    return devices[0]
}

func sendOrPrint(_ payload: [UInt8], to device: MouseDevice, args: [String]) -> Never {
    let report = args.contains("--unpadded") ? payload : paddedReport(payload, length: device.model.outputReportLength)
    print("report (\(report.count) bytes, report ID 0): \(report.hexString)")
    guard args.contains("--live") else {
        print("dry run: not sent (add --live to send)")
        exit(0)
    }
    do {
        try IOHIDTransport.sendOutputReport(report, to: device)
        print("sent: IOHIDDeviceSetReport returned kIOReturnSuccess (0x00000000)")
        exit(0)
    } catch {
        fail("\(error)")
    }
}

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "list":
    let devices = DeviceMonitor.connectedDevices()
    if devices.isEmpty { print("No supported mice connected.") }
    devices.forEach { print(describe($0)) }

case "cpi":
    guard args.count >= 2 else { fail("usage: sshf cpi <cpi,...> --active <n> --location <hex> [--live] [--unpadded]") }
    let stages = args[1].split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
    guard let activeText = value(after: "--active", in: args), let active = Int(activeText) else { fail("--active is required") }
    guard let locationText = value(after: "--location", in: args),
          let location = Int(locationText.replacingOccurrences(of: "0x", with: ""), radix: 16)
    else { fail("--location <hex> is required") }
    let live = args.contains("--live")
    let padded = !args.contains("--unpadded")

    // Re-enumerate right before sending: exactly one supported mouse, at the expected location.
    let devices = DeviceMonitor.connectedDevices()
    devices.forEach { print("found: \(describe($0))") }
    guard devices.count == 1 else { fail("expected exactly one supported mouse, found \(devices.count); nothing sent") }
    let device = devices[0]
    guard device.locationID == location else {
        fail("mouse is at \(device.locationDescription), expected \(String(format: "0x%08X", location)); nothing sent")
    }

    let payload: [UInt8]
    do {
        payload = try CommandEncoder(model: device.model).cpiStages(stages, activeStage: active - 1)
    } catch {
        fail("\(error)")
    }
    let report = padded ? paddedReport(payload, length: device.model.outputReportLength) : payload
    print("report (\(report.count) bytes, report ID 0): \(report.hexString)")

    guard live else {
        print("dry run: not sent (add --live to send)")
        exit(0)
    }
    do {
        try IOHIDTransport.sendOutputReport(report, to: device)
        print("sent: IOHIDDeviceSetReport returned kIOReturnSuccess (0x00000000)")
    } catch {
        fail("\(error)")
    }

case "polling":
    // sshf polling <hz> --location <hex> [--live]
    guard args.count >= 2, let hz = Int(args[1]) else { fail("usage: sshf polling <125|250|500|1000> --location <hex> [--live]") }
    let device = targetDevice(args)
    do { sendOrPrint(try CommandEncoder(model: device.model).pollingRate(hz), to: device, args: args) } catch { fail("\(error)") }

case "save":
    // sshf save --location <hex> [--live]
    let device = targetDevice(args)
    do { sendOrPrint(try CommandEncoder(model: device.model).save(), to: device, args: args) } catch { fail("\(error)") }

case "show":
    // Prints what the app has recorded for each connected mouse (read-only).
    guard let defaults = UserDefaults(suiteName: "net.idontusenumbers.SteelSeriesHaveFun") else { fail("no defaults") }
    for device in DeviceMonitor.connectedDevices() {
        let saved = SettingsStore(defaults: defaults).load(for: device)
        print("\(device.persistenceKey): \(saved.map { "\($0)" } ?? "nothing recorded")")
    }

case "remember":
    // Records settings already on the mouse in the app's store (no write to the mouse).
    // sshf remember --location <hex> --cpi 400,1200,3200 --active 1 --polling 500 --logo FF0000
    let device = targetDevice(args)
    var settings = MouseSettings.defaults(for: device.model)
    if let cpi = value(after: "--cpi", in: args) {
        settings.cpiStages = cpi.split(separator: ",").compactMap { Int($0) }
    }
    if let active = value(after: "--active", in: args).flatMap(Int.init) { settings.activeStage = active - 1 }
    if let hz = value(after: "--polling", in: args).flatMap(Int.init) { settings.pollingRateHz = hz }
    if let logo = value(after: "--logo", in: args).flatMap({ UInt32($0, radix: 16) }) {
        settings.ledColors[0x04] = LEDColor(red: UInt8(logo >> 16 & 0xFF), green: UInt8(logo >> 8 & 0xFF), blue: UInt8(logo & 0xFF))
    }
    do {
        _ = try CommandEncoder(model: device.model).commands(for: settings)
    } catch {
        fail("invalid settings: \(error)")
    }
    guard let defaults = UserDefaults(suiteName: "net.idontusenumbers.SteelSeriesHaveFun") else { fail("no defaults") }
    SettingsStore(defaults: defaults).save(settings, for: device)
    print("remembered for \(device.persistenceKey): \(settings)")

case "led":
    // sshf led <address 1-4> <RRGGBB> [--brightness 0-100] --location <hex> [--live]
    guard args.count >= 3, let address = UInt8(args[1]),
          let rgb = UInt32(args[2].replacingOccurrences(of: "#", with: ""), radix: 16)
    else { fail("usage: sshf led <1-4> <RRGGBB> [--brightness n] --location <hex> [--live]") }
    let brightness = UInt8(value(after: "--brightness", in: args) ?? "100") ?? 100
    let device = targetDevice(args)
    let color = LEDColor(red: UInt8(rgb >> 16 & 0xFF), green: UInt8(rgb >> 8 & 0xFF), blue: UInt8(rgb & 0xFF))
    do {
        sendOrPrint(try CommandEncoder(model: device.model).ledColor(address, color: color, brightness: brightness),
                    to: device, args: args)
    } catch {
        fail("\(error)")
    }

default:
    print("usage: sshf list | sshf cpi <cpi,...> --active <n> --location <hex> [--live] [--unpadded]")
}
