# Steel Series Have Fun

*GG, HF.* A small native macOS app (Swift 6, SwiftUI, macOS 15+) that replaces the mouse-settings
part of SteelSeries GG: CPI stages, polling rate and lighting, saved to the mouse's onboard memory.
No background service and nothing that runs at login: the settings live on the mouse.

> **Status: early testing.** The app starts in dry-run mode: Apply and Save only log the bytes.
> The ⚡ **Live writes** toolbar switch (asks for confirmation, off again at every launch) sends
> them to the mouse through `IOHIDTransport`. So far one CPI command has been tested on real hardware.

![Dry-run window](docs/screenshots/dry-run-cpi.jpg)

## Supported devices

| Mouse | USB IDs | Settings |
|---|---|---|
| SteelSeries Rival 3 | `1038:1824`, `1038:184C` | 1–5 CPI stages (200–8500), polling 125/250/500/1000 Hz, 4 LEDs (color + brightness), 7 built-in effects, save to memory |

Several mice can be connected at once; each is identified by model, product ID and USB location
(the Rival 3 has no serial number). Acceleration, deceleration, angle snapping and button mapping
are not supported.

To add a device, add a `MouseModel` to `MouseModel.catalog` in
[`SteelSeriesKit/Sources/SteelSeriesKit/MouseModel.swift`](SteelSeriesKit/Sources/SteelSeriesKit/MouseModel.swift).

## Layout

- `SteelSeriesKit/` – Swift package: device models, command encoders, read-only device discovery
  (I/O Registry notifications, never opens a device), settings persistence, `HIDTransport` with
  `DryRunTransport`.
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

`sshf` (in the package) lists mice and sends a CPI command for testing. It prints the report and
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
