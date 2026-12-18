import SwiftUI

@main
struct SteelSeriesHaveFunApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Steel Series Have Fun", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 820, minHeight: 600)
        }
        .windowResizability(.contentMinSize)
    }
}
