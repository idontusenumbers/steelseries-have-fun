import SwiftUI

@main
struct SteelSeriesHaveFunApp: App {
    @State private var model = AppModel()
    @AppStorage("showOutputLog") private var showOutputLog = false

    var body: some Scene {
        @Bindable var model = model
        Window("SteelSeries Have Fun", id: "main") {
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
                Button("About SteelSeries Have Fun") { showAbout() }
            }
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
