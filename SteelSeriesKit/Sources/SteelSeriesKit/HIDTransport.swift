import Foundation

/// Something that can deliver a report to a mouse's settings interface.
public protocol HIDTransport: Sendable {
    /// Whether reports actually reach hardware. The UI shows a banner when this is false.
    var isDryRun: Bool { get }

    /// Send one command as report ID 0, zero-padded to the device's report size.
    func send(_ command: EncodedCommand, to device: MouseDevice) async throws
}

/// One line of transport activity.
public struct TransportLogEntry: Sendable, Identifiable, Equatable {
    public let id: UUID
    public let date: Date
    public let device: String
    public let label: String
    public let reportType: ReportType
    /// The full report as it would go on the wire (padded, without the report ID byte).
    public let report: [UInt8]

    public init(id: UUID = UUID(), date: Date = Date(), device: String, label: String,
                reportType: ReportType = .output, report: [UInt8]) {
        self.reportType = reportType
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

extension MouseDevice {
    /// The report as sent: padded to the size the device's report descriptor declares.
    public func report(for command: EncodedCommand) -> [UInt8] {
        let size = command.reportType == .feature ? maxFeatureReportSize : maxOutputReportSize
        // The declared size includes the report ID byte only when the device uses report IDs;
        // these mice use report ID 0 (none), so the size is the payload size.
        return paddedReport(command.payload, length: size)
    }
}

/// Logs the bytes it would send and sends nothing.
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
            reportType: command.reportType,
            report: device.report(for: command)
        )
        entries.append(entry)
        onLog(entry)
    }

    public var log: [TransportLogEntry] { entries }
}
