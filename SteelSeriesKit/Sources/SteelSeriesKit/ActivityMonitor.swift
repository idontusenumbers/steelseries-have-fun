import Foundation
import IOKit
import IOKit.hid

/// Reports which connected mouse is moving or clicking, so the app can highlight it.
///
/// Read-only: it opens the pointer interfaces (Generic Desktop / Mouse) of SteelSeries mice
/// without seizing them and only listens to input. Needs Input Monitoring permission.
@MainActor
public final class ActivityMonitor {
    /// Called with `MouseDevice.locationID`, at most a few times a second per mouse.
    public var onActivity: ((Int) -> Void)?

    private var manager: IOHIDManager?
    private var lastReport: [Int: ContinuousClock.Instant] = [:]
    private let interval: Duration = .milliseconds(150)

    public init() {}

    public var isRunning: Bool { manager != nil }

    /// Starts listening. Returns false if Input Monitoring isn't allowed yet.
    @discardableResult
    public func start() -> Bool {
        guard manager == nil else { return true }
        guard MotionCounter.hasPermission else { return false }

        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matches: [[String: Any]] = DeviceProfile.vendorIDs.map {
            [kIOHIDVendorIDKey: $0,
             kIOHIDDeviceUsagePageKey: kHIDPage_GenericDesktop,
             kIOHIDDeviceUsageKey: kHIDUsage_GD_Mouse]
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterInputValueCallback(manager, { context, _, _, value in
            guard let context else { return }
            let device = IOHIDElementGetDevice(IOHIDValueGetElement(value))
            let location = (IOHIDDeviceGetProperty(device, kIOHIDLocationIDKey as CFString) as? NSNumber)?.intValue ?? 0
            let monitor = Unmanaged<ActivityMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.report(location) }
        }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        guard IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            return false
        }
        self.manager = manager
        return true
    }

    public func stop() {
        guard let manager else { return }
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = nil
    }

    private func report(_ location: Int) {
        let now = ContinuousClock.now
        if let last = lastReport[location], now - last < interval { return }
        lastReport[location] = now
        onActivity?(location)
    }
}
