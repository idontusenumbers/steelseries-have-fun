import Foundation
import IOKit
import IOKit.hid

/// A connected mouse, identified by its settings interface.
public struct MouseDevice: Sendable, Identifiable, Hashable {
    /// `"<model key>-<PID hex>-<LocationID hex>"`. The Rival 3 has no USB serial number, so the
    /// USB location is the only way to tell two identical mice apart. It stays the same as long
    /// as the mouse stays in the same port.
    public var id: String { persistenceKey }

    public let model: MouseModel
    public let productID: Int
    public let locationID: Int
    public let productName: String
    /// bcdDevice / HID VersionNumber (0x51 → firmware 0.81 on the Rival 3).
    public let versionNumber: Int
    public let serialNumber: String?
    /// IORegistry entry ID of the settings interface's IOHIDDevice.
    public let registryEntryID: UInt64

    public init(model: MouseModel, productID: Int, locationID: Int, productName: String,
                versionNumber: Int, serialNumber: String?, registryEntryID: UInt64) {
        self.model = model
        self.productID = productID
        self.locationID = locationID
        self.productName = productName
        self.versionNumber = versionNumber
        self.serialNumber = serialNumber
        self.registryEntryID = registryEntryID
    }

    public var persistenceKey: String {
        String(format: "%@-%04X-%08X", model.key, productID, locationID)
    }

    public var displayName: String { productName.isEmpty ? model.displayName : productName }

    public var firmwareDescription: String {
        "0.\(String(versionNumber, radix: 16))"
    }

    public var locationDescription: String { String(format: "0x%08X", locationID) }
}

/// Watches the I/O Registry for supported mice, including hot-plug.
///
/// Discovery is strictly read-only: it uses I/O Kit matching notifications and reads registry
/// properties. It never opens a device. (`IOHIDManager` would need `IOHIDManagerOpen`, which opens
/// every matched device.)
@MainActor
public final class DeviceMonitor {
    public private(set) var devices: [MouseDevice] = []
    public var onChange: (([MouseDevice]) -> Void)?

    private var notifyPort: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []

    public init() {}

    public func start() {
        guard notifyPort == nil else { return }
        let port = IONotificationPortCreate(kIOMainPortDefault)
        notifyPort = port
        IONotificationPortSetDispatchQueue(port, DispatchQueue.main)

        let context = Unmanaged.passUnretained(self).toOpaque()
        let vendorIDs = Set(MouseModel.catalog.map(\.vendorID))

        for vendorID in vendorIDs {
            var addedIterator: io_iterator_t = 0
            var removedIterator: io_iterator_t = 0
            IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, matching(vendorID: vendorID),
                                             { context, iterator in
                guard let context else { return }
                let monitor = Unmanaged<DeviceMonitor>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { monitor.handleAdded(iterator) }
            }, context, &addedIterator)
            handleAdded(addedIterator)

            IOServiceAddMatchingNotification(port, kIOTerminatedNotification, matching(vendorID: vendorID),
                                             { context, iterator in
                guard let context else { return }
                let monitor = Unmanaged<DeviceMonitor>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { monitor.handleRemoved(iterator) }
            }, context, &removedIterator)
            handleRemoved(removedIterator)
            iterators += [addedIterator, removedIterator]
        }
    }

    public func stop() {
        iterators.filter { $0 != 0 }.forEach { IOObjectRelease($0) }
        iterators = []
        if let notifyPort { IONotificationPortDestroy(notifyPort) }
        notifyPort = nil
    }

    private func matching(vendorID: Int) -> CFDictionary {
        let dict = IOServiceMatching(kIOHIDDeviceKey) as NSMutableDictionary
        dict[kIOHIDVendorIDKey] = vendorID
        return dict
    }

    private func handleAdded(_ iterator: io_iterator_t) {
        var changed = false
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            if let device = Self.makeDevice(service), !devices.contains(where: { $0.registryEntryID == device.registryEntryID }) {
                devices.append(device)
                changed = true
            }
        }
        if changed { publish() }
    }

    private func handleRemoved(_ iterator: io_iterator_t) {
        var changed = false
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var entryID: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(service, &entryID)
            let before = devices.count
            devices.removeAll { $0.registryEntryID == entryID }
            changed = changed || devices.count != before
        }
        if changed { publish() }
    }

    private func publish() {
        devices.sort { ($0.displayName, $0.locationID) < ($1.displayName, $1.locationID) }
        onChange?(devices)
    }

    /// A one-off snapshot of the supported mice connected right now (read-only).
    public nonisolated static func connectedDevices() -> [MouseDevice] {
        var result: [MouseDevice] = []
        for vendorID in Set(MouseModel.catalog.map(\.vendorID)) {
            let dict = IOServiceMatching(kIOHIDDeviceKey) as NSMutableDictionary
            dict[kIOHIDVendorIDKey] = vendorID
            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, dict, &iterator) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(iterator) }
            while case let service = IOIteratorNext(iterator), service != 0 {
                defer { IOObjectRelease(service) }
                if let device = makeDevice(service) { result.append(device) }
            }
        }
        return result
    }

    /// Builds a `MouseDevice` if `service` is the settings interface of a supported model.
    nonisolated static func makeDevice(_ service: io_service_t) -> MouseDevice? {
        guard let vendorID = intProperty(service, kIOHIDVendorIDKey),
              let productID = intProperty(service, kIOHIDProductIDKey),
              let model = MouseModel.model(vendorID: vendorID, productID: productID),
              intProperty(service, kIOHIDPrimaryUsagePageKey) == model.settingsUsagePage,
              intProperty(service, kIOHIDPrimaryUsageKey) == model.settingsUsage
        else { return nil }

        var entryID: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(service, &entryID)
        let serial = stringProperty(service, kIOHIDSerialNumberKey)
        return MouseDevice(
            model: model,
            productID: productID,
            locationID: intProperty(service, kIOHIDLocationIDKey) ?? 0,
            productName: stringProperty(service, kIOHIDProductKey) ?? model.displayName,
            versionNumber: intProperty(service, kIOHIDVersionNumberKey) ?? 0,
            serialNumber: serial?.isEmpty == true ? nil : serial,
            registryEntryID: entryID
        )
    }

    private nonisolated static func property(_ service: io_service_t, _ key: String) -> AnyObject? {
        IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private nonisolated static func intProperty(_ service: io_service_t, _ key: String) -> Int? {
        (property(service, key) as? NSNumber)?.intValue
    }

    private nonisolated static func stringProperty(_ service: io_service_t, _ key: String) -> String? {
        property(service, key) as? String
    }
}
