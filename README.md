<p align="center"><img src="design/app-icon/icon_256.png" width="128" height="128" alt="Have Fun icon"></p>

<h1 align="center">Have Fun</h1>

Vibe coded with Claude

*GG, HF.* A small native macOS app (Swift 6, SwiftUI, macOS 15+) that replaces the mouse-settings
part of SteelSeries GG: CPI stages, polling rate and lighting, saved to the mouse's onboard memory.
No background service and nothing that runs at login: the settings live on the mouse.

> [!WARNING]
> **Only the SteelSeries Rival 3 has been tested on real hardware.** Every other model below is
> supported on paper only: its commands come from [rivalcfg](https://github.com/flozz/rivalcfg)
> and are checked against rivalcfg's tests, but nobody has tried them with this app. Sending the
> wrong bytes could misconfigure a mouse (for example its lighting, sensitivity or saved settings).
> **Using this app with an untested model is entirely at your own risk.** The software is provided
> as is, without warranty of any kind. The app marks untested models and asks once per model
> before it sends anything to one.

Apply and Save to Mouse send to the mouse. Before each send, the app checks again that it is
writing to the same mouse. The Rival 3 tests are logged in
[docs/research/hardware-tests.md](docs/research/hardware-tests.md).

![Main window](docs/screenshots/main-window.jpg)

Why it exists: SteelSeries is focusing GG development on Windows, leaving the Mac app behind.

From the official [SteelSeries FAQ](https://support.steelseries.com/hc/en-us/articles/44041424345741-MacOS-SteelSeries-GG-2026):

![SteelSeries FAQ: "Why is SteelSeries focusing GG updates on Windows?"](docs/screenshots/steelseries-faq.jpg)

This seems like a load of malarkey. Claude was able to create what you see here, with guidance (and admittedly little real-hardware testing) in 3 hours.

## Supported devices

Every mouse rivalcfg supports: 33 device profiles covering 76 USB product IDs, including
wireless models in wired and 2.4 GHz mode and special editions.

| Mouse | USB IDs | Status |
|---|---|---|
| SteelSeries Aerox 3 | `1038:1836` | Untested |
| SteelSeries Aerox 3 Wireless (wired mode)<br>SteelSeries Aerox 3 Wireless CS2 Dragon Lore Edition (wired mode) | `1038:183A`, `1038:187A` | Untested |
| SteelSeries Aerox 3 Wireless (2.4 GHz wireless mode)<br>SteelSeries Aerox 3 Wireless CS2 Dragon Lore Edition (2.4 GHz wireless mode) | `1038:1838`, `1038:1878` | Untested |
| SteelSeries Aerox 5 | `1038:1850` | Untested |
| SteelSeries Aerox 5 Wireless (wired mode)<br>SteelSeries Aerox 5 Wireless Destiny 2 Edition (wired mode)<br>SteelSeries Aerox 5 Wireless Diablo IV Edition (wired mode) | `1038:1854`, `1038:185E`, `1038:1862` | Untested |
| SteelSeries Aerox 5 Wireless (2.4 GHz wireless mode)<br>SteelSeries Aerox 5 Wireless Destiny 2 Edition (2.4 GHz wireless mode)<br>SteelSeries Aerox 5 Wireless Diablo IV Edition (2.4 GHz wireless mode) | `1038:1852`, `1038:185C`, `1038:1860` | Untested |
| SteelSeries Aerox 9 Wireless (wired mode)<br>SteelSeries Aerox 9 Wireless WOW Edition (wired mode) | `1038:185A`, `1038:1876` | Untested |
| SteelSeries Aerox 9 Wireless (2.4 GHz wireless mode)<br>SteelSeries Aerox 9 Wireless WOW Edition (2.4 GHz wireless mode) | `1038:1858`, `1038:1874` | Untested |
| SteelSeries Kana v2 | `1038:137A` | Untested |
| SteelSeries Kinzu v2 | `1038:1366`, `1038:1378` | Untested |
| SteelSeries Prime<br>SteelSeries Prime CS:GO Neo Noir Edition<br>SteelSeries Prime Rainbow 6 Siege Black Ice Edition | `1038:182E`, `1038:182A`, `1038:1856` | Untested |
| SteelSeries Prime Mini | `1038:184D` | Untested |
| SteelSeries Prime+ | `1038:182C` | Untested |
| SteelSeries Prime Mini Wireless (wired mode)<br>SteelSeries Prime Wireless (wired mode) | `1038:1842`, `1038:184A` | Untested |
| SteelSeries Prime Mini Wireless (2.4 GHz wireless mode)<br>SteelSeries Prime Wireless (2.4 GHz wireless mode) | `1038:1840`, `1038:1848` | Untested |
| SteelSeries Rival 100<br>SteelSeries Rival 100 (Dell China)<br>SteelSeries Rival 100 Dota 2 Edition (Lenovo)<br>SteelSeries Rival 100 Dota 2 Edition (retail)<br>SteelSeries Rival 105 | `1038:1702`, `1038:170A`, `1038:170B`, `1038:170C`, `1038:1814` | Untested |
| SteelSeries Rival 106<br>SteelSeries Rival 110 | `1038:1729`, `1038:1816` | Untested |
| SteelSeries Rival 3<br>SteelSeries Rival 3 (firmware v0.37.0.0) | `1038:1824`, `1038:184C` | **Tested** |
| SteelSeries Rival<br>SteelSeries Rival 300<br>SteelSeries Rival 300 Acer Predator Edition<br>SteelSeries Rival 300 CS:GO Fade Edition<br>SteelSeries Rival 300 CS:GO Fade Edition (stm32)<br>SteelSeries Rival 300 CS:GO Hyper Beast Edition<br>SteelSeries Rival 300 Evil Geniuses Edition<br>SteelSeries Rival 300 Fallout 4 Edition<br>SteelSeries Rival 300 HP OMEN Edition<br>SteelSeries Rival Dota 2 Edition | `1038:1384`, `1038:1392`, `1038:1710`, `1038:1712`, `1038:171C`, `1038:1394`, `1038:171A`, `1038:1716`, `1038:1714`, `1038:1718` | Untested |
| SteelSeries Rival 300S | `1038:1810` | Untested |
| SteelSeries Rival 310<br>SteelSeries Rival 310 CS:GO Howl Edition<br>SteelSeries Rival 310 PUBG Edition | `1038:1720`, `1038:171E`, `1038:1736` | Untested |
| SteelSeries Rival 3 Gen 2 | `1038:1870` | Untested |
| SteelSeries Rival 3 Wireless (2.4 GHz mode) | `1038:1830` | Untested |
| SteelSeries Rival 3 Wireless Gen 2 (2.4 GHz mode) | `1038:1872` | Untested |
| SteelSeries Rival 5<br>SteelSeries Rival 5 Destiny Edition | `1038:183C`, `1038:183E` | Untested |
| SteelSeries Rival 500 | `1038:170E` | Untested |
| SteelSeries Rival 600<br>SteelSeries Rival 600 Dota 2 Edition | `1038:1724`, `1038:172E` | Untested |
| SteelSeries Rival 650 Wireless (2.4 GHz wireless mode)<br>SteelSeries Rival 650 Wireless (wired mode) | `1038:172B`, `1038:1726` | Untested |
| SteelSeries Rival 700<br>SteelSeries Rival 710 | `1038:1700`, `1038:1730` | Untested |
| SteelSeries Rival 100 PC Bang<br>SteelSeries Rival 95<br>SteelSeries Rival 95 MSI Edition<br>SteelSeries Rival 95 PC Bang | `1038:1706`, `1038:1707`, `1038:1704`, `1038:1708` | Untested |
| SteelSeries Sensei 310 | `1038:1722` | Untested |
| SteelSeries Sensei [RAW]<br>SteelSeries Sensei [RAW] CoD Black Ops II Edition<br>SteelSeries Sensei [RAW] Diablo III Edition<br>SteelSeries Sensei [RAW] Guild Wars 2 Edition<br>SteelSeries Sensei [RAW] Heroes of the Storm Edition<br>SteelSeries Sensei [RAW] World of Tanks Edition | `1038:1369`, `1038:1362`, `1038:136D`, `1038:136F`, `1038:1380`, `1038:1390` | Untested |
| SteelSeries Sensei TEN<br>SteelSeries Sensei TEN CS:GO Neon Rider Edition | `1038:1832`, `1038:1834` | Untested |

What the app can change depends on the mouse: CPI (single values, presets, or separate X/Y
presets, edited together), polling rate, lift-off distance, LED colors, reactive colors,
built-in effects, color gradients (rivalcfg's default gradient or a solid color), brightness,
sleep and dim timers, and save to memory.

Not supported: button mapping, reading the battery level or firmware version, editing custom
gradients, and separate X/Y CPI values. Acceleration, deceleration and angle snapping aren't
part of these mice's protocols.

Several mice can be connected at once. Moving or clicking a mouse makes its icon jiggle in the sidebar,
which is how to tell identical mice apart.

Device profiles are generated from rivalcfg's sources:

```bash
scripts/import-rivalcfg.py /path/to/rivalcfg
```

### Tested by others

Untested models show a **This Mouse Works…** button. It opens a pre-filled GitHub issue (model,
product ID, firmware, app and macOS versions only); submitting it makes a workflow open a pull
request adding the model to `tested-models.json`. Once merged and released, the app stops warning
about that model.

## Using it

- **Apply** sends every setting shown to the selected mouse.
  **Save to Mouse** stores them in the mouse's onboard memory so they survive unplugging.
  The mouse can't report its settings back, so the app remembers what it last applied (✓ in the
  sidebar; unplugged ones are listed greyed out, with ✕ to forget them). Mice with a serial number
  are remembered by it. Mice without one, like the Rival 3, are remembered per model, on any port:
  with one such mouse it just works; when it could be one of several (two identical mice), its
  panel asks "Which mouse is this?", unless one is back on the USB port it was last on, which is matched automatically. Name a mouse ("Daily", "Spare") in the Name field at the top of its panel.
  The orange dot in the sidebar means the settings shown haven't been applied yet.
- **Presets** (toolbar): save the current settings under a name, then load them onto any mouse
  of the same model and press Apply.
- **Which mouse is which:** with Input Monitoring allowed, a mouse's row in the sidebar lights up
  while you move or click it. This only reads the mouse.
- **Measure CPI** (Mouse › Measure CPI…, ⇧⌘M): slide the mouse a known distance along a ruler to measure its real CPI.
  It only reads the mouse. It needs **Input Monitoring** permission
  (System Settings › Privacy & Security › Input Monitoring). Grant it to the copy in /Applications.
  If the app was signed ad hoc (no certificate), macOS ties the permission to that one build, so
  remove and re-grant the entry after each reinstall.
- **View › Dry Run** (off by default) logs the bytes instead of sending them. **View › Show Output Log** (⌥⌘L)
  shows those bytes.

## Install

### Download a release

1. Download the `.dmg` (or `.zip`) from the [Releases page](https://github.com/idontusenumbers/steelseries-have-fun/releases),
   open it, and drag **Have Fun** into Applications.
2. Open it. macOS says it can't check the app for malicious software, because the app isn't
   notarized by Apple. Click **Done**, then go to **System Settings › Privacy & Security**, scroll
   down, and click **Open Anyway**. You only need to do this once.
3. Allow **Input Monitoring** when asked. It's used to show which mouse is moving and for
   Measure CPI.

Releases are signed with a self-signed certificate made only for this app, so every release has the
same signature and macOS keeps the Input Monitoring permission across updates.

### Publishing a release

Push a version tag (for example `git tag v1.0 && git push origin v1.0`), or run the **Release**
workflow from the Actions tab. [`.github/workflows/release.yml`](.github/workflows/release.yml)
runs the tests, builds the app, signs it with the certificate in the `SIGNING_CERT_P12_BASE64` and
`SIGNING_CERT_PASSWORD` repository secrets (ad hoc if they're missing), and attaches a `.dmg` and
`.zip` to the release with [`scripts/release-notes.md`](scripts/release-notes.md) as its notes.
It never runs for pull requests, so code from forks can't reach the secrets.
`scripts/make-release.sh` does the same locally, signed with your own certificate.

### Build it yourself

```bash
scripts/build-release.sh
```

This builds the Release app and installs it as `/Applications/Have Fun.app`.
It signs with your Apple Development (or Developer ID) certificate if you have one, and takes the
team from Xcode's signed-in account (or `$SSHF_TEAM`), so no team ID is stored in the repo.
A free Apple ID is enough: Xcode › Settings › Accounts, sign in, then Manage Certificates › + ›
Apple Development. Without a certificate it signs ad hoc.

Releases are built by GitHub Actions (`.github/workflows/release.yml`) when a `v*` tag is pushed,
and signed with a self-signed certificate used only for this app (stored as a repository secret;
the public certificate is `docs/release-signing-cert.pem`, SHA-1
`DD:BC:4C:D2:94:6E:43:41:2D:CF:D1:FA:A9:3C:84:C2:E5:37:0D:64`).

To publish a release from your own Mac instead: `scripts/make-release.sh v1.0` builds, makes `dist/*.zip` and `dist/*.dmg`,
and creates the GitHub Release with `scripts/release-notes.md` (needs `gh`).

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

- `SteelSeriesKit/` – Swift package: device profiles (`Resources/rivalcfg-devices.json`), the
  setting encoder (a port of rivalcfg's handlers), device discovery (I/O Registry notifications),
  settings and preset storage, `IOHIDTransport` (real sends) and `DryRunTransport`,
  `MotionCounter` (CPI meter), `ActivityMonitor` (sidebar highlight), and the `sshf` command-line tool.
- `scripts/import-rivalcfg.py` – converts rivalcfg's device profiles and tests to JSON. It parses
  rivalcfg's Python files and never runs them.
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

The app lands in `build/DerivedData/Build/Products/Debug/Have Fun.app`.

## Command-line tool

`sshf` (in the package) lists mice and sends single commands for testing. It prints the report
and sends nothing unless `--live` is given, and only to the supported mouse at the given USB
location. Values are written the way rivalcfg takes them.

```bash
cd SteelSeriesKit && swift run sshf list
```

```bash
cd SteelSeriesKit && swift run sshf set sensitivity 800,1600 --active 1 --location 0x03124440
```

Also: `models` (every supported model), `settings` (a mouse's settings), `save`, `show` (what the
app has recorded per mouse).

## Credits and acknowledgements

The device data follows rivalcfg's releases automatically: a weekly workflow
(`.github/workflows/rivalcfg-sync.yml`) imports the latest tagged rivalcfg, runs every byte test and,
if the Rival 3 is unaffected, releases a new patch version; otherwise it opens a pull request.
The imported version is in `scripts/rivalcfg-version.txt`.

Updates use [Sparkle](https://sparkle-project.org) (MIT licence). Each release's `appcast.xml`
is signed with an EdDSA key kept only as the `SPARKLE_ED_PRIVATE_KEY` repository secret.


This app would not exist without **[rivalcfg](https://github.com/flozz/rivalcfg)** by
**Fabien Loison ([flozz](https://github.com/flozz))** and its contributors, a command-line tool
and Python library for configuring SteelSeries mice on Linux, macOS and Windows.

- Every device profile (USB IDs, settings, command bytes, CPI tables, effects and colors) is
  converted from rivalcfg's `rivalcfg/devices/` by `scripts/import-rivalcfg.py`.
- The setting encoder is a Swift port of rivalcfg's value handlers (`rivalcfg/handlers/`).
- The byte-for-byte tests are rivalcfg's own device tests (`test/devices/`).

rivalcfg is free software released under the [WTFPL](https://github.com/flozz/rivalcfg/blob/master/LICENSE).
Many thanks to its authors.

Have Fun is not affiliated with or endorsed by SteelSeries. SteelSeries, Rival,
Aerox, Prime, Sensei, Kana and Kinzu are trademarks of their owners.

## License

MIT. See [LICENSE](LICENSE). Device definitions are derived from rivalcfg (WTFPL), and Sparkle is MIT.
