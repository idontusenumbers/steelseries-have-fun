# SteelSeries GG and connected-device research

Collected 2026-12-18 on macOS 15.8.3 (24H241), Apple Silicon. **Read-only**: nothing was sent to the
mouse (no output or feature reports, no rivalcfg, nothing opened on the HID device), and nothing in
GG's files or settings was changed. The GG SQLite databases were copied to a scratch folder and only
the copies were queried.

## TL;DR

- One SteelSeries device is connected: **Rival 3, PID 0x184C (6220), firmware 0.81** (bcdDevice 0x0051).
  GG calls PID 0x184C `rival_3_nvidia_reflex`, a "connected product" of the `rival_3` device (0x1824).
  Both PIDs get the same firmware image (`firmware-rival-3-0x51.bin`) and the same settings UI.
- The mouse exposes **4 HID interfaces**. Configuration traffic goes to **interface 3
  (usage page 0xFFC0, 32-byte output reports)**. That matches rivalcfg (`"endpoint": 3`).
- **GG can't write to this mouse any more.** Its log shows `Error writing to SteelSeries Rival 3 ... via SendCommand`
  47 times, most recently on 2026-12-14. Its kext (`SteelSeriesEngine3Driver.kext` 1.6.34, built for 10.15)
  is installed but **not loaded**. Nothing from GG is running now.
- Nothing GG installs would fight our app for the HID device, because the kext is not loaded and the GG
  processes are not running. We can open interface 3 with plain IOKit `IOHIDDevice` from user space; no DriverKit
  is needed. Removing GG later is optional: run its uninstaller, or remove the LaunchAgent and the kext.
- GG's per-device protocol files (`*.edevice`) are **encrypted**, so they give no command bytes. The
  settings model and value encodings come from GG's DB and UI bundle. The command bytes come from **rivalcfg**,
  an open-source project (WTFPL). It already covers DPI, polling, colors, effects and buttons for 0x1824 and 0x184C.
  **Acceleration, deceleration and angle-snapping command bytes are still unknown.**
- Current settings in GG (last deployed): **2 CPI stages, 800 and 4000, active = stage 2 (4000)**, polling
  **1000 Hz**, accel 0, decel 0, angle snap 0, **all lighting off** (zones disabled, all colors 0,0,0).
  Because GG's writes have been failing, the mouse itself may hold different values.

---

## 1. Connected SteelSeries devices (VID 4152 / 0x1038)

### USB device (`system_profiler SPUSBDataType`)

```
SteelSeries Rival 3:
  Product ID: 0x184c
  Vendor ID: 0x1038
  Version: 0.51
  Speed: Up to 12 Mb/s
  Manufacturer: SteelSeries
  Location ID: 0x03123120 / 3
  Current Available (mA): 500
  Current Required (mA): 400
  Extra Operating Current (mA): 0
```

From the IOUSB plane: `idVendor=4152 idProduct=6220 bcdDevice=81 (0x51) bMaxPacketSize0=64
bNumConfigurations=1 "Device Speed"=1 (full speed)`. There is no USB serial number string. It sits behind
a GenesysLogic USB2.1 hub (0x05e3:0x0610). Because there is no serial number, **LocationID is the
only stable key** for telling two identical mice apart.

### HID interfaces (`ioreg -r -c IOHIDDevice -l`)

All four use `Transport=USB`, `LocationID=51523872 (0x03123120)`, `VersionNumber=81 (0x51)`,
`ReportInterval=1000`, `CountryCode=0`, and `Product="SteelSeries Rival 3"`, `ProductID=6220 (0x184C)`.
Each one is driven by Apple's `AppleUserUSBHostHIDDevice` (DriverKit) with an `IOHIDInterface` on top.
No third-party driver is attached.

| USB iface | Class/Sub/Proto | PrimaryUsagePage / Usage | DeviceUsagePairs | MaxInput | MaxOutput | MaxFeature | OpenedByEventSystem | Purpose |
|---|---|---|---|---|---|---|---|---|
| 0 | 3/1/2 (boot mouse) | 0x0001 / 0x0002 (Mouse) | (1,2), (1,1) | 16 | 0 | 0 | yes | pointer input |
| 1 | 3/0/0 | 0x0001 / 0x0006 (Keyboard) | (1,6), (0xC,1) | 9 | 2 | 1 | yes | key/consumer macros |
| 2 | 3/0/0 | 0xFF00 / 0x0001 | (0xFF00,1) | 32 | 32 | 0 | no | vendor |
| 3 | 3/0/0 | **0xFFC0 / 0x0001** | (0xFFC0,1) | 32 | 32 | **514** | no | **vendor config (rivalcfg endpoint 3)** |

Report descriptors (hex):

- **Interface 0, Mouse** (133 bytes)
  ```
  05 01 09 02 a1 01 09 01 a1 00 a1 02 05 09 19 01 29 08 15 00 25 01 95 08 75 01 81 02 05 01 09 30
  09 31 16 01 80 26 ff 7f 75 10 95 02 81 06 09 38 15 81 25 7f 75 08 95 01 81 06 c0 a1 02 05 0c 0a
  38 02 15 81 25 7f 75 08 95 01 81 06 c0 a1 02 06 c1 ff 15 00 26 ff 00 75 08 09 f0 95 02 81 02 c0
  a1 02 06 c1 ff 15 00 26 ff 00 75 08 09 f0 95 02 81 02 c0 06 00 ff 09 f1 75 08 95 05 15 00 26 ff
  00 81 00 c0 c0
  ```
  8 buttons, 16-bit X/Y, wheel, AC Pan, plus 2×2 bytes on vendor page 0xFFC1 and 5 bytes on 0xFF00.
  There is no report ID.
- **Interface 1, Keyboard + Consumer** (94 bytes)
  ```
  05 01 09 06 a1 01 85 01 05 07 19 e0 29 e7 15 00 25 01 75 01 95 08 81 02 75 08 95 01 81 01 05 07
  19 00 2a ff 00 15 00 26 ff 00 75 08 95 06 81 00 05 08 19 01 29 03 25 01 75 01 95 03 91 02 95 05
  91 01 c0 05 0c 09 01 a1 01 85 02 05 0c 19 00 2a ff 0f 15 00 26 ff 0f 75 10 95 02 81 00 c0
  ```
- **Interface 2, Vendor 0xFF00** (30 bytes): 32-byte input (usage 0xF0) and 32-byte output (usage 0xF1). No report ID.
  ```
  06 00 ff 09 01 a1 01 06 01 ff 15 00 26 ff 00 75 08 09 f0 95 20 81 02 09 f1 95 20 91 02 c0
  ```
- **Interface 3, Vendor 0xFFC0** (37 bytes): 32-byte input (0xF0), 32-byte output (0xF1), and a 514-byte
  feature report (0xF2). No report ID.
  ```
  06 c0 ff 09 01 a1 01 06 c1 ff 15 00 26 ff 00 75 08 09 f0 95 20 81 02 09 f1 95 20 91 02 09 f2 96
  02 02 b1 02 c0
  ```

What this means for the app: match on `VendorID=0x1038`, `PrimaryUsagePage=0xFFC0`, `PrimaryUsage=1`. Send
32-byte output reports with report ID 0, which `IOHIDDeviceSetReport` turns into a SET_REPORT or an interrupt
OUT. Read replies (such as the firmware version) from the input reports on the same interface.
Group interfaces into one physical mouse by `LocationID`.

## 2. The GG install

| Component | Path | Version | Kind | State |
|---|---|---|---|---|
| GG app (Go launcher + Electron UI) | `/Applications/SteelSeries GG/SteelSeries GG.app` (`com.steelseries.SteelSeries-GG`) | 108.3.0 | UI + services | not running |
| ↳ `MacOS/SteelSeriesGG`, `SteelSeriesGGUpdateService`, `GGTableMigrations` | | | Go services and updater | not running |
| ↳ `Helpers/SteelSeries GG Client.app` (`app.asar`, 110 MB) | | | Electron UI | not running |
| ↳ `Helpers/DeviceReplug`, `Frameworks/libInputLib.dylib` | | | helpers | |
| Engine (device service) | `/Library/Application Support/SteelSeries GG/apps/engine/install/SteelSeriesEngine` + `libSSEdevice.dylib` (Team ID 6WGL6CHFH2, signed 2026-07-29) | ships with 108.3.0 | **user-space device driver** that talks HID | not running |
| Device specs | `.../engine/install/deviceSpecifications/*.edevice` (475 files) | | protocol definitions (**encrypted**) | |
| Firmware images | `.../engine/install/firmware/<VID<<16 \| PID>/` | Rival 3: 0.81.0.0 | firmware updater payloads | |
| LaunchAgent | `/Library/LaunchAgents/com.steelseries.SSENext.plist` → runs `SteelSeries GG -auto true` at login | | autostart | loads at login |
| Kext | `/Library/Extensions/SteelSeriesEngine3Driver.kext` (`com.steelseries.ssenext.driver`) | 1.6.34 (SDK 10.15) | **kernel driver**: 126 personalities, `IOClass=SSMouse/SSKeyboard` on `IOHIDInterface`, user client `SSEUserClient`; has entries for "Rival 3" (6180) and "Rival 3 Nvidia Reflex" (6220) | **not loaded** (`kmutil showloaded` has no match; no `SSMouse` in ioreg) |
| Uninstaller | `/Applications/SteelSeries GG/SteelSeries GG Uninstaller.app` | | | |
| User data | `/Library/Application Support/SteelSeries GG/` (`db/database.db`, `apps/engine/data/db/database.db`, `Logs/`), `~/Library/Application Support/steelseries-gg-client/`, `~/Library/Preferences/com.steelseries.*.plist`, `/Library/Application Support/SteelSeries Engine 3/` | | data | |

- `systemextensionsctl list`: **no SteelSeries system or DriverKit extensions.** The only entries are
  Karabiner-DriverKit-VirtualHIDDevice 1.8.0 and the Red Canary endpoint-security extension.
- SIP is enabled.
- **Driver vs UI:** the kext is the only kernel driver, and it is dead on this OS. The actual device I/O
  happens in user space in `SteelSeriesEngine`/`libSSEdevice.dylib` (Go). Everything under
  `GG Client.app` is UI.
- **Would anything fight us?** Not as things stand. The kext is not matched, so Apple's HID driver owns the interfaces.
  GG's processes only run if the app is launched or at login through the LaunchAgent. If GG's engine
  were running, it would open interface 3 at the same time as us and could re-deploy its own config over
  ours. Recommendation: leave GG quit and disable the LaunchAgent. Optionally run GG's uninstaller later.
- **Karabiner-Elements** is running. Its config has the Rival 3's **keyboard** interface (`vendor_id 4152,
  product_id 6220, is_keyboard`) set to `ignore: true`, and it does not grab pointing devices by default.
  It never touches the vendor interfaces (2 and 3), so it is not a conflict.
- **Evidence that GG is broken here** (from `/Library/Application Support/SteelSeries GG/Logs/startup.log`):
  ```
  [12/14/26 23:09:34] [CRIT] Run-time panic in DeployToDevice: PID: 272111692 : Error writing to SteelSeries Rival 3(set_all_resolution) via SendCommand: 0x3f17fa11.
  [12/14/26 23:10:31] [EROR] Recovered panic during device_executor.writeBuffers: Error writing to SteelSeries Rival 3: 0xbeefbeef.
  ```
  The same errors go back to 2023-12-01 (47 occurrences).

## 3. Rival 3 definition inside GG

### Identity

- `devices` table (engine DB): `id=169 product_id=272111652 (0x10381824) name=rival_3 full_name="Rival 3"
  type=1 (mouse) connected_product_id=272111692 (0x1038184C)`.
- `physical_devices`: `rival_3` 0x1824 fw `0.36.0.0`; `rival_3_nvidia_reflex` 0x184C fw `0.81.0.0`.
  Both list the bootloader PID **0x1825** (272111653). Related devices: `rival_3_wireless` 0x1830, `rival_3_v2` 0x1870,
  `rival_3_wireless_v2` 0x1872, and the BT variants.
- `deviceSpecifications/rival-3.edevice`, `rival-3-nvidia-reflex.edevice`, `rival-3-v2.edevice`: each one is
  wrapped in `-----BEGIN DESCRIPTOR-----` … `-----END DESCRIPTOR-----` around base64 ciphertext with no
  readable structure. **I did not try to decrypt them.**
- `configurationMigrations/rival_3_v2.migration` (GoLisp, readable) only adds `reactive_lighting` for the Gen 2.
- UI: `app.asar` → `/render/templates/rival_3/settings.html` and webpack module `17864` (`rival_3/configuration`)
  in `/render/166.js`, plus CPI table module `91806`.

### Settings GG exposes for the Rival 3, with protocol hints

The settings keys and value encodings come from GG's DB and UI. The command bytes come from rivalcfg
(`rivalcfg/devices/rival3.py`, which covers both 0x1824 and 0x184C). Every rivalcfg command is a 32-byte
**output report on interface 3**, zero-padded.

| Setting | GG key / values | Range in GG UI | Command bytes (rivalcfg) | Notes |
|---|---|---|---|---|
| CPI stages | `set_all_resolution {level_max, level_active, resolution_1..5}` | 1–5 stages, **200–8500 CPI in 100 steps** (`maxStops:5`, `cpiTicks:[200,1500,3000,4500,6000,7500,8500]`) | `0B 00 <count> <active 1-based> <r1> … <r5>` (1 byte each) | Each `resolution_n` is a TrueMove Core table byte, not CPI. GG and rivalcfg tables are identical: 200→0x04, 800→0x12 (18), 1600→0x24 (36), 2000→0x2E (46), 4000→0x5C (92), 4800→0x6F (111), 7200→0xA7 (167), 8500→0xC5 (197). Roughly `byte ≈ 4 + (cpi-200)/100 × 2.33`, but the table is authoritative. GG also mirrors `raw_cpi {level1, level2}`. |
| Polling rate | `polling_rate {level, hz}` | 125/250/500/1000 | `04 00 <v>`: 1000→01, 500→02, 250→03, 125→04 | GG uses the same level numbering (`case 4:125, 3:250, 2:500, default:1000`). |
| Acceleration | `exact_accel {level}` | 0–10 (`accelerationLevels=[0..10]`) | **unknown** | Not in rivalcfg for the Rival 3. Bytes are in the encrypted `.edevice`. |
| Deceleration | `exact_aim {level}` | 0–10 | **unknown** | Same as above. |
| Angle snapping | `free_move {level}` | 0–10 (`snapLevelRange: [0..10]`) | **unknown** | Same as above. |
| Lift-off distance | — | not exposed for the Rival 3 | — | — |
| Lighting, steady color | `set_all_colors {logo_color, z1_color, z2_color, z3_color, zone_mask}` (RGB each) | 4 LEDs. The UI groups them as 3 zones: zone 0 = logo + z3, zone 1 = z2, zone 2 = z1 | `05 00 <led> R G B <brightness>`: led 00 = all, 01 = strip top (z1), 02 = middle (z2), 03 = bottom (z3), 04 = logo. Brightness 0x00–0x64 | rivalcfg comment: `# 0x05 0x00 <LED_ID> <R> <G> <B> <BRIGHTNESS>`. `zone_mask=15` means all 4 LEDs. GG has no brightness slider for the Rival 3, but the byte exists. |
| Lighting, effects | `rival_{logo,z1,z2,z3}_color_sequence {data: [[r,g,b]…], repeat}` plus Prism `fake_settings` (effect type, speed, colors, positions) | Effects offered: **steady color, color shift, disabled** (`illuminationEffectsTooltipKeys`). GG renders the effect into a per-LED RGB sequence (default rainbow, 303 steps, `repeat:255`) | GG's sequence upload command: **unknown**. rivalcfg uses built-in firmware effects instead: `06 00 <e>` with 00 rainbow-shift, 01 breath-fast, 02 breath, 03 breath-slow, 04 steady, 05 rainbow-breath, 06 disco | For a first version, firmware effects plus a per-LED steady color are enough. |
| Buttons | `button_mappings.buttons[8]` (function ids 1–5, 48 = DPI, 49/50 = scroll) | 8 buttons | `07 00` + 2 bytes per button (see rivalcfg) | Out of scope for now, per Charlie. |
| Save to flash | — | — | `09 00` | rivalcfg sends this after changes so they persist. |
| Firmware version | — | — | `10 00` → 2-byte reply | A read-only query. It is still an output report, so **I did not send it.** |

GG UI snippet (`/render/templates/rival_3/settings.html`):
```html
<div data-bind="template: { name: 'angleSnap', data: { snapLevel: settings().free_move.level, snapLevelRange: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10] } }"></div>
<div data-bind="template: {name: 'pollingRate', data: { pollingRateRange: [4, 3, 2, 1], pollingRateLevel: settings().polling_rate.level, ...
```

### Factory defaults (engine DB `devices.settings` for `rival_3`)

`set_all_resolution {level_max:2, level_active:1, resolution_1:18 (800), resolution_2:36 (1600), resolution_3:46 (2000), resolution_4:111 (4800), resolution_5:167 (7200)}`,
`raw_cpi {800, 1600}`, `polling_rate {level:1, hz:1000}`, `exact_accel 0`, `exact_aim 0`, `free_move 0`,
all four color sequences set to a 303-step rainbow with `repeat 255`, `set_all_colors` all 0 with `zone_mask 15`.

## 4. Current Rival 3 settings stored by GG

Source: the engine DB at `/Library/Application Support/SteelSeries GG/apps/engine/data/db/database.db`,
table `configurations`, one row for `device_id=169`. It is named `Default`, with `active=1` and `last_deployed=1`.

| Setting | Value |
|---|---|
| CPI stages | `level_max 2`: stage 1 = 18 → **800**, stage 2 = 92 → **4000**; `level_active 2` (4000 active). Stages 3–5 unused (0). |
| raw_cpi | `{level1: 4000, level2: 4000}`. This mirror is stale or inconsistent; `set_all_resolution` is the one GG deploys. |
| Polling rate | **1000 Hz** (level 1) |
| Acceleration / deceleration / angle snap | **0 / 0 / 0** |
| Lighting | `set_all_colors` all `0,0,0`, `zone_mask 15`. All four color sequences empty. `disabled_lighting_zones` = `[2,1,0]` in the device's undeployed settings, so **all lighting off**. |
| Buttons | default (1–5, DPI, scroll up/down) |

The undeployed (unsaved) Prism state holds a 3-color shift (`#FF00E1`, `#FFEA00`, `#00CCFF`, speed 510)
that was never applied.

**Caveat:** GG's writes have failed since at least 2023-12. The mouse may not actually hold these values.
The only way to read them from the device would be a vendor query on interface 3, and that needs your go-ahead.

## Open questions and next steps

1. **Accel, decel and angle-snap bytes.** They are not in rivalcfg and GG's specs are encrypted. Options:
   search other open-source projects such as libratbag or OpenRGB; capture USB traffic from GG on a
   Windows machine or VM, where GG still works; or probe on the spare, semi-broken mouse once you
   approve writes.
2. Is there a **read-back** command for current settings, so the UI can show what's really on the mouse?
   rivalcfg only documents the firmware-version query (`10 00`).
3. Confirm which of interfaces 2 and 3 is correct for 0x184C. rivalcfg says 3 for both PIDs.
4. GG's color-sequence upload (custom color-shift) is unknown. Firmware effects via `06 00` are a workable start.
