# Hardware test log

Spare Rival 3 only (PID 0x184C, firmware 0.51 / bcdDevice 0x51, USB location 0x03124440).
Each write was approved by Charlie beforehand and sent with `sshf --live`. Right before each send,
the tool checked that exactly one supported mouse was connected, at that location. Reports went to the
0xFFC0 settings interface as output report ID 0, zero-padded to 32 bytes.

| Date (UTC) | Command | Report (first bytes) | IOReturn | Observed |
|---|---|---|---|---|
| 2026-12-18 19:12 | CPI 800, 1600, active 1 | `0B 00 02 01 12 24` | `kIOReturnSuccess` | Two speeds toggle with the CPI button |
| 2026-12-18 19:16 | CPI 400, 1200, 3200, active 1 | `0B 00 03 01 08 1B 49` | `kIOReturnSuccess` | Three speeds toggle with the CPI button |
| 2026-12-18 19:18 | Logo LED red, brightness 100 | `05 00 04 FF 00 00 64` | `kIOReturnSuccess` | Logo turned red (no effect command needed) |
| 2026-12-18 19:19 | Polling 500 Hz | `04 00 02` | `kIOReturnSuccess` | Accepted; mouse stays connected. Not verifiable from ioreg (`ReportInterval` is the USB endpoint interval and stays 1000 µs) |
| 2026-12-18 19:19 | Save to onboard memory | `09 00` | `kIOReturnSuccess` | After unplug and replug: logo still red, still 3 CPI speeds. Settings persist |

Findings:
- The 32-byte zero-padded output report works; the unpadded form was not needed.
- The CPI command changes the number of stages and their values right away. Save (`09 00`) makes CPI, LED and
  polling settings survive a replug (confirmed 2026-12-18).
- The CPI values have not been measured yet; the Measure CPI panel can do that.
