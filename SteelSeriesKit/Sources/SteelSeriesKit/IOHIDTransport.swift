import Foundation
import IOKit
import IOKit.hid

/// Sends output reports to real hardware.
///
/// Each send looks up the device's settings interface by I/O Registry entry ID, checks that it is
/// still the expected interface (vendor, product, usage page, usage, location), opens it without
/// seizing it, sends one output report with report ID 0, and closes it again.
public struct IOHIDTransport: HIDTransport {
    public let isDryRun = false

    /// When false, payloads are sent at their natural length instead of being zero-padded to
    /// `outputReportLength` (rivalcfg sends them unpadded).
    public var padReports: Bool

    public init(padReports: Bool = true) {
        self.padReports = padReports
    }

    public func send(_ command: EncodedCommand, to device: MouseDevice) async throws {
        let report = padReports
            ? paddedReport(command.payload, length: device.model.outputReportLength)
            : command.payload
        try Self.sendOutputReport(report, to: device)
    }

    /// Synchronous send, for tools and tests.
    public static func sendOutputReport(_ report: [UInt8], to device: MouseDevice) throws(IOHIDTransportError) {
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
              current.model == device.model
        else { throw .deviceMismatch }

        guard let hid = IOHIDDeviceCreate(kCFAllocatorDefault, service) else {
            throw .createFailed
        }
        let openResult = IOHIDDeviceOpen(hid, IOOptionBits(kIOHIDOptionsTypeNone))
        guard openResult == kIOReturnSuccess else { throw .openFailed(openResult) }
        defer { IOHIDDeviceClose(hid, IOOptionBits(kIOHIDOptionsTypeNone)) }

        let result = report.withUnsafeBufferPointer { buffer in
            IOHIDDeviceSetReport(hid, kIOHIDReportTypeOutput, 0, buffer.baseAddress!, buffer.count)
        }
        guard result == kIOReturnSuccess else { throw .setReportFailed(result) }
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
