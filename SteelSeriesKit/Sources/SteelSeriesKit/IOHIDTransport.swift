import Foundation
import IOKit
import IOKit.hid

/// Sends reports to real hardware.
///
/// Each send looks up the device's settings interface by I/O Registry entry ID, checks that it is
/// still the expected interface (vendor, product, interface number, location), opens it without
/// seizing it, sends one output or feature report with report ID 0, and closes it again. Like
/// rivalcfg, it then waits briefly so the mouse can process the command.
public struct IOHIDTransport: HIDTransport {
    public let isDryRun = false

    /// When false, payloads are sent at their natural length instead of being zero-padded to the
    /// report size from the device's descriptor (rivalcfg sends them unpadded).
    public var padReports: Bool
    /// rivalcfg waits 50 ms after each command.
    public var commandDelay: Duration

    public init(padReports: Bool = true, commandDelay: Duration = .milliseconds(50)) {
        self.padReports = padReports
        self.commandDelay = commandDelay
    }

    public func send(_ command: EncodedCommand, to device: MouseDevice) async throws {
        let report = padReports ? device.report(for: command) : command.payload
        try Self.sendReport(report, type: command.reportType, to: device)
        try await Task.sleep(for: commandDelay)
    }

    /// Synchronous send, for tools and tests.
    public static func sendReport(_ report: [UInt8], type: ReportType = .output,
                                  to device: MouseDevice) throws(IOHIDTransportError) {
        guard !report.isEmpty else { throw .emptyReport }

        guard let matching = IORegistryEntryIDMatching(device.registryEntryID) else {
            throw .deviceNotFound(device.registryEntryID)
        }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { throw .deviceNotFound(device.registryEntryID) }
        defer { IOObjectRelease(service) }

        // Refuse to write if the registry entry is no longer the interface we discovered.
        guard let current = DeviceMonitor.makeDevice(service),
              current.productID == device.productID,
              current.locationID == device.locationID,
              current.profile.key == device.profile.key
        else { throw .deviceMismatch }

        guard let hid = IOHIDDeviceCreate(kCFAllocatorDefault, service) else {
            throw .createFailed
        }
        let openResult = IOHIDDeviceOpen(hid, IOOptionBits(kIOHIDOptionsTypeNone))
        guard openResult == kIOReturnSuccess else { throw .openFailed(openResult) }
        defer { IOHIDDeviceClose(hid, IOOptionBits(kIOHIDOptionsTypeNone)) }

        let result = report.withUnsafeBufferPointer { buffer in
            IOHIDDeviceSetReport(hid, type == .feature ? kIOHIDReportTypeFeature : kIOHIDReportTypeOutput,
                                 0, buffer.baseAddress!, buffer.count)
        }
        guard result == kIOReturnSuccess else { throw .setReportFailed(result) }
    }
}

extension IOHIDTransport {
    /// Reads a feature report (read-only; nothing is sent to the mouse). For experiments.
    public static func readFeatureReport(from device: MouseDevice, reportID: Int = 0,
                                         length: Int? = nil) throws(IOHIDTransportError) -> [UInt8] {
        guard let matching = IORegistryEntryIDMatching(device.registryEntryID) else {
            throw .deviceNotFound(device.registryEntryID)
        }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { throw .deviceNotFound(device.registryEntryID) }
        defer { IOObjectRelease(service) }
        guard let current = DeviceMonitor.makeDevice(service), current.locationID == device.locationID else {
            throw .deviceMismatch
        }
        guard let hid = IOHIDDeviceCreate(kCFAllocatorDefault, service) else { throw .createFailed }
        let openResult = IOHIDDeviceOpen(hid, IOOptionBits(kIOHIDOptionsTypeNone))
        guard openResult == kIOReturnSuccess else { throw .openFailed(openResult) }
        defer { IOHIDDeviceClose(hid, IOOptionBits(kIOHIDOptionsTypeNone)) }

        var buffer = [UInt8](repeating: 0, count: length ?? max(device.maxFeatureReportSize, 1))
        var size = buffer.count
        let result = buffer.withUnsafeMutableBufferPointer { ptr in
            IOHIDDeviceGetReport(hid, kIOHIDReportTypeFeature, CFIndex(reportID), ptr.baseAddress!, &size)
        }
        guard result == kIOReturnSuccess else { throw .setReportFailed(result) }
        return Array(buffer.prefix(size))
    }
}

public enum IOHIDTransportError: Error, Equatable, CustomStringConvertible {
    case emptyReport
    case deviceNotFound(UInt64)
    case deviceMismatch
    case createFailed
    case openFailed(IOReturn)
    case setReportFailed(IOReturn)

    public var description: String {
        switch self {
        case .emptyReport: "Nothing to send"
        case .deviceNotFound(let id): "The mouse is no longer connected (registry entry \(id))"
        case .deviceMismatch: "The device at that registry entry is not the expected mouse; nothing was sent"
        case .createFailed: "Could not create an IOHIDDevice for the mouse"
        case .openFailed(let r): "Could not open the mouse: \(Self.describe(r))"
        case .setReportFailed(let r): "The mouse rejected the report: \(Self.describe(r))"
        }
    }

    static func describe(_ r: IOReturn) -> String {
        let hex = String(format: "0x%08X", UInt32(bitPattern: r))
        guard let cString = mach_error_string(r) else { return hex }
        return "\(String(cString: cString)) (\(hex))"
    }
}
