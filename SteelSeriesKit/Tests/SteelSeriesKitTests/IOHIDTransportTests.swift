import IOKit
import Testing
@testable import SteelSeriesKit

/// These tests never reach hardware: they target registry IDs that cannot exist.
@Suite("IOHIDTransport (no hardware)")
struct IOHIDTransportTests {
    let ghost = MouseDevice(profile: .rival3, model: DeviceProfile.rival3.models[1], productID: 0x184C, locationID: 0x0312_4440,
                            productName: "SteelSeries Rival 3", versionNumber: 0x51,
                            serialNumber: nil, registryEntryID: .max)

    @Test("Is a live transport")
    func isLive() {
        #expect(IOHIDTransport().isDryRun == false)
    }

    @Test("Refuses an empty report")
    func emptyReport() {
        #expect(throws: IOHIDTransportError.emptyReport) {
            try IOHIDTransport.sendReport([], to: ghost)
        }
    }

    @Test("Throws deviceNotFound for a registry entry that does not exist")
    func missingDevice() {
        #expect(throws: IOHIDTransportError.deviceNotFound(.max)) {
            try IOHIDTransport.sendReport([0x09, 0x00], to: ghost)
        }
    }

    @Test("Error descriptions include the IOReturn code")
    func errorDescription() {
        let text = IOHIDTransportError.setReportFailed(kIOReturnNotPermitted).description
        #expect(text.contains("0xE00002E2"))
    }
}
