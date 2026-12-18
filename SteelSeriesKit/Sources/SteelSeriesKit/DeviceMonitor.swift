import Foundation
import IOKit
import IOKit.hid

/// A connected mouse, identified by its settings interface.
public struct MouseDevice: Sendable, Identifiable, Hashable {
    /// `"<profile key>-<PID hex>-<LocationID hex>"`. The Rival 3 has no USB serial number, so the
    /// USB location is the only way to tell two identical mice apart. It stays the same as long
    /// as the mouse stays in the same port.
    /// Identifies the mouse while it's plugged in (by USB path). Never stored.
    public var id: String { String(format: "%@-%04X-%08X", profile.key, productID, locationID) }

    public let profile: DeviceProfile
    public let model: DeviceProfile.Model
    public let productID: Int
    public let locationID: Int
    public let productName: String
    /// bcdDevice / HID VersionNumber (0x51 → firmware 0.81 on the Rival 3).
    public let versionNumber: Int
    public let serialNumber: String?
    /// IORegistry entry ID of the settings interface's IOHIDDevice.
    public let registryEntryID: UInt64
    /// From the HID report descriptor; reports are zero-padded to these sizes.
    public let maxOutputReportSize: Int
    public let maxFeatureReportSize: Int

    public init(profile: DeviceProfile, model: DeviceProfile.Model, productID: Int, locationID: Int,
                productName: String, versionNumber: Int, serialNumber: String?, registryEntryID: UInt64,
                maxOutputReportSize: Int = 0, maxFeatureReportSize: Int = 0) {
        self.profile = profile
        self.model = model
        self.maxOutputReportSize = maxOutputReportSize
        self.maxFeatureReportSize = maxFeatureReportSize
        self.productID = productID
        self.locationID = locationID
        self.productName = productName
        self.versionNumber = versionNumber
        self.serialNumber = serialNumber
        self.registryEntryID = registryEntryID
    }

    /// Key for remembering this mouse's settings between launches: its serial number. Mice that
    /// report none (like the Rival 3) can't be told apart from another of the same model, so
    /// nothing is stored for them.
    public var storageKey: String? {
        serialNumber.map { "serial-\($0)" }
    }

    public var displayName: String { productName.isEmpty ? model.name : productName }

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
        let vendorIDs = DeviceProfile.vendorIDs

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
        for vendorID in DeviceProfile.vendorIDs {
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

    /// Builds a `MouseDevice` if `service` is the settings interface of a supported mouse
    /// (the USB interface number rivalcfg names as the profile's endpoint).
    nonisolated static func makeDevice(_ service: io_service_t) -> MouseDevice? {
        guard let vendorID = intProperty(service, kIOHIDVendorIDKey),
              let productID = intProperty(service, kIOHIDProductIDKey),
              let (profile, model) = DeviceProfile.lookup(vendorID: vendorID, productID: productID),
              interfaceNumber(service) == model.interfaceNumber
        else { return nil }

        var entryID: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(service, &entryID)
        let serial = stringProperty(service, kIOHIDSerialNumberKey)
        return MouseDevice(
            profile: profile,
            model: model,
            productID: productID,
            locationID: intProperty(service, kIOHIDLocationIDKey) ?? 0,
            productName: stringProperty(service, kIOHIDProductKey) ?? model.name,
            versionNumber: intProperty(service, kIOHIDVersionNumberKey) ?? 0,
            serialNumber: serial?.isEmpty == true ? nil : serial,
            registryEntryID: entryID,
            maxOutputReportSize: intProperty(service, kIOHIDMaxOutputReportSizeKey) ?? 0,
            maxFeatureReportSize: intProperty(service, kIOHIDMaxFeatureReportSizeKey) ?? 0
        )
    }

    /// `bInterfaceNumber` of the USB interface above this HID device.
    nonisolated static func interfaceNumber(_ service: io_service_t) -> Int? {
        let value = IORegistryEntrySearchCFProperty(
            service, kIOServicePlane, "bInterfaceNumber" as CFString, kCFAllocatorDefault,
            IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents))
        return (value as? NSNumber)?.intValue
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
