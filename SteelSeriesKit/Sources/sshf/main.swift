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

default:
    print("usage: sshf list | sshf cpi <cpi,...> --active <n> --location <hex> [--live] [--unpadded]")
}
