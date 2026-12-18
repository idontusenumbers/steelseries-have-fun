import SwiftUI
import SteelSeriesKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmingLiveWrites = false
    @AppStorage("showOutputLog") private var showOutputLog = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            if model.transport.isDryRun { DryRunBanner() } else { LiveBanner() }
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
            ToolbarItem(placement: .navigation) {
                Toggle("Live writes", systemImage: "bolt.fill", isOn: Binding(
                    get: { model.liveWritesEnabled },
                    set: { on in
                        if on { confirmingLiveWrites = true } else { model.liveWritesEnabled = false }
                    }
                ))
                .help("Send Apply and Save to the mouse instead of only logging the bytes")
            }
        }
        .confirmationDialog("Send settings to the mouse?", isPresented: $confirmingLiveWrites) {
            Button("Turn On Live Writes", role: .destructive) { model.liveWritesEnabled = true }
            Button("Stay in Dry Run", role: .cancel) {}
        } message: {
            Text("Apply and Save to Mouse will write to the selected mouse's hardware. Live writes turn off again when the app quits.")
        }
    }
}

struct LiveBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill")
            Text("Live writes are on.")
                .fontWeight(.semibold)
            Text("Apply and Save to Mouse send to the hardware.")
            Spacer()
        }
        .font(.callout)
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.red.opacity(0.85))
        .accessibilityElement(children: .combine)
    }
}

struct DryRunBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.shield.fill")
            Text("Dry run: nothing is sent to the mouse.")
                .fontWeight(.semibold)
            Text("Apply and Save don't change the mouse.")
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
