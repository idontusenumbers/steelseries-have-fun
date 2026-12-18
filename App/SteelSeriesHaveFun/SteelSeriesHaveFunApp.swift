import SwiftUI
import Sparkle

@main
struct SteelSeriesHaveFunApp: App {
    init() {
        BundleRename.renameIfNeeded()
    }

    @State private var model = AppModel()
    /// Sparkle: checks the GitHub Releases feed daily and offers updates.
    private let updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil,
                                                       userDriverDelegate: nil)
    @AppStorage("showOutputLog") private var showOutputLog = false

    var body: some Scene {
        @Bindable var model = model
        Window("Have Fun", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 820, minHeight: 600)
        }
        .windowResizability(.contentMinSize)

        // The CPI meter is its own window, not a sheet: a sheet made macOS refuse to quit
        // (for example from System Settings' "Quit & Reopen" after granting Input Monitoring).
        WindowGroup("Measure CPI", id: "measure", for: String.self) { $deviceID in
            MeasureCPIWindow(deviceID: deviceID)
                .environment(model)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Have Fun") { showAbout() }
            }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { updater.checkForUpdates(nil) }
            }
            // One main window: no File › New items.
            CommandGroup(replacing: .newItem) {}
            // There's no help book; point at the README instead.
            CommandGroup(replacing: .help) {
                Link("Have Fun on GitHub",
                     destination: URL(string: "https://github.com/idontusenumbers/steelseries-have-fun#readme")!)
            }
            SidebarCommands()
            MouseCommands(model: model)
            CommandGroup(after: .sidebar) {
                Toggle("Show Output Log", isOn: $showOutputLog)
                    .keyboardShortcut("l", modifiers: [.command, .option])
                Toggle("Dry Run (Don't Send to Mouse)", isOn: $model.dryRun)
            }
        }
    }

    private func showAbout() {
        let text = """
        A native replacement for the mouse settings in SteelSeries GG.

        Device support, protocol knowledge and byte-for-byte tests come from rivalcfg by Fabien Loison (flozz), https://github.com/flozz/rivalcfg, used under the WTFPL.

        Only the Rival 3 has been tested with this app on real hardware. Other models are untested: use at your own risk, with no warranty.

        Not affiliated with or endorsed by SteelSeries.
        """
        let credits = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
        ])
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate()
    }
}

/// The Mouse menu. Measure CPI opens the ruler window for the selected mouse (read-only).
struct MouseCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("Mouse") {
            let device = model.selectedDevice
            Button("Apply") { model.menuRequest = .apply }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(device == nil)
            Button("Save to Mouse") { model.menuRequest = .save }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(device.map { !model.canSave($0) || $0.profile.saveCommand == nil } ?? true)
            Button("Apply and Save to All \(device?.profile.name ?? "") Mice") { model.menuRequest = .saveToAll }
                .disabled(device.map { d in model.devices.filter { $0.profile.key == d.profile.key }.count < 2
                    || d.profile.saveCommand == nil } ?? true)
            Divider()
            Button("Reset to Defaults") { model.menuRequest = .reset }
                .disabled(device == nil)
            Divider()
            Button("Measure CPI…") {
                if let id = model.selection { openWindow(id: "measure", value: id) }
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])
            .disabled(model.selection == nil)
        }
    }
}
