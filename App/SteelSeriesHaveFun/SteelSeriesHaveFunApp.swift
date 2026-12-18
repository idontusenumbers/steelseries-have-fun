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
        .commands {
            CommandGroup(after: .sidebar) {
                Toggle("Show Output Log", isOn: $showOutputLog)
                    .keyboardShortcut("l", modifiers: [.command, .option])
                Toggle("Dry Run (Don't Send to Mouse)", isOn: $model.dryRun)
            }
        }
    }
}
