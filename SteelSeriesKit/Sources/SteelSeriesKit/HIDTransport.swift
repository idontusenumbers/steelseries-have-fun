import Foundation

/// Something that can deliver an output report to a mouse's settings interface.
public protocol HIDTransport: Sendable {
    /// Whether reports actually reach hardware. The UI shows a banner when this is false.
    var isDryRun: Bool { get }

    /// Send one command. `payload` is unpadded and has no report ID; the transport pads it
    /// to `device.model.outputReportLength` and sends it as output report ID 0.
    func send(_ command: EncodedCommand, to device: MouseDevice) async throws
}

/// One line of transport activity.
public struct TransportLogEntry: Sendable, Identifiable, Equatable {
    public let id: UUID
    public let date: Date
    public let device: String
    public let label: String
    /// The full report as it would go on the wire (padded, without the report ID byte).
    public let report: [UInt8]

    public init(id: UUID = UUID(), date: Date = Date(), device: String, label: String, report: [UInt8]) {
        self.id = id
        self.date = date
        self.device = device
        self.label = label
        self.report = report
    }
}

/// Pads a payload to the report length.
public func paddedReport(_ payload: [UInt8], length: Int) -> [UInt8] {
    payload.count >= length ? payload : payload + Array(repeating: 0, count: length - payload.count)
}

/// Logs the bytes it would send and sends nothing. The only transport for now.
public actor DryRunTransport: HIDTransport {
    public nonisolated let isDryRun = true

    private var entries: [TransportLogEntry] = []
    private let onLog: @Sendable (TransportLogEntry) -> Void

    public init(onLog: @escaping @Sendable (TransportLogEntry) -> Void = { _ in }) {
        self.onLog = onLog
    }

    public func send(_ command: EncodedCommand, to device: MouseDevice) async throws {
        let entry = TransportLogEntry(
            device: device.displayName,
            label: command.label,
            report: paddedReport(command.payload, length: device.model.outputReportLength)
        )
        entries.append(entry)
        onLog(entry)
    }

    public var log: [TransportLogEntry] { entries }
}

// TODO: IOHIDTransport — the real hardware transport.
// Not implemented on purpose: hardware writes are not approved yet.
// When approved: IOHIDDeviceCreate(kCFAllocatorDefault, service) for `device.registryEntryID`,
// IOHIDDeviceOpen(device, kIOHIDOptionsTypeNone), then
// IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, padded, padded.count) per command,
// with a short delay between commands as rivalcfg does.
