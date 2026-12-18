# Steel Series Have Fun

*GG, HF.* A small native macOS app (Swift 6, SwiftUI, macOS 15+) that replaces the mouse-settings
part of SteelSeries GG: CPI stages, polling rate and lighting, saved to the mouse's onboard memory.
No background service and nothing that runs at login: the settings live on the mouse.

> **Status: working on the Rival 3.** CPI stages, LED color, polling rate and save-to-memory
> have all been tested on real hardware (see [docs/research/hardware-tests.md](docs/research/hardware-tests.md)).
> Apply and Save to Mouse send to the mouse. Before each send, the app checks again that it is
> writing to the same mouse.

![Main window](docs/screenshots/main-window.jpg)

## Supported devices

| Mouse | USB IDs | Settings |
|---|---|---|
| SteelSeries Rival 3 | `1038:1824`, `1038:184C` | 1–5 CPI stages (200–8500), polling 125/250/500/1000 Hz, 4 LEDs (color + brightness), 7 built-in effects, save to memory |

Several mice can be connected at once; each is identified by model, product ID and USB location
(the Rival 3 has no serial number). Acceleration, deceleration, angle snapping and button mapping
are not supported.

To add a device, add a `MouseModel` to `MouseModel.catalog` in
[`SteelSeriesKit/Sources/SteelSeriesKit/MouseModel.swift`](SteelSeriesKit/Sources/SteelSeriesKit/MouseModel.swift).

## Using it

- **Apply** sends the CPI stages, polling rate, lighting effect and LED colors to the selected mouse.
  **Save to Mouse** stores them in the mouse's onboard memory so they survive unplugging.
  The mouse can't report its settings back, so the app remembers what it last applied to each mouse.
  The orange dot in the sidebar means the settings shown haven't been applied yet.
- **Presets** (toolbar): save the current settings under a name, then load them onto any mouse
  of the same model and press Apply.
- **Measure CPI** (ruler button): slide the mouse a known distance along a ruler to measure its real CPI.
  It only reads the mouse. It needs **Input Monitoring** permission
  (System Settings › Privacy & Security › Input Monitoring). The app is signed ad hoc, so macOS
  ties that permission to one build: grant it to the copy in /Applications, and remove and
  re-grant the entry after reinstalling.
- **View › Dry Run** (off by default) logs the bytes instead of sending them. **View › Show Output Log** (⌥⌘L)
  shows those bytes.

## Install

```bash
scripts/build-release.sh
```

This builds the Release app and installs it as `/Applications/Steel Series Have Fun.app`. It uses
your Developer ID or Apple Development certificate if you have one, otherwise it signs ad hoc.

## SteelSeries GG

GG can overwrite the mouse's settings if its engine runs. GG starts at login through
`/Library/LaunchAgents/com.steelseries.SSENext.plist`. Keep GG quit, or turn that login item off.
Turning it off can be undone, and it doesn't uninstall anything:

```bash
launchctl disable gui/$(id -u)/com.steelseries.SSENext
```

To undo:

```bash
launchctl enable gui/$(id -u)/com.steelseries.SSENext
```

## Layout

- `SteelSeriesKit/` – Swift package: device models, command encoders, device discovery
  (I/O Registry notifications), settings and preset storage, `IOHIDTransport` (real sends) and
  `DryRunTransport`, `MotionCounter` (CPI meter), and the `sshf` command-line tool.
- `App/SteelSeriesHaveFun/` – the SwiftUI app.
- `SteelSeriesHaveFun.xcodeproj` – app project; uses the package locally.
- `docs/research/` – notes on the GG install and the mouse's HID interfaces.

## Build and test

```bash
xcodebuild -project SteelSeriesHaveFun.xcodeproj -scheme SteelSeriesHaveFun -derivedDataPath build/DerivedData build
```

```bash
cd SteelSeriesKit && swift test
```

The app lands in `build/DerivedData/Build/Products/Debug/Steel Series Have Fun.app`.

## Command-line tool

`sshf` (in the package) lists mice and sends single commands for testing (`cpi`, `led`, `polling`, `save`).
`show` prints what the app has recorded for each mouse, and `remember` records settings that are already on a mouse. It prints the report and
sends nothing unless `--live` is given, and only if exactly one supported mouse is connected at
the given USB location:

```bash
cd SteelSeriesKit && swift run sshf list
```

```bash
cd SteelSeriesKit && swift run sshf cpi 800,1600 --active 1 --location 0x03124440
```

## Credits

The protocol (command bytes, CPI table, LED and effect values) comes from
[rivalcfg](https://github.com/flozz/rivalcfg) by Fabien Loison and contributors (WTFPL).
The unit tests check the encoders against rivalcfg's own expected bytes.
Not affiliated with SteelSeries.
