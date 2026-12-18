import Foundation
import IOKit
import IOKit.hid

/// Counts the raw X/Y movement a mouse reports, before macOS pointer acceleration.
///
/// Read-only: it opens the mouse's pointer interface (usage page 1, usage 2, at the same USB
/// location as `device`) without seizing it and only listens to input values. Sliding the mouse a
/// known distance and dividing the counts by inches gives the sensor's real CPI.
///
/// Needs Input Monitoring permission (System Settings › Privacy & Security).
@MainActor
public final class MotionCounter {
    public private(set) var dx = 0
    public private(set) var dy = 0
    public var onUpdate: ((Int, Int) -> Void)?

    private let device: MouseDevice
    private var hid: IOHIDDevice?

    public init(device: MouseDevice) {
        self.device = device
    }

    /// Counts along the straight line from the start point.
    public var distance: Double { (Double(dx * dx) + Double(dy * dy)).squareRoot() }

    public func reset() {
        dx = 0
        dy = 0
        onUpdate?(dx, dy)
    }

    public static var hasPermission: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    /// Shows the system Input Monitoring prompt if the user has not decided yet.
    @discardableResult
    public static func requestPermission() -> Bool {
        IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    public func start() throws(MotionCounterError) {
        guard hid == nil else { return }
        guard let service = Self.pointerInterface(for: device) else { throw .pointerInterfaceNotFound }
        defer { IOObjectRelease(service) }
        guard let hid = IOHIDDeviceCreate(kCFAllocatorDefault, service) else { throw .openFailed(kIOReturnError) }

        let result = IOHIDDeviceOpen(hid, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            throw result == kIOReturnNotPermitted ? .notPermitted : .openFailed(result)
        }

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputValueCallback(hid, { context, _, _, value in
            guard let context else { return }
            let element = IOHIDValueGetElement(value)
            guard IOHIDElementGetUsagePage(element) == UInt32(kHIDPage_GenericDesktop) else { return }
            let usage = IOHIDElementGetUsage(element)
            let delta = IOHIDValueGetIntegerValue(value)
            let counter = Unmanaged<MotionCounter>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated {
                switch usage {
                case UInt32(kHIDUsage_GD_X): counter.dx += delta
                case UInt32(kHIDUsage_GD_Y): counter.dy += delta
                default: return
                }
                counter.onUpdate?(counter.dx, counter.dy)
            }
        }, context)
        IOHIDDeviceScheduleWithRunLoop(hid, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        self.hid = hid
    }

    public func stop() {
        guard let hid else { return }
        IOHIDDeviceRegisterInputValueCallback(hid, nil, nil)
        IOHIDDeviceUnscheduleFromRunLoop(hid, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDDeviceClose(hid, IOOptionBits(kIOHIDOptionsTypeNone))
        self.hid = nil
    }

    /// The IOHIDDevice for the mouse's pointer interface at the same USB location.
    nonisolated static func pointerInterface(for device: MouseDevice) -> io_service_t? {
        let dict = IOServiceMatching(kIOHIDDeviceKey) as NSMutableDictionary
        dict[kIOHIDVendorIDKey] = device.model.vendorID
        dict[kIOHIDProductIDKey] = device.productID
        dict[kIOHIDLocationIDKey] = device.locationID
        dict[kIOHIDPrimaryUsagePageKey] = kHIDPage_GenericDesktop
        dict[kIOHIDPrimaryUsageKey] = kHIDUsage_GD_Mouse
        let service = IOServiceGetMatchingService(kIOMainPortDefault, dict)
        return service == 0 ? nil : service
    }
}

public enum MotionCounterError: Error, Equatable, CustomStringConvertible {
    case pointerInterfaceNotFound
    case notPermitted
    case openFailed(IOReturn)

    public var description: String {
        switch self {
        case .pointerInterfaceNotFound: "Couldn't find the mouse's pointer interface"
        case .notPermitted: "Input Monitoring permission is needed: System Settings › Privacy & Security › Input Monitoring"
        case .openFailed(let r): "Couldn't open the mouse for reading: \(IOHIDTransportError.describe(r))"
        }
    }
}

/// CPI from counts over a known physical distance.
public func measuredCPI(counts: Double, millimetres: Double) -> Double {
    guard millimetres > 0 else { return 0 }
    return counts / (millimetres / 25.4)
}
