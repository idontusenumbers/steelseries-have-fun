import SwiftUI
import SteelSeriesKit

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            if model.transport.isDryRun { DryRunBanner() }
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
                    LogView()
                        .frame(minHeight: 120, idealHeight: 180)
                }
            }
        }
    }
}

struct DryRunBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.shield.fill")
            Text("Dry run: nothing is sent to the mouse.")
                .fontWeight(.semibold)
            Text("Apply and Save only log the bytes below.")
                .foregroundStyle(.secondary)
            Spacer()
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.yellow.opacity(0.25))
        .accessibilityElement(children: .combine)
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
