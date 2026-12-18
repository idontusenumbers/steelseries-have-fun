import SwiftUI
import SteelSeriesKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("showOutputLog") private var showOutputLog = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            NavigationSplitView {
                List(model.devices, selection: $model.selection) { device in
                    DeviceRow(device: device, hasChanges: model.hasUnappliedChanges(device))
                        .tag(device.id)
                }
                .navigationSplitViewColumnWidth(min: 200, ideal: 230)
                .overlay {
                    if model.devices.isEmpty {
                        ContentUnavailableView("No Mice Connected",
                                               systemImage: "computermouse",
                                               description: Text("Plug in a supported SteelSeries mouse."))
                    }
                }
            } detail: {
                VSplitView {
                    Group {
                        if let device = model.selectedDevice {
                            DeviceDetailView(device: device)
                                .id(device.id)
                        } else {
                            ContentUnavailableView("Select a Mouse", systemImage: "computermouse")
                        }
                    }
                    .frame(minHeight: 300)
                    if showOutputLog {
                        LogView()
                            .frame(minHeight: 120, idealHeight: 180)
                    }
                }
            }
        }
        .toolbar {
            if model.dryRun {
                ToolbarItem(placement: .navigation) {
                    Text("Dry run")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.yellow.opacity(0.35), in: Capsule())
                        .help("View › Dry Run is on: Apply and Save only log the bytes")
                }
            }
        }
    }
}

struct DeviceRow: View {
    let device: MouseDevice
    let hasChanges: Bool

    var body: some View {
        HStack {
            Image(systemName: "computermouse.fill")
            VStack(alignment: .leading) {
                Text(device.displayName)
                Text("PID \(String(format: "0x%04X", device.productID)) · \(device.locationDescription)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if hasChanges {
                Spacer()
                Circle().fill(.orange).frame(width: 7, height: 7)
                    .help("Changes not applied yet")
            }
        }
    }
}
