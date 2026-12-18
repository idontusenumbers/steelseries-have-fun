import SwiftUI

@main
struct SteelSeriesHaveFunApp: App {
    @State private var model = AppModel()
    @AppStorage("showOutputLog") private var showOutputLog = false

    var body: some Scene {
        @Bindable var model = model
        Window("Steel Series Have Fun", id: "main") {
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
            CommandGroup(after: .sidebar) {
                Toggle("Show Output Log", isOn: $showOutputLog)
                    .keyboardShortcut("l", modifiers: [.command, .option])
                Toggle("Dry Run (Don't Send to Mouse)", isOn: $model.dryRun)
            }
        }
    }
}
